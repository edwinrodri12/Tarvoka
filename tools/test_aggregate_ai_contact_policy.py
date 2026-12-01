"""Synthetic contract tests, not game results."""
import copy
import json
from pathlib import Path
import tempfile
import unittest
from aggregate_ai_contact_policy import FIXTURES, POLICIES, VECTORS, read_mode, summarize


class Contract(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.commit = "a"*40
        for mode, prefix in (("relay","contact-policy-"),("no_relay","contact-no-relay-")):
            root = self.root/mode
            root.mkdir()
            for policy in POLICIES:
                for fixture,(seed,dims,weather) in FIXTURES.items():
                    folder = root/(prefix+policy+"-"+fixture)
                    folder.mkdir()
                    (folder/"commit.txt").write_text(self.commit)
                    rows = []
                    for fog in (False,True):
                        for first in (0,1):
                            for adapted in (0,1):
                                row = dict(policy=policy,fixture=fixture,seed=seed,dims=dims,weather=weather,
                                    map=0,fog=fog,first=first,adapted_side=adapted,
                                    initial_sha256="b"*64,final_sha256="c"*64,winner=first,
                                    outcome="adapted_win" if first==adapted else "baseline_win",
                                    stop="victory",phases=8,actions=12,opening_trace=[dict(phase=1,side=first,orders=3)])
                                row.update({k:[0,0] for k in VECTORS})
                                if mode=="relay":
                                    row["opening_trace"][0]["scores"]=[0,0]
                                else:
                                    row.update(capture_redirects=[0,0],urban_orders=[0,0])
                                rows.append(row)
                    (folder/"games.jsonl").write_text("\n".join(map(json.dumps,rows)))
        self.path=self.root/"relay"/"contact-policy-focus-compact_new"/"games.jsonl"
        self.no_path=self.root/"no_relay"/"contact-no-relay-capture-compact_new"/"games.jsonl"

    def load(self,mode="relay"):
        return read_mode(self.root/mode,self.commit,mode)

    def mutate(self,fn,path=None):
        path=path or self.path
        rows=[json.loads(s) for s in path.read_text().splitlines()]
        fn(rows)
        path.write_text("\n".join(map(json.dumps,rows)))

    def test_modes(self):
        for mode in ("relay","no_relay"):
            report=summarize(self.load(mode),mode)
            self.assertEqual(report["records"],48)
            self.assertEqual(report["cross_policy_equal_final"],24)
            self.assertEqual(len(report["summary"]),24)

    def test_duplicate(self):
        self.mutate(lambda r:r.__setitem__(1,r[0]))
        with self.assertRaises(ValueError): self.load()

    def test_missing(self):
        self.mutate(lambda r:r.pop())
        with self.assertRaises(ValueError): self.load()

    def test_bad_commit(self):
        (self.path.parent/"commit.txt").write_text("f"*40)
        with self.assertRaises(ValueError): self.load()

    def test_policy_swap(self):
        self.mutate(lambda r:r[0].update(initial_sha256="e"*64))
        with self.assertRaises(ValueError): self.load()

    def test_outcome(self):
        self.mutate(lambda r:r[0].update(outcome="censored"))
        with self.assertRaises(ValueError): self.load()

    def test_budget(self):
        self.mutate(lambda r:r[0]["opening_trace"][0].update(orders=4))
        with self.assertRaises(ValueError): self.load()

    def test_focus_leakage(self):
        self.mutate(lambda r:r[0].update(focus_orders=[0,1],attacks=[0,1]))
        with self.assertRaises(ValueError): self.load()

    def test_redirect_leakage(self):
        self.mutate(lambda r:r[0].update(capture_redirects=[0,1],urban_orders=[0,1]),self.no_path)
        with self.assertRaises(ValueError): self.load("no_relay")

    def test_wrong_mode(self):
        self.mutate(lambda r:r[0]["opening_trace"][0].update(scores=[0,0]),self.no_path)
        with self.assertRaises(ValueError): self.load("no_relay")

    def test_censor_is_not_win(self):
        self.mutate(lambda r:r[0].update(winner=-1,outcome="censored",stop="phase_cap",phases=24))
        report=summarize(self.load(),"relay")
        row=next(r for r in report["summary"] if r["policy"]=="focus" and r["fixture"]=="all" and r["fog"] is None)
        self.assertEqual(row["outcomes"],{"adapted_win":11,"baseline_win":12,"censored":1})


if __name__=="__main__":
    unittest.main()
