"""Synthetic data contract checks; never counted as real matches."""
import copy
import json
from pathlib import Path
import tempfile
import unittest
from aggregate_ai_full_match_parity import FIXTURES, compare, read_league


class Contract(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.commit = "a" * 40
        for fixture, (maps, seed, dims, weather) in FIXTURES.items():
            folder = self.root / ("relay-candidate-" + fixture)
            folder.mkdir()
            (folder / "commit.txt").write_text(self.commit)
            rows = []
            for map_id in maps:
                for fog in (False, True):
                    for first in (0, 1):
                        for adapted in (0, 1):
                            rows.append(dict(fixture=fixture,map=map_id,seed=seed,dims=dims,weather=weather,
                                fog=fog,first=first,adapted_side=adapted,initial_sha256="b"*64,
                                final_sha256="c"*64,winner=first,
                                outcome="adapted_win" if first==adapted else "baseline_win",stop="victory",
                                phases=8,actions=12,retreats=[0,1],attacks=[2,3],cpu_us=[4,5],
                                max_step_us=[2,3],purchases=[1,2],spend=[200,400],urgent_relays=[0,1],
                                opening_trace=[dict(phase=1,side=first,orders=3)]))
            (folder / "games.jsonl").write_text("\n".join(map(json.dumps, rows)))
        self.path = self.root / "relay-candidate-original" / "games.jsonl"

    def load(self):
        return read_league(self.root,self.commit)

    def mutate(self, change):
        rows = [json.loads(s) for s in self.path.read_text().splitlines()]
        change(rows)
        self.path.write_text("\n".join(map(json.dumps,rows)))

    def test_equal(self):
        base = self.load()
        self.assertEqual(compare(base,copy.deepcopy(base))["identical_behavior"],48)

    def test_runtime_excluded(self):
        base = self.load()
        other = copy.deepcopy(base)
        for row in other.values():
            row["cpu_us"] = [1000,2000]
            row["max_step_us"] = [500,600]
        self.assertEqual(compare(base,other)["matches"],48)

    def test_behavior_change(self):
        base = self.load()
        for field, value in (("final_sha256","f"*64),("actions",13),("opening_trace",[]),("purchases",[2,3])):
            with self.subTest(field=field):
                other = copy.deepcopy(base)
                next(iter(other.values()))[field] = value
                with self.assertRaises(ValueError): compare(base,other)

    def test_duplicate(self):
        self.mutate(lambda r:r.__setitem__(1,r[0]))
        with self.assertRaises(ValueError): self.load()

    def test_missing(self):
        self.mutate(lambda r:r.pop())
        with self.assertRaises(ValueError): self.load()

    def test_bad_commit(self):
        (self.path.parent/"commit.txt").write_text("f"*40)
        with self.assertRaises(ValueError): self.load()

    def test_bad_outcome(self):
        self.mutate(lambda r:r[0].update(outcome="censored"))
        with self.assertRaises(ValueError): self.load()

    def test_initial_drift(self):
        self.mutate(lambda r:r[0].update(initial_sha256="f"*64))
        with self.assertRaises(ValueError): self.load()

    def test_fixture_weather(self):
        self.mutate(lambda r:r[0].update(weather="snow"))
        with self.assertRaises(ValueError): self.load()

    def test_extra_field(self):
        self.mutate(lambda r:r[0].update(extra=True))
        with self.assertRaises(ValueError): self.load()


if __name__ == "__main__":
    unittest.main()
