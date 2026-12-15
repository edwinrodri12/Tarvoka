"""Two real transactions compete to end the same revision."""
import concurrent.futures
import threading
import uuid
from test_online_match_race import psql

def race(dual_surrender):
    m,a,b,x,y=[str(uuid.uuid4()) for _ in range(5)]
    snapshot='{"version":1,"faction":0,"winner":-1}'
    psql(f"SET ROLE service_role; INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot) VALUES('{m}','{a}','{b}','race-v1','{snapshot}');")
    barrier=threading.Barrier(2)
    def worker(actor,req,resign):
        barrier.wait(timeout=5)
        func='surrender_match' if resign else 'commit_accepted_order'
        tail="" if resign else f",'{snapshot}'"
        return psql(f"SET ROLE service_role; BEGIN; SELECT tarvoka_online.{func}('{m}','{actor}','{req}',repeat('a',64),0,'race-v1'{tail})->>'code'; SELECT pg_sleep(0.15); COMMIT;")
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        first=pool.submit(worker,a,x,dual_surrender)
        second=pool.submit(worker,b,y,True)
        codes=sorted(first.result(timeout=20)+second.result(timeout=20))
    assert codes==['accepted','stale_revision'],codes
    assert psql(f"SELECT revision || ':' || (SELECT count(*) FROM tarvoka_online.accepted_orders WHERE match_id='{m}') FROM tarvoka_online.matches WHERE id='{m}';")==['1:1']

if __name__=='__main__':
    race(True)
    race(False)
    print('PASS surrender races: simultaneous resignation and in-flight tactical commit')
