"""Concurrent invitation acceptance/cancellation in an isolated PostgreSQL QA DB."""
from concurrent.futures import ThreadPoolExecutor
import threading
import uuid

from test_online_match_race import psql


def run_race(cancel=False):
    invite, creator, invitee = (str(uuid.uuid4()) for _ in range(3))
    assert psql(f"""SET ROLE service_role;
        SELECT tarvoka_online.create_invitation(
            '{invite}','{creator}','{invitee}','qa-map-v1','race-v1',
            '{{"version":1,"faction":0,"winner":-1}}')->>'code';""") == ["pending"]
    barrier = threading.Barrier(2)

    def worker(actor, action):
        barrier.wait(timeout=5)
        return psql(f"""SET ROLE service_role; BEGIN;
          SELECT tarvoka_online.act_invitation('{invite}','{actor}','{action}')->>'code';
          SELECT pg_sleep(0.2); COMMIT;""")

    with ThreadPoolExecutor(max_workers=2) as pool:
        a = pool.submit(worker, invitee, "join")
        b = pool.submit(worker, creator if cancel else invitee, "cancel" if cancel else "join")
        result = (a.result(timeout=20), b.result(timeout=20))
    row = psql(f"""SELECT i.status || ':' ||
          (SELECT count(*) FROM tarvoka_online.matches WHERE id=i.id) || ':' ||
          (i.snapshot IS NULL)::text
          FROM tarvoka_online.invitations i WHERE i.id='{invite}';""")
    if not cancel:
        assert result == (["joined"], ["joined"]), result
        assert row == ["joined:1:true"], row
    elif result == (["joined"], ["unavailable"]):
        assert row == ["joined:1:true"], row
    else:
        assert result == (["unavailable"], ["cancelled"]), result
        assert row == ["cancelled:0:true"], row


if __name__ == "__main__":
    run_race()
    run_race(cancel=True)
    print("PASS private invitation races: duplicate join and join versus cancellation")
