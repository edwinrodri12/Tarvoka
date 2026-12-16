"""Loopback protocol fixture; no production accounts, database or public service."""
import argparse
import http.client
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from pathlib import Path
import subprocess
import threading
import tempfile
import unittest
import uuid

A = "00000000-0000-0000-0000-000000000001"
B = "00000000-0000-0000-0000-000000000002"
M = "00000000-0000-0000-0000-000000000003"
MATCH = "/v1/matches/" + M
TOKEN1 = "Bearer qa.token.one"
TOKEN2 = "Bearer qa.token.two"


class Fixture:
    def __init__(self):
        self.step = 0
        self.accepted = 0
        self.original = None
        self.errors = []

    def view(self):
        terrain = [["unknown"] * 10 for _ in range(8)]
        fog = [["unknown"] * 10 for _ in range(8)]
        terrain[0][0], fog[0][0] = "plain", "visible"
        return {"ok": True, "view": {"version": 1, "revision": self.accepted,
                "active_seat": self.accepted, "winner": -1, "terrain": terrain,
                "fog": fog, "units": [{"id": "map_0", "role": "line", "faction": 0,
                                          "hp": 10, "pos": [0, 0]}]}}

    def dispatch(self, method, path, auth, raw):
        expected = [("GET", "/v1/profile", TOKEN1), ("GET", "/v1/inbox/matches", TOKEN1),
                    ("GET", MATCH, TOKEN1), ("POST", MATCH + "/orders", TOKEN1),
                    ("POST", MATCH + "/orders", TOKEN2), ("GET", MATCH, TOKEN2),
                    ("GET", "/v1/profile", TOKEN2), ("GET", "/v1/profile", TOKEN2)]
        if self.step >= len(expected) or (method, path, auth) != expected[self.step]:
            raise ValueError("unexpected request sequence or credential")
        if method == "GET" and raw:
            raise ValueError("unexpected GET body")
        step = self.step
        if step in (3, 4):
            data = json.loads(raw)
            if set(data) != {"request_id", "order"} or data["order"] != {"version": 1, "revision": 0, "kind": "end_turn", "args": {}}:
                raise ValueError("unexpected order")
            request_id = uuid.UUID(data["request_id"])
            if request_id.version != 4 or str(request_id) != data["request_id"]:
                raise ValueError("invalid request UUID")
            if step == 4 and raw != self.original:
                raise ValueError("retry changed original bytes")
        self.step += 1
        if step == 0:
            return 200, {"ok": True, "handle": "player_a", "discoverable": False}, {}
        if step == 1:
            return 200, {"ok": True, "items": [{"id": M, "opponent": B, "ruleset": "qa-v1",
                    "seat": 0, "revision": 0, "active_seat": 0, "winner": -1}], "next": None}, {}
        if step in (2, 5):
            return 200, self.view(), {}
        if step == 3:
            self.original = raw
            self.accepted += 1
            return 503, {"ok": False, "code": "busy"}, {}
        if step == 4:
            return 200, {"ok": True, "code": "accepted", "revision": 1}, {}
        if step == 6:
            return 302, {"ok": False}, {"Location": "/redirect-trap"}
        return 401, {"ok": False, "code": "unauthorized"}, {}


def serve(fixture):
    class Handler(BaseHTTPRequestHandler):
        def setup(self):
            super().setup()
            self.connection.settimeout(5)

        def log_message(self, *args):
            pass

        def handle_request(self):
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 <= size <= 4096:
                    raise ValueError("request body bound")
                raw = self.rfile.read(size)
                if len(raw) != size:
                    raise ValueError("short body")
                status, result, headers = fixture.dispatch(self.command, self.path,
                    self.headers.get("Authorization"), raw)
            except Exception:
                fixture.errors.append("invalid fixture request")
                status, result, headers = 400, {"ok": False, "code": "invalid_request"}, {}
            response = json.dumps(result, separators=(",", ":")).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(response)))
            for key, value in headers.items():
                self.send_header(key, value)
            self.end_headers()
            self.wfile.write(response)

        do_GET = do_POST = handle_request

    return HTTPServer(("127.0.0.1", 0), Handler)


