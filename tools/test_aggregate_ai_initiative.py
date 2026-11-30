"""Synthetic contract tests: these rows are not Godot results."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from aggregate_ai_initiative import FIXTURES, PAIRS, keyspace, read_games, summarize, markdown


class InitiativeContract(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.commit = "a" * 40
        for comparison in (*PAIRS, "self_play"):
            for fixture, (seed, dims) in FIXTURES.items():
                folder = self.root / f"ai-initiative-{comparison}-{fixture}"
                folder.mkdir()
                (folder / "commit.txt").write_text(self.commit)
                rows = []
                for lower, upper, cap, fog, first, adapted in sorted(keyspace(comparison)):
                    winner = 1 - first if cap else first
                    initial = hashlib.sha256(f"{fixture}/{cap}/{fog}/{first}".encode()).hexdigest()
                    rows.append(dict(fixture=fixture, comparison=comparison, seed=seed, dims=dims,
                                     weather="clear", map=0, balanced=cap, fog=fog, first=first,
                                     adapted_side=adapted, winner=winner, lower_candidate=lower,
                                     upper_candidate=upper, stop="victory",
                                     outcome="adapted_win" if winner == adapted else "baseline_win",
                                     initiative_outcome="starter" if winner == first else "responder",
                                     initial_sha256=initial, final_sha256="b"*64, urgent_relays=[0,0],
                                     opening_trace=[{"side":first,"orders":3 if cap else 7}]))
                (folder / "games.jsonl").write_text("\n".join(map(json.dumps,rows)))
        self.file = self.root / "ai-initiative-cautious_direct-compact" / "games.jsonl"

    def mutate(self, fn):
        rows = [json.loads(x) for x in self.file.read_text().splitlines()]
        fn(rows)
        self.file.write_text("\n".join(map(json.dumps,rows)))

    def report(self):
        return summarize(read_games(self.root,self.commit),self.commit)

    def test_complete_and_paired(self):
        r = self.report()
        self.assertEqual(r["records"],120)
        for c in r["comparisons"]:
            n = 24 if c["fixture"] == "all" else 8
            self.assertEqual(c["wins"],dict(lower=n//2,upper=n//2,censored=0))
            self.assertEqual(c["pairs"]["split"],n//2)
        for c in r["controls"]:
            n = 12 if c["fixture"] == "all" else 4
            self.assertEqual(c["cap_off"]["starter"],n)
            self.assertEqual(c["cap_on"]["responder"],n)
            self.assertEqual(c["matched_transitions"]["starter_to_responder"],n)
        self.assertIn("120 validated records",markdown(r))

    def test_duplicate(self):
        self.mutate(lambda r: r.__setitem__(1,r[0]))
        with self.assertRaises(ValueError):
            self.report()

    def test_missing(self):
        self.mutate(lambda r: r.pop())
        with self.assertRaises(ValueError):
            self.report()

    def test_wrong_commit(self):
        (self.file.parent/"commit.txt").write_text("b"*40)
        with self.assertRaises(ValueError):
            self.report()

    def test_initial_hash_mismatch(self):
        self.mutate(lambda r: r[0].update(initial_sha256="f"*64))
        with self.assertRaises(ValueError):
            self.report()

    def test_invalid_winner(self):
        self.mutate(lambda r: r[0].update(winner=2))
        with self.assertRaises(ValueError):
            self.report()

    def test_wrong_outcome(self):
        self.mutate(lambda r: r[0].update(initiative_outcome="starter"))
        with self.assertRaises(ValueError):
            self.report()

    def test_unexpected_relay_policy(self):
        self.mutate(lambda r: r[0].update(urgent_relays=[1,0]))
        with self.assertRaises(ValueError):
            self.report()

    def test_opening_cap(self):
        self.mutate(lambda r: r[0]["opening_trace"][0].update(orders=4))
        with self.assertRaises(ValueError):
            self.report()

    def test_censored_not_win(self):
        self.mutate(lambda r: r[0].update(winner=-1,stop="phase_cap",outcome="censored",initiative_outcome="censored"))
        r = self.report()
        c = next(x for x in r["comparisons"] if x["comparison"] == "cautious_direct" and x["fixture"] == "all")
        self.assertEqual(c["wins"]["censored"],1)
        self.assertEqual(sum(c["wins"].values()),24)
        self.assertEqual(c["pairs"]["censored"],1)


if __name__ == "__main__":
    unittest.main()
