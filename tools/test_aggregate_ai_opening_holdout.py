"""Synthetic contract checks, not actual battle results."""
import json
from pathlib import Path
import tempfile
import unittest
from aggregate_ai_opening_holdout import CAPS, WEATHERS, SIZES, CORE_PATH, variant_bytes, sha, read_games, summarize, markdown


class SweepContract(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.commit = "a"*40
        self.original = b"const MAX_FIRST_ORDERS := 3\nconst MAX_VALID_LIMIT := 3\n"
        for cap in CAPS:
            for size,dims in SIZES.items():
                folder = self.root/f"ai-opening-holdout-{cap}-{size}"
                folder.mkdir()
                (folder/"commit.txt").write_text(self.commit)
                (folder/"variant.sha256").write_text(sha(variant_bytes(self.original,cap))+"  "+CORE_PATH+"\n")
                patch = "" if cap == "3" else f"-const MAX_FIRST_ORDERS := 3\n+const MAX_FIRST_ORDERS := {cap}\n-const MAX_VALID_LIMIT := 3\n+const MAX_VALID_LIMIT := {cap}\n"
                (folder/"variant.patch").write_text(patch)
                rows = []
                for template in range(4):
                    for fog in (False,True):
                        for first in (0,1):
                            winner = 1-first if cap == "3" else first
                            rows.append(dict(cap=cap,fixture=size,dims=dims,weather=WEATHERS[template],map=0,
                                             template=template,seed=81140+template,first=first,fog=fog,
                                             terrain_sha256=sha(f"{size}/{template}".encode()),
                                             initial_sha256="b"*64,final_sha256="c"*64,winner=winner,
                                             outcome="adapted_win" if winner == 0 else "baseline_win",
                                             initiative_outcome="starter" if winner == first else "responder",
                                             adapted_side=0,stop="victory",urgent_relays=[0,0],
                                             opening_trace=[dict(phase=1,side=first,orders=3)]))
                (folder/"games.jsonl").write_text("\n".join(map(json.dumps,rows)))
        self.file = self.root/"ai-opening-holdout-3-compact"/"games.jsonl"

    def mutate(self, fn):
        rows = [json.loads(x) for x in self.file.read_text().splitlines()]
        fn(rows)
        self.file.write_text("\n".join(map(json.dumps,rows)))

    def report(self):
        return summarize(read_games(self.root,self.commit,self.original),self.commit)

    def test_complete(self):
        report = self.report()
        self.assertEqual(report["records"],96)
        self.assertEqual(len(report["mirrored_pairs"]),48)
        row = next(r for r in report["matched_vs_cap3"] if r["cap"] == "4" and r["size"] == "all")
        self.assertEqual(row["matched"]["responder_to_starter"],48)
        self.assertIn("96 validated games",markdown(report))

    def test_wrong_digest(self):
        (self.file.parent/"variant.sha256").write_text("f"*64+"  "+CORE_PATH)
        with self.assertRaises(ValueError): self.report()

    def test_wrong_patch(self):
        (self.root/"ai-opening-holdout-4-compact"/"variant.patch").write_text("+unrelated change")
        with self.assertRaises(ValueError): self.report()

    def test_duplicate(self):
        self.mutate(lambda r:r.__setitem__(1,r[0]))
        with self.assertRaises(ValueError): self.report()

    def test_missing(self):
        self.mutate(lambda r:r.pop())
        with self.assertRaises(ValueError): self.report()

    def test_wrong_commit(self):
        (self.file.parent/"commit.txt").write_text("d"*40)
        with self.assertRaises(ValueError): self.report()

    def test_changed_terrain(self):
        self.mutate(lambda r:r[0].update(terrain_sha256="f"*64))
        with self.assertRaises(ValueError): self.report()

    def test_wrong_outcome(self):
        self.mutate(lambda r:r[0].update(initiative_outcome="starter"))
        with self.assertRaises(ValueError): self.report()

    def test_excess_orders(self):
        self.mutate(lambda r:r[0]["opening_trace"][0].update(orders=4))
        with self.assertRaises(ValueError): self.report()

    def test_wrong_weather(self):
        self.mutate(lambda r:r[0].update(weather="snow"))
        with self.assertRaises(ValueError): self.report()

    def test_fog_strata(self):
        report = self.report()
        rows = [r for r in report["by_fog"] if r["cap"] == "4" and r["size"] == "all"]
        self.assertEqual(len(rows),2)
        self.assertTrue(all(r["games"] == 24 and r["wins"]["starter"] == 24 for r in rows))

    def test_censored(self):
        self.mutate(lambda r:r[0].update(winner=-1,outcome="censored",initiative_outcome="censored",stop="phase_cap"))
        report = self.report()
        row = next(r for r in report["cells"] if r["cap"] == "3" and r["size"] == "all")
        self.assertEqual(row["wins"],dict(starter=0,responder=47,censored=1))
        self.assertEqual(row["starter_share_decided"],0)


if __name__ == "__main__":
    unittest.main()