def run(binary, root):
    fixture = Fixture()
    with serve(fixture) as server:
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            with tempfile.TemporaryDirectory(prefix="tarvoka-order-journal-") as journal:
                command = [str(binary), "--headless", "--path", str(root), "--script",
                           "res://tests/test_online_android_http.gd", "--",
                           f"http://127.0.0.1:{server.server_port}", journal]
                phases = [("first", "PASS Android journal phase one: ambiguous order persisted"),
                          ("recover", "PASS Android journal phase two: restart recovery, redirect rejection and expiry")]
                for index, (phase, marker) in enumerate(phases):
                    result = subprocess.run(command + [phase], stdout=subprocess.PIPE,
                                            stderr=subprocess.STDOUT, timeout=40, check=True, text=True)
                    assert marker in result.stdout
                    assert not any(error in result.stdout for error in ("SCRIPT ERROR:", "ERROR:", "Assertion failed"))
                    assert fixture.step == (4 if index == 0 else 8) and fixture.accepted == 1 and not fixture.errors
                    assert len(list(Path(journal).glob("*.json"))) == (1 if index == 0 else 0)
                    assert not list(Path(journal).glob("*.tmp"))
        finally:
            server.shutdown()
            worker.join(5)
        assert not worker.is_alive()
    print("PASS Android online HTTP fixture: two processes, eight requests, one committed order and exact replay")


class FixtureTests(unittest.TestCase):
    def setUp(self):
        self.fixture = Fixture()
        self.raw = json.dumps({"request_id": str(uuid.uuid4()), "order": {"version": 1,
                    "revision": 0, "kind": "end_turn", "args": {}}}, sort_keys=True).encode()

    def advance(self):
        for path in ("/v1/profile", "/v1/inbox/matches", MATCH):
            self.assertEqual(self.fixture.dispatch("GET", path, TOKEN1, b"")[0], 200)
        self.assertEqual(self.fixture.dispatch("POST", MATCH + "/orders", TOKEN1, self.raw)[0], 503)

    def test_exact_replay_and_state(self):
        self.advance()
        self.assertEqual(self.fixture.dispatch("POST", MATCH + "/orders", TOKEN2, self.raw)[1],
                         {"ok": True, "code": "accepted", "revision": 1})
        self.assertEqual(self.fixture.dispatch("GET", MATCH, TOKEN2, b"")[1]["view"]["revision"], 1)
        self.assertEqual(self.fixture.dispatch("GET", "/v1/profile", TOKEN2, b"")[0], 302)
        self.assertEqual(self.fixture.dispatch("GET", "/v1/profile", TOKEN2, b"")[0], 401)
        self.assertEqual((self.fixture.step, self.fixture.accepted), (8, 1))

    def test_changed_retry_and_wrong_token(self):
        self.advance()
        with self.assertRaises(ValueError):
            self.fixture.dispatch("POST", MATCH + "/orders", TOKEN2, self.raw + b" ")
        with self.assertRaises(ValueError):
            self.fixture.dispatch("POST", MATCH + "/orders", TOKEN1, self.raw)
        self.assertEqual((self.fixture.step, self.fixture.accepted), (4, 1))

    def test_actual_http_and_unexpected_redirect(self):
        with serve(self.fixture) as server:
            worker = threading.Thread(target=server.serve_forever, daemon=True)
            worker.start()
            try:
                for path, status in (("/v1/profile", 200), ("/redirect-trap", 400)):
                    client = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=3)
                    try:
                        client.request("GET", path, headers={"Authorization": TOKEN1})
                        result = client.getresponse()
                        self.assertEqual(result.status, status)
                        self.assertEqual(result.getheader("Cache-Control"), "no-store")
                        result.read()
                    finally:
                        client.close()
                self.assertEqual(self.fixture.step, 1)
                self.assertEqual(len(self.fixture.errors), 1)
            finally:
                server.shutdown()
                worker.join(5)
            self.assertFalse(worker.is_alive())


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", type=Path)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        unittest.main(argv=[__file__], verbosity=2)
    else:
        if args.godot is None:
            parser.error("--godot is required without --self-test")
        run(args.godot.resolve(), args.root.resolve())
