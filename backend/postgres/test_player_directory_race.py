"""Independent PostgreSQL sessions contend for the same handle in isolated QA."""
from concurrent.futures import ThreadPoolExecutor
import threading
import uuid
from test_online_match_race import psql


def run():
    actors = [str(uuid.uuid4()) for _ in range(2)]
    handle = "qa_" + uuid.uuid4().hex[:18]
    barrier = threading.Barrier(2)

    def register(actor):
        barrier.wait(timeout=5)
        return psql(f"""SET ROLE service_role; BEGIN;
            SELECT coalesce(tarvoka_online.register_profile('{actor}','{handle}',false)->>'code','registered');
            SELECT pg_sleep(0.2); COMMIT;""")

    with ThreadPoolExecutor(max_workers=2) as pool:
        jobs = [pool.submit(register, actor) for actor in actors]
        results = [job.result(timeout=20) for job in jobs]
    assert sorted(results) == [["handle_taken"], ["registered"]], results
    winner = actors[results.index(["registered"])]
    assert psql(f"""SELECT actor::text FROM tarvoka_online.player_profiles
        WHERE handle='{handle}';""") == [winner]
    assert psql(f"""SET ROLE service_role;
        SELECT tarvoka_online.register_profile('{winner}','{handle}',true)->>'discoverable';""") == ["true"]
    print("PASS player directory race: one owner per handle and replay")


if __name__ == "__main__":
    run()
