#!/usr/bin/env python3
"""Real Godot one-shot worker acceptance using a trusted local checkpoint."""
import argparse
import hashlib
import json
from pathlib import Path
import secrets
import subprocess
import tempfile

from online_process_acceptance import Host, blank_map, free_port, submit


def invoke(binary, root, folder, snapshot, seat, revision, order):
    with tempfile.TemporaryDirectory(dir=folder) as directory:
        source = Path(directory) / "input.json"
        target = Path(directory) / "output.json"
        source.write_text(json.dumps({"snapshot": snapshot, "seat": seat,
                                      "revision": revision, "order": json.dumps(order)}))
        source.chmod(0o600)
        process = subprocess.run(
            [str(binary), "--headless", "--path", str(root), "--script",
             "res://scripts/online/TrustedOrderWorkerV1.gd", "--", str(source), str(target)],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=15, check=True)
        assert not any(marker in process.stdout for marker in (b"SCRIPT ERROR:", b"ERROR:", b"Assertion failed"))
        return json.loads(target.read_text())


def run(binary, root):
    with tempfile.TemporaryDirectory(prefix="tarvoka-trusted-worker-qa-") as directory:
        folder = Path(directory)
        tokens = [secrets.token_hex(32), secrets.token_hex(32)]
        host = Host(binary, root, folder, {"mode": "create", "port": free_port(),
                    "journal_prefix": str(folder / "journal"), "tokens": tokens,
                    "map": blank_map()})
        host.stop()
        envelope = json.loads((folder / "journal.0.json").read_text())
        payload = envelope["payload"]
        assert envelope["generation"] == 0
        assert envelope["sha256"] == hashlib.sha256(("0:" + payload).encode()).hexdigest()
        snapshot = json.loads(payload)["snapshot"]
        move = submit(tokens[0], "move", 0, "move", {"unit":"map_0","x":1,"y":0})["order"]
        rejected = invoke(binary, root, folder, snapshot, 1, 0, move)
        assert rejected == {"ok": False, "code": "not_available", "revision": 0}
        result = invoke(binary, root, folder, snapshot, 0, 0, move)
        assert result["ok"] and result["revision"] == 1
        assert json.loads(result["snapshot"])["units"][0]["pos"] == [1,0]
        stale = invoke(binary, root, folder, result["snapshot"], 0, 1, move)
        assert stale == {"ok": False, "code": "stale_revision", "revision": 1}
        end = submit(tokens[0], "end", 1, "end_turn")["order"]
        next_ = invoke(binary, root, folder, result["snapshot"], 0, 1, end)
        assert next_["ok"] and next_["revision"] == 2
        assert json.loads(next_["snapshot"])["faction"] == 1
    print("PASS trusted Godot worker: authority, snapshot transition, stale and turn")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    args = parser.parse_args()
    run(args.godot.resolve(), args.root.resolve())
