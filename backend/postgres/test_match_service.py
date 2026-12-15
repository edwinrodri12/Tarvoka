import json
import threading
import unittest
from unittest.mock import MagicMock

from match_service import Admission, MatchService

MATCH, ACTOR, REQUEST = [f"00000000-0000-0000-0000-{i:012d}" for i in (1, 2, 3)]
PATH = "/v1/matches/" + MATCH
ORDER = {"version": 1, "revision": 0, "kind": "end_turn", "args": {}}
AUTH = "Bearer verified-token"


class ServiceTests(unittest.TestCase):
    def setUp(self):
        self.store, self.engine, self.auth = MagicMock(), MagicMock(), MagicMock(return_value=ACTOR)
        self.store.prepare.return_value = {"ok": True, "code": "accepted", "revision": 1}
        self.service = MatchService(self.store, self.engine, self.auth, "pinned-v1")

    def post(self, body=None, auth=AUTH):
        if body is None:
            body = json.dumps({"request_id": REQUEST, "order": ORDER}).encode()
        return self.service.handle("POST", PATH + "/orders", auth, body)

    def test_identity_and_ruleset_bound_server_side(self):
        self.assertEqual(self.post(), (200, {"ok": True, "code": "accepted", "revision": 1}))
        self.auth.assert_called_once_with("verified-token")
        args = self.store.prepare.call_args.args
        self.assertEqual(args[:3], (MATCH, ACTOR, REQUEST))
        self.assertEqual(args[-1], "pinned-v1")
        self.engine.apply.assert_not_called()

    def test_injected_identity_or_ruleset(self):
        for key in ("actor_id", "seat", "ruleset", "snapshot"):
            body = json.dumps({"request_id": REQUEST, "order": ORDER, key: ACTOR}).encode()
            self.assertEqual(self.post(body)[0], 400)
        self.store.prepare.assert_not_called()

    def test_nested_duplicate_keys(self):
        body = ('{"request_id":"' + REQUEST + '","order":{"version":1,"revision":0,"revision":1,"kind":"end_turn","args":{}}}').encode()
        self.assertEqual(self.post(body)[0], 400)
        self.store.prepare.assert_not_called()

    def test_invalid_json_and_bounds(self):
        for body in (b"{", b"[]", b"\xff", b" " * 4097, b'{"x":NaN}'):
            self.assertIn(self.post(body)[0], (400, 413))
        self.store.prepare.assert_not_called()

    def test_credentials_rejected(self):
        for header in (None, "Basic abc", "Bearer a b", "Bearer a\n", "Bearer " + "x" * 8193):
            self.assertEqual(self.post(auth=header)[0], 401)
        self.auth.assert_not_called()
        self.auth.return_value = None
        self.assertEqual(self.post()[0], 401)
        self.store.prepare.assert_not_called()

    def test_provider_failure(self):
        self.auth.side_effect = RuntimeError("secret credentials")
        self.assertEqual(self.post(), (503, {"ok": False, "code": "unavailable"}))
        self.store.prepare.assert_not_called()

    def test_routes_and_methods(self):
        for path in (PATH + "?actor=x", PATH + "/", PATH.replace(MATCH, "x" * 36)):
            self.assertEqual(self.service.handle("GET", path, AUTH)[0], 404)
        self.assertEqual(self.service.handle("DELETE", PATH, AUTH)[0], 405)
        self.auth.assert_not_called()

    def test_scoped_projection(self):
        self.store.load.return_value = {"ok": True, "code": "ready", "ruleset": "pinned-v1", "seat": 0, "revision": 0, "snapshot": "{}"}
        view = {"version": 1, "revision": 0, "active_seat": 0, "winner": -1,
                "units": [], "terrain": [["unknown"] * 10 for _ in range(8)],
                "fog": [["unknown"] * 10 for _ in range(8)]}
        self.engine.view.return_value = {"ok": True, "view": view}
        self.assertEqual(self.service.handle("GET", PATH, AUTH), (200, {"ok": True, "view": view}))
        self.store.load.assert_called_once_with(MATCH, ACTOR)
        self.engine.view.return_value = {"ok": True, "view": {**view, "snapshot": "secret"}}
        self.assertEqual(self.service.handle("GET", PATH, AUTH), (404, {"ok": False, "code": "unavailable"}))

    def test_conflict_preserved(self):
        self.store.prepare.return_value = {"ok": False, "code": "stale_revision", "revision": 2, "snapshot": "private"}
        self.assertEqual(self.post(), (409, {"ok": False, "code": "stale_revision", "revision": 2}))

    def test_rate_limit_and_refill(self):
        now = [0.0]
        self.service.admission = Admission(burst=2, clock=lambda: now[0])
        self.assertEqual([self.post()[0] for _ in range(3)], [200, 200, 429])
        now[0] = 1.0
        self.assertEqual(self.post()[0], 200)
        self.assertEqual(self.store.prepare.call_count, 3)

    def test_actor_table_bound(self):
        now = [0.0]
        limiter = Admission(burst=1, max_actors=1, clock=lambda: now[0])
        self.assertTrue(limiter.allow("a"))
        self.assertFalse(limiter.allow("b"))
        self.assertEqual(len(limiter.entries), 1)
        now[0] = 1
        self.assertTrue(limiter.allow("b"))
        self.assertEqual(list(limiter.entries), ["b"])

    def test_inflight_busy_and_release(self):
        entered, release = threading.Event(), threading.Event()
        self.service.admission = Admission(concurrent=1)
        def authenticate(token):
            entered.set()
            if not release.wait(3):
                raise RuntimeError("timeout")
            return ACTOR
        self.service.authenticate = authenticate
        replies = []
        thread = threading.Thread(target=lambda: replies.append(self.post()))
        thread.start()
        try:
            self.assertTrue(entered.wait(2))
            self.assertEqual(self.post(), (503, {"ok": False, "code": "busy"}))
        finally:
            release.set()
            thread.join(3)
        self.assertFalse(thread.is_alive())
        self.assertEqual(replies[0][0], 200)
        self.assertEqual(self.post()[0], 200)


if __name__ == "__main__":
    unittest.main(verbosity=2)
