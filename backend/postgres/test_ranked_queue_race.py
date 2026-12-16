"""Bounded ranked queue load/race smoke against disposable local QA only.

Latency includes psql process startup and connection, not pure server latency.
No production capacity or hosting-cost inference is made.
"""
import argparse
import concurrent.futures
import json
import math
import os
import time
import uuid

from test_online_match_race import psql
from test_public_room_race import race

SNAPSHOT='{"version":1,"faction":0,"winner":-1}'

def new_id():
    return str(uuid.uuid4())

def fixture(count):
    season='race_'+uuid.uuid4().hex[:16]
    ruleset=season+'-v1'
    actors=[new_id() for _ in range(count)]
    sql=f"""INSERT INTO tarvoka_online.ranked_seasons(id,ruleset,opens_at,closes_at,enabled,queue_enabled)
        VALUES('{season}','{ruleset}',clock_timestamp()-interval '1 day',clock_timestamp()+interval '1 day',true,true);
        INSERT INTO tarvoka_online.ranked_templates(season,digest)
        VALUES('{season}',sha256(convert_to('{SNAPSHOT}','UTF8')));"""
    for actor in actors:
        handle='qa_'+uuid.UUID(actor).hex[:16]
        sql+=f"SELECT tarvoka_online.register_profile('{actor}','{handle}',true); SELECT tarvoka_online.ranked_consent('{actor}','{ruleset}','{season}',true);"
    psql(sql)
    return season,ruleset,actors

def enqueue(season,ruleset,actor,ticket):
    return f"SELECT tarvoka_online.enqueue_ranked('{ticket}','{actor}','{ruleset}','{season}','plain',172800,'{SNAPSHOT}')->'ticket'->>'status';"

def load(count,workers):
    season,ruleset,actors=fixture(count)
    tickets=[new_id() for _ in actors]
    requests=list(zip(actors,tickets))*2
    def request(pair):
        start=time.perf_counter()
        result=psql("SET ROLE service_role; "+enqueue(season,ruleset,*pair))
        assert result in (['waiting'],['matched']),result
        return (time.perf_counter()-start)*1000
    started=time.perf_counter()
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        latencies=sorted(pool.map(request,requests))
    elapsed=time.perf_counter()-started
    assert psql(f"""SELECT count(*)||':'||count(DISTINCT actor)||':'||count(DISTINCT match_id)
         FROM tarvoka_online.ranked_tickets WHERE season='{season}' AND status='matched';""")==[f'{count}:{count}:{count//2}']
    assert psql(f"""SELECT count(*) FROM tarvoka_online.ranked_entries e
         JOIN tarvoka_online.match_turn_clocks c USING(match_id)
         WHERE e.season='{season}' AND c.turn_seconds=172800;""")==[str(count//2)]
    assert psql(f"""SELECT count(*) FROM (SELECT match_id FROM tarvoka_online.ranked_tickets
         WHERE season='{season}' GROUP BY match_id HAVING count(*)<>2) q;""")==['0']
    metrics={'scope':'isolated local PostgreSQL + psql process','players':count,'workers':workers,
             'requests':len(requests),'matches':count//2,'elapsed_s':round(elapsed,3),
             'requests_per_s':round(len(requests)/elapsed,2),
             'p50_ms':round(latencies[math.ceil(len(latencies)*.5)-1],2),
             'p95_ms':round(latencies[math.ceil(len(latencies)*.95)-1],2),
             'max_ms':round(latencies[-1],2)}
    print(json.dumps(metrics,sort_keys=True))

def cancel_pair():
    season,ruleset,(a,b)=fixture(2)
    x,y=new_id(),new_id()
    assert psql('SET ROLE service_role; '+enqueue(season,ruleset,a,x))==['waiting']
    cancel=f"SELECT tarvoka_online.cancel_ranked_ticket('{x}','{a}','{ruleset}')->'ticket'->>'status';"
    result=race(cancel,enqueue(season,ruleset,b,y))
    assert result in ((['cancelled'],['waiting']),(['matched'],['matched'])),result
    expected='0' if result[0]==['cancelled'] else '1'
    assert psql(f"SELECT count(*) FROM tarvoka_online.ranked_entries WHERE season='{season}';")==[expected]

def timeout_race():
    season,ruleset,(a,b)=fixture(2)
    x,y=new_id(),new_id()
    assert psql('SET ROLE service_role; '+enqueue(season,ruleset,a,x))==['waiting']
    assert psql('SET ROLE service_role; '+enqueue(season,ruleset,b,y))==['matched']
    match,seat0,seat1=psql(f"SELECT m.id||':'||m.seat0||':'||m.seat1 FROM tarvoka_online.matches m JOIN tarvoka_online.ranked_entries e ON e.match_id=m.id WHERE e.season='{season}';")[0].split(':')
    psql(f"UPDATE tarvoka_online.match_turn_clocks SET deadline_at=clock_timestamp()-interval '1 second' WHERE match_id='{match}';")
    candidate='{"version":1,"faction":1,"winner":-1}'
    turn=f"SELECT tarvoka_online.commit_accepted_order('{match}','{seat0}','{new_id()}',repeat('a',64),0,'{ruleset}','{candidate}')->>'code';"
    claim=f"SELECT tarvoka_online.claim_timeout('{match}','{seat1}','{new_id()}',repeat('b',64),0,'{ruleset}')->>'code';"
    result=race(turn,claim)
    assert sorted(result)==[['accepted'],['stale_revision']],result
    expected='0' if result[0]==['accepted'] else '1'
    assert psql(f"SELECT count(*) FROM tarvoka_online.match_results WHERE match_id='{match}';")==[expected]
    assert psql(f"SELECT revision||':'||(SELECT count(*) FROM tarvoka_online.accepted_orders WHERE match_id='{match}') FROM tarvoka_online.matches WHERE id='{match}';")==['1:1']

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--players',type=int,default=32)
    parser.add_argument('--workers',type=int,default=8)
    args=parser.parse_args()
    if os.environ.get('PGHOST')!='127.0.0.1' or os.environ.get('PGDATABASE')!='tarvoka_qa':
        raise SystemExit('isolated local QA database required')
    if not 2<=args.players<=128 or args.players%2 or not 1<=args.workers<=16:
        raise SystemExit('bounded even player count and worker limit required')
    load(args.players,args.workers)
    cancel_pair()
    timeout_race()
    print('PASS ranked queue races: exact parallel pairing, cancellation and timeout versus turn')
