"""Concurrent public room operations, isolated PostgreSQL QA only."""
import os
import threading
import uuid
from concurrent.futures import ThreadPoolExecutor
from test_online_match_race import psql

SNAPSHOT = '{"version":1,"faction":0,"winner":-1}'

def ids(count):
    return [str(uuid.uuid4()) for _ in range(count)]

def create(ticket, actor, mode):
    return f"SELECT tarvoka_online.create_public_ticket('{ticket}','{actor}','plain','room-race-v1','{mode}','{SNAPSHOT}')->>'code';"

def act(ticket, actor, action):
    return f"SELECT tarvoka_online.act_public_ticket('{ticket}','{actor}','room-race-v1','{action}')->>'code';"

def race(first, second):
    barrier = threading.Barrier(2)
    def run(query):
        barrier.wait(timeout=5)
        return psql("SET ROLE service_role; BEGIN; "+query+" SELECT pg_sleep(0.15); COMMIT;")
    with ThreadPoolExecutor(max_workers=2) as pool:
        a, b = pool.submit(run, first), pool.submit(run, second)
        return a.result(timeout=20), b.result(timeout=20)

def direct_join():
    ticket, owner, a, b = ids(4)
    assert psql("SET ROLE service_role; "+create(ticket, owner, "room")) == ["waiting"]
    result = race(act(ticket,a,"join"),act(ticket,b,"join"))
    assert sorted(result)==[["matched"],["unavailable"]],result
    winner=a if result[0]==["matched"] else b
    assert psql("SET ROLE service_role; "+act(ticket,winner,"join"))==["matched"]
    assert psql(f"SELECT seat1::text FROM tarvoka_online.matches WHERE id='{ticket}';")==[winner]

def cancel_join():
    ticket, owner, other = ids(3)
    assert psql("SET ROLE service_role; "+create(ticket,owner,"room"))==["waiting"]
    result=race(act(ticket,owner,"cancel"),act(ticket,other,"join"))
    assert result in ((["cancelled"],["unavailable"]),(["matched"],["matched"])),result
    expected="0" if result[0]==["cancelled"] else "1"
    assert psql(f"SELECT count(*) FROM tarvoka_online.matches WHERE id='{ticket}';")==[expected]

def quick_pair():
    a,b,x,y=ids(4)
    result=race(create(x,a,"quick"),create(y,b,"quick"))
    assert sorted(result)==[["matched"],["waiting"]],result
    assert psql("SET ROLE service_role; "+create(x,a,"quick"))==["matched"]
    assert psql("SET ROLE service_role; "+create(y,b,"quick"))==["matched"]
    assert psql(f"SELECT count(DISTINCT match_id)::text||':'||count(*) FROM tarvoka_online.public_tickets WHERE id IN ('{x}','{y}') AND status='matched';")==["1:2"]

if __name__=="__main__":
    assert os.environ.get("PGDATABASE")=="tarvoka_qa" and os.environ.get("PGHOST") in ("127.0.0.1","localhost"), "isolated QA only"
    direct_join()
    cancel_join()
    quick_pair()
    print("PASS public room races: competing joins, join versus cancel and atomic quick pairing")
