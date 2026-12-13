#!/usr/bin/env python3
"""Actual PostgreSQL + Godot integration. Isolated QA only, never production."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import secrets
import sys
import tempfile
import threading
import uuid

import psycopg

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests"))
from online_process_acceptance import Host, blank_map, free_port
from authority_worker import PostgresStore, submit
from godot_process_engine import GodotProcessEngine
from projection_worker import view_match

RULESET = "godot-4.3-online-v1"


def service_connection():
    conn = psycopg.connect()
    try:
        conn.execute("SET ROLE service_role")
        return conn
    except Exception:
        conn.close()
        raise


def fixture_snapshot(binary, root):
    with tempfile.TemporaryDirectory(prefix="tarvoka-joint-qa-") as directory:
        folder = Path(directory)
        host = Host(binary, root, folder, {"mode":"create","port":free_port(),
                    "journal_prefix":str(folder / "journal"),"map":blank_map(),
                    "tokens":[secrets.token_hex(32),secrets.token_hex(32)]})
        host.stop()
        record = json.loads((folder / "journal.0.json").read_text())
        payload = record["payload"]
        assert record["generation"] == 0
        assert record["sha256"] == hashlib.sha256(("0:" + payload).encode()).hexdigest()
        return json.loads(payload)["snapshot"]


def make_match(snapshot, actors):
    match = str(uuid.uuid4())
    with service_connection() as conn:
        conn.execute("INSERT INTO tarvoka_online.matches(id,seat0,seat1,ruleset,snapshot) VALUES (%s,%s,%s,%s,%s)",
                     (match, *actors, RULESET, snapshot))
    return match


def order(revision, kind, args=None):
    return {"version":1,"revision":revision,"kind":kind,"args":args or {}}


def assert_counts(match, revision):
    # Privileged QA observation, not available to the application role.
    with psycopg.connect() as conn:
        row = conn.execute("SELECT revision, (SELECT count(*) FROM tarvoka_online.accepted_orders WHERE match_id=m.id) FROM tarvoka_online.matches m WHERE id=%s",
                           (match,)).fetchone()
    assert row == (revision, revision), row


def run(binary, root):
    engine = GodotProcessEngine([str(binary),"--headless","--path",str(root),"--script",
                                  "res://scripts/online/TrustedOrderWorkerV1.gd","--"])
    store = PostgresStore(service_connection)
    snapshot = fixture_snapshot(binary, root)
    actors = [str(uuid.uuid4()) for _ in range(2)]
    stranger = str(uuid.uuid4())
    match = make_match(snapshot, actors)
    other_match = make_match(snapshot, [str(uuid.uuid4()),str(uuid.uuid4())])

    def send(actor, request, command, use_engine=engine, match_id=match):
        return submit(store,use_engine,match_id=match_id,actor_id=actor,
                      request_id=request,order=command,ruleset=RULESET)

    def view(actor, match_id=match):
        return view_match(store,engine,match_id=match_id,actor_id=actor,ruleset=RULESET)

    assert view(stranger) == {"ok":False,"code":"unavailable"}
    assert view(actors[0],other_match) == {"ok":False,"code":"unavailable"}
    a, b = [view(actor)["view"] for actor in actors]
    assert [u["id"] for u in a["units"]] == ["map_0"]
    assert [u["id"] for u in b["units"]] == ["map_1"]
    assert a["terrain"][7][9] == b["terrain"][0][0] == "unknown"
    assert "snapshot" not in a and "contacts" not in b
    move = order(0,"move",{"unit":"map_0","x":1,"y":0})
    rid = str(uuid.uuid4())
    assert send(actors[1],rid,move)["code"] == "not_available"
    assert send(actors[0],rid,move,match_id=other_match)["code"] == "unavailable"
    assert send(actors[0],str(uuid.uuid4()),order(0,"attack",{"attacker":"map_0","defender":"map_1"}))["code"] == "illegal_order"
    assert_counts(match,0)
    accepted = send(actors[0],rid,move)
    assert accepted == {"ok":True,"code":"accepted","revision":1}
    # Replays must not invoke the engine, including after a turn change.
    class NoEngine:
        def apply(self, *args):
            raise AssertionError("accepted request must replay before engine")
    assert send(actors[0],rid,move,NoEngine()) == accepted
    assert send(actors[0],rid,order(0,"end_turn"))["code"] == "request_id_conflict"
    assert view(actors[0])["view"]["units"][0]["pos"] == [1,0]
    assert send(actors[0],str(uuid.uuid4()),order(1,"end_turn"))["revision"] == 2
    assert send(actors[0],rid,move,NoEngine()) == accepted

    def race(command, ids, revision, actor):
        barrier = threading.Barrier(2)
        class SynchronizedEngine:
            def apply(self, *args):
                barrier.wait(timeout=15)
                return engine.apply(*args)
        synchronized = SynchronizedEngine()
        with ThreadPoolExecutor(max_workers=2) as pool:
            futures = [pool.submit(send,actor,request,command,synchronized) for request in ids]
            results = [f.result(timeout=60) for f in futures]
        assert_counts(match,revision)
        return results

    ids = [str(uuid.uuid4()),str(uuid.uuid4())]
    results = race(order(2,"move",{"unit":"map_1","x":8,"y":7}),ids,3,actors[1])
    assert sorted(x["code"] for x in results) == ["accepted","stale_revision"], results
    duplicate = str(uuid.uuid4())
    results = race(order(3,"end_turn"),[duplicate,duplicate],4,actors[1])
    assert results == [{"ok":True,"code":"accepted","revision":4}]*2, results
    assert view(actors[0])["view"]["active_seat"] == 0
    assert view(actors[1])["view"]["units"][0]["pos"] == [8,7]
    assert_counts(other_match,0)
    print("PASS joint online integration: Godot, PostgreSQL, privacy, replay and concurrent CAS")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot",type=Path,required=True)
    parser.add_argument("--root",type=Path,default=ROOT)
    args = parser.parse_args()
    run(args.godot.resolve(),args.root.resolve())
