#!/usr/bin/env python3
"""Actual reusable Godot workers versus the one-shot reference, no database."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import secrets
import sys
import tempfile
import threading

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests"))
from online_process_acceptance import Host, blank_map, free_port
from godot_process_engine import GodotProcessEngine
from persistent_engine import PersistentEngine


def fixture(binary, root):
    with tempfile.TemporaryDirectory(prefix="tarvoka-pool-qa-") as folder:
        path = Path(folder)
        host = Host(binary, root, path, {"mode":"create","port":free_port(),
                    "journal_prefix":str(path/"journal"),"map":blank_map(),
                    "tokens":[secrets.token_hex(32),secrets.token_hex(32)]})
        host.stop()
        record = json.loads((path/"journal.0.json").read_text())
        payload = record["payload"]
        assert record["generation"] == 0
        assert record["sha256"] == hashlib.sha256(("0:"+payload).encode()).hexdigest()
        return json.loads(payload)["snapshot"]


def order(revision, kind, args=None):
    return json.dumps({"version":1,"revision":revision,"kind":kind,"args":args or {}},sort_keys=True)


def run(binary, root):
    base = [str(binary),"--headless","--max-fps","60","--path",str(root),"--script"]
    command = base+["res://scripts/online/PersistentOrderWorkerV1.gd","--"]
    reference = GodotProcessEngine(base+["res://scripts/online/TrustedOrderWorkerV1.gd","--"])
    snapshot = fixture(binary,root)
    move = order(0,"move",{"unit":"map_0","x":1,"y":0})
    end = order(1,"end_turn")
    with PersistentEngine(command,size=1) as pool:
        first = pool.view(snapshot,0,0)
        pid = pool.workers[0].process.pid
        assert first == reference.view(snapshot,0,0)
        assert [u["id"] for u in first["view"]["units"]] == ["map_0"]
        assert pool.view(snapshot,1,0) == reference.view(snapshot,1,0)
        assert pool.apply(snapshot,1,0,move) == reference.apply(snapshot,1,0,move)
        moved = pool.apply(snapshot,0,0,move)
        expected = reference.apply(snapshot,0,0,move)
        assert moved == expected and moved["ok"] and moved["revision"] == 1
        next_ = pool.apply(moved["snapshot"],0,1,end)
        assert next_ == reference.apply(expected["snapshot"],0,1,end)
        assert next_["ok"] and next_["revision"] == 2
        assert pool.view(next_["snapshot"],1,2)["view"]["active_seat"] == 1
        assert pool.view(snapshot,0,0) == first
        assert pool.workers[0].process.pid == pid
        # Corrupt trusted job must fail the process, then a fresh lease recovers.
        try:
            pool.view("invalid snapshot",0,0)
        except (RuntimeError,TimeoutError):
            pass
        else:
            raise AssertionError("invalid snapshot accepted")
        assert pool.view(snapshot,0,0) == first
        assert pool.workers[0].process.pid != pid
    with PersistentEngine(command,size=2,acquire_timeout=2) as pool:
        barrier = threading.Barrier(2)
        def read(seat):
            barrier.wait(timeout=3)
            return pool.view(snapshot,seat,0)
        with ThreadPoolExecutor(max_workers=2) as executor:
            a,b = list(executor.map(read,[0,1]))
        assert [u["id"] for u in a["view"]["units"]] == ["map_0"]
        assert [u["id"] for u in b["view"]["units"]] == ["map_1"]
        assert len({w.process.pid for w in pool.workers}) == 2
    print("PASS persistent Godot pool: reference parity, fresh authority, fault recovery and parallel isolation")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--godot",type=Path,required=True)
    parser.add_argument("--root",type=Path,default=ROOT)
    args=parser.parse_args()
    run(args.godot.resolve(),args.root.resolve())
