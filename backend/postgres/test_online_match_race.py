#!/usr/bin/env python3
"""Real PostgreSQL concurrent-session test; run only against isolated QA database."""
import concurrent.futures
import subprocess
import threading
import uuid


def psql(sql):
    result = subprocess.run(
        ["psql", "-X", "-A", "-t", "-q", "-v", "ON_ERROR_STOP=1", "-f", "-"],
        input=sql, capture_output=True, text=True, timeout=15, check=True)
    return [line for line in result.stdout.splitlines() if line.strip()]


def race(same_id):
    match, actor, opponent, req_a, req_b = [str(uuid.uuid4()) for _ in range(5)]
    if same_id:
        req_b = req_a
    psql(f"""SET ROLE service_role;
      INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot)
      VALUES ('{match}','{actor}','{opponent}','race-v1',
              '{{"version":1,"faction":0,"winner":-1}}');""")
    barrier = threading.Barrier(2)

    def worker(req):
        barrier.wait(timeout=5)
        return psql(f"""SET ROLE service_role; BEGIN;
          SELECT tarvoka_online.commit_accepted_order(
            '{match}','{actor}','{req}',repeat('a',64),0,'race-v1',
            '{{"version":1,"faction":0,"winner":-1}}')->>'code';
          SELECT pg_sleep(0.35); COMMIT;""")

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        a = pool.submit(worker, req_a)
        b = pool.submit(worker, req_b)
        codes = sorted(a.result(timeout=20) + b.result(timeout=20))
    expected = ["accepted", "accepted"] if same_id else ["accepted", "stale_revision"]
    assert codes == expected, (codes, expected)
    count = psql(f"""SELECT revision || ':' ||
          (SELECT count(*) FROM tarvoka_online.accepted_orders WHERE match_id='{match}')
          FROM tarvoka_online.matches WHERE id='{match}';""")
    assert count == ["1:1"], count


if __name__ == "__main__":
    race(False)
    race(True)
    print("PASS online postgres race: distinct orders and exact duplicate receipt")
