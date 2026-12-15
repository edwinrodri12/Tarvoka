#!/usr/bin/env python3
"""Independent-process loopback acceptance. No cloud services or persistent player data."""
import argparse
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import tempfile
import time
import unittest

MAX_REPLY = 262144


def exchange(port, request, *, split=False):
    packet = json.dumps(request, separators=(",", ":")).encode() + b"\n"
    with socket.create_connection(("127.0.0.1", port), timeout=3) as client:
        client.settimeout(3)
        if split:
            middle = len(packet) // 2
            client.sendall(packet[:middle])
            time.sleep(0.03)
            client.sendall(packet[middle:])
        else:
            client.sendall(packet)
        response = bytearray()
        while len(response) <= MAX_REPLY:
            chunk = client.recv(min(4096, MAX_REPLY + 1 - len(response)))
            if not chunk:
                raise RuntimeError("host closed before complete receipt")
            response.extend(chunk)
            if b"\n" in response:
                line, trailing = response.split(b"\n", 1)
                if trailing or len(response) > MAX_REPLY:
                    raise RuntimeError("invalid response framing")
                result = json.loads(line)
                if not isinstance(result, dict):
                    raise RuntimeError("invalid response shape")
                return result
        raise RuntimeError("response exceeds limit")


def view(token):
    return {"op": "view", "token": token}


def submit(token, request_id, revision, kind, args=None):
    return {"op": "submit", "token": token, "id": request_id,
            "order": {"version": 1, "revision": revision, "kind": kind,
                      "args": {} if args is None else args}}


def blank_map():
    return {"schema_version": 1, "title": "Process QA", "player_count": 2,
            "terrain": [["plain"] * 10 for _ in range(8)],
            "units": [{"seat": 0, "role": "line", "x": 0, "y": 0},
                      {"seat": 1, "role": "line", "x": 9, "y": 7}], "fog": True}


def free_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


class Host:
    def __init__(self, binary, root, folder, config):
        self.process = None
        self.port = config["port"]
        self.config = folder / "host.json"
        self.log = folder / "host.log"
        fd = os.open(self.config, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as file:
            json.dump(config, file)
        with self.log.open("w", encoding="utf-8") as log:
            self.process = subprocess.Popen(
                [str(binary), "--headless", "--max-fps", "60", "--path", str(root),
                 "--script", "res://scripts/online/LocalHostMainV1.gd", "--", str(self.config)],
                stdout=log, stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 15
            while time.monotonic() < deadline:
                if self.process.poll() is not None:
                    raise RuntimeError("host exited before readiness")
                output = self.log.read_text(errors="replace")
                if "ONLINE_HOST_READY" in output:
                    return
                time.sleep(0.05)
            raise RuntimeError("host readiness timeout")
        except BaseException:
            self.stop()
            raise

    def stop(self):
        if self.process is None:
            return
        if self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=5)
        output = self.log.read_text(errors="replace")
        if any(marker in output for marker in ("SCRIPT ERROR:", "Assertion failed", "ERROR:")):
            raise RuntimeError("host emitted engine errors; inspect isolated CI log")


def run(binary, root):
    with tempfile.TemporaryDirectory(prefix="tarvoka-online-qa-") as directory:
        folder = Path(directory)
        tokens = [secrets.token_hex(32), secrets.token_hex(32)]
        config = {"mode": "create", "port": free_port(),
                  "journal_prefix": str(folder / "journal"), "tokens": tokens,
                  "map": blank_map()}
        host = Host(binary, root, folder, config)
        try:
            assert exchange(host.port, view("a" * 64))["code"] == "unauthorized"
            a = exchange(host.port, view(tokens[0]), split=True)["view"]
            b = exchange(host.port, view(tokens[1]))["view"]
            assert [u["id"] for u in a["units"]] == ["map_0"]
            assert [u["id"] for u in b["units"]] == ["map_1"]
            assert a["terrain"][7][9] == b["terrain"][0][0] == "unknown"
            assert not exchange(host.port, submit(tokens[1], "wrong", 0, "end_turn"))["ok"]
            move = submit(tokens[0], "move", 0, "move", {"unit": "map_0", "x": 1, "y": 0})
            receipt = exchange(host.port, move, split=True)
            assert receipt == {"ok": True, "code": "accepted", "revision": 1}
            assert exchange(host.port, move) == receipt
            assert exchange(host.port, submit(tokens[0], "end", 1, "end_turn"))["ok"]
        finally:
            host.stop()
        config.pop("map")
        config["mode"] = "recover"
        config["port"] = free_port()
        host = Host(binary, root, folder, config)
        try:
            assert exchange(host.port, move) == receipt
            assert exchange(host.port, view(tokens[1]))["view"]["revision"] == 2
            assert exchange(host.port, submit(tokens[1], "reply", 2, "end_turn"))["ok"]
            assert exchange(host.port, view(tokens[0]))["view"]["revision"] == 3
        finally:
            host.stop()
    print("PASS online independent processes: authenticated clients and durable restart")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    args = parser.parse_args()
    run(args.godot.resolve(), args.root.resolve())
