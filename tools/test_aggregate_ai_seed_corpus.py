"""Synthetic contract tests only; actual results come from the Godot jobs."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from aggregate_ai_seed_corpus import aggregate, markdown


class CorpusContract(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.commit = "a" * 40
        for t in range(4):
            for size in ("compact", "medium", "large"):
                folder = self.root / f"seed-corpus-{t}-{size}"
                folder.mkdir()
                (folder / "commit.txt").write_text(self.commit)
                rows = []
                for seed in (74220+t, 38564+t):
                    fingerprint = hashlib.sha256(f"{t}/{size}/{seed}".encode()).hexdigest()
                    for fog in (False, True):
                        for first in (0, 1):
                            rows.append(dict(template=t,size_name=size,seed=seed,fog=fog,
                                             first=first,winner=first,initiative_outcome="first_win",
                                             urgent_relays=[0,0],terrain_sha256=fingerprint))
                (folder / "games.jsonl").write_text("\n".join(map(json.dumps, rows)))
        self.file = self.root / "seed-corpus-0-compact" / "games.jsonl"

    def mutate(self, func):
        rows = [json.loads(line) for line in self.file.read_text().splitlines()]
        func(rows)
        self.file.write_text("\n".join(map(json.dumps, rows)))

    def test_complete(self):
        report = aggregate(self.root, self.commit)
        self.assertEqual(report["games"]["first_win"], 96)
        self.assertEqual(report["initiative_pairs"]["starter"], 48)
        self.assertEqual(report["map_configurations"], 24)
        self.assertIn("96", markdown(report))

    def test_missing(self):
        self.mutate(lambda rows: rows.pop())
        with self.assertRaises(ValueError):
            aggregate(self.root, self.commit)

    def test_duplicate(self):
        self.mutate(lambda rows: rows.__setitem__(1, rows[0]))
        with self.assertRaises(ValueError):
            aggregate(self.root, self.commit)

    def test_wrong_commit(self):
        (self.file.parent / "commit.txt").write_text("b" * 40)
        with self.assertRaises(ValueError):
            aggregate(self.root, self.commit)

    def test_wrong_outcome(self):
        self.mutate(lambda rows: rows[0].update(winner=1))
        with self.assertRaises(ValueError):
            aggregate(self.root, self.commit)

    def test_changed_terrain(self):
        self.mutate(lambda rows: rows[1].update(terrain_sha256="f"*64))
        with self.assertRaises(ValueError):
            aggregate(self.root, self.commit)

    def test_censored_not_win(self):
        self.mutate(lambda rows: rows[0].update(winner=-1,initiative_outcome="censored"))
        report = aggregate(self.root, self.commit)
        self.assertEqual(report["games"], {"first_win":95,"second_win":0,"censored":1})
        self.assertEqual(report["initiative_pairs"]["censored"], 1)


if __name__ == "__main__":
    unittest.main()
