import hashlib
import unittest
from unittest.mock import MagicMock

from authority_worker import PostgresStore, canonical_order, submit

IDS = [f"00000000-0000-0000-0000-{i:012d}" for i in (1, 2, 3)]
ORDER = {"version": 1, "revision": 0, "kind": "end_turn", "args": {}}
READY = {"ok": True, "code": "ready", "revision": 0, "seat": 0, "snapshot": "{}"}
ACCEPTED = {"ok": True, "code": "accepted", "revision": 1}


class WorkerTests(unittest.TestCase):
    def setUp(self):
        self.store, self.engine = MagicMock(), MagicMock()
        self.store.prepare.return_value = READY.copy()
        self.engine.apply.return_value = {**ACCEPTED, "snapshot": '{"candidate":true}'}
        self.store.commit.return_value = ACCEPTED.copy()

    def call(self, order=ORDER):
        return submit(self.store, self.engine, match_id=IDS[0], actor_id=IDS[1],
                      request_id=IDS[2], order=order, ruleset="pinned-v1")

    def test_canonical_and_commit(self):
        self.assertEqual(self.call(), ACCEPTED)
        raw = canonical_order(ORDER)
        self.engine.apply.assert_called_once_with("{}", 0, 0, raw)
        self.store.commit.assert_called_once_with(*IDS, hashlib.sha256(raw.encode()).hexdigest(),
                                                  0, "pinned-v1", '{"candidate":true}')
        self.assertEqual(raw, canonical_order(dict(reversed(list(ORDER.items())))))

    def test_replay_skips_engine(self):
        self.store.prepare.return_value = {**ACCEPTED, "snapshot": "secret"}
        self.assertEqual(self.call(), ACCEPTED)
        self.engine.apply.assert_not_called()
        self.store.commit.assert_not_called()

    def test_stale_and_unauthorized(self):
        for result in ({"ok": False, "code": "stale_revision", "revision": 2},
                       {"ok": False, "code": "unavailable"}):
            self.store.prepare.return_value = {**result, "secret": "do not forward"}
            self.assertEqual(self.call(), result)
        self.engine.apply.assert_not_called()

    def test_bad_envelopes(self):
        for order in ({**ORDER, "revision": True}, {**ORDER, "version": 1.0},
                      {**ORDER, "seat": 0}, {**ORDER, "args": {"x": float("nan")}},
                      {**ORDER, "args": {"x": "a" * 3000}}):
            self.assertEqual(self.call(order), {"ok": False, "code": "invalid_request"})
        self.store.prepare.assert_not_called()

    def test_rejected_engine_does_not_write(self):
        rejection = {"ok": False, "code": "illegal_order", "revision": 0}
        self.engine.apply.return_value = {**rejection, "snapshot": "secret"}
        self.assertEqual(self.call(), rejection)
        self.store.commit.assert_not_called()

    def test_concurrent_replay_after_engine_rejection(self):
        self.store.prepare.side_effect = [READY, ACCEPTED]
        self.engine.apply.return_value = {"ok": False, "code": "illegal_order", "revision": 0}
        self.assertEqual(self.call(), ACCEPTED)
        self.store.commit.assert_not_called()

    def test_bad_private_result(self):
        self.store.prepare.return_value = {**READY, "seat": True}
        self.assertEqual(self.call(), {"ok": False, "code": "unavailable"})
        self.engine.apply.assert_not_called()

    def test_bad_candidate(self):
        self.engine.apply.return_value = {**ACCEPTED, "snapshot": None}
        self.assertEqual(self.call(), {"ok": False, "code": "invalid_transition"})
        self.store.commit.assert_not_called()

    def test_commit_conflict_and_exception(self):
        stale = {"ok": False, "code": "stale_revision", "revision": 1}
        self.store.commit.return_value = stale
        self.assertEqual(self.call(), stale)
        self.store.commit.side_effect = RuntimeError("private password")
        self.assertEqual(self.call(), {"ok": False, "code": "unavailable"})

    def test_db_commit_and_rollback(self):
        connection = MagicMock()
        cursor = connection.cursor.return_value.__enter__.return_value
        cursor.fetchone.return_value = (ACCEPTED,)
        db = PostgresStore(lambda: connection)
        self.assertEqual(db.commit(*IDS, "a" * 64, 0, "v1", "{}"), ACCEPTED)
        query, args = cursor.execute.call_args.args
        self.assertIn("%s::uuid", query)
        self.assertNotIn(IDS[0], query)
        self.assertEqual(args[0], IDS[0])
        connection.commit.assert_called_once()
        connection.close.assert_called_once()
        connection.commit.side_effect = OSError("ambiguous commit")
        with self.assertRaises(OSError):
            db.commit(*IDS, "a" * 64, 0, "v1", "{}")
        connection.rollback.assert_called_once()
        self.assertEqual(connection.close.call_count, 2)


if __name__ == "__main__":
    unittest.main(verbosity=2)
