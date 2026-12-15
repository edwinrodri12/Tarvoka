import copy
import json
from pathlib import Path
import tempfile
import unittest
import zipfile

import verify_initiative_artifacts as m
from test_run_initiative_experiments import fixture


def write_archive(path, mode, cohort, arms, damage=None):
    rows = []
    for arm in arms:
        rows += fixture(mode,cohort,arm)
    for r in rows:
        r["source"] = m.SOURCE
    report = m.lab.summarize(rows)
    with zipfile.ZipFile(path,"w") as z:
        for a in arms:
            for s in m.lab.scenarios(mode,cohort):
                stem = f"{mode}/{cohort}/{a}/{s}"
                g = [r for r in rows if r["candidate"]==a and m.lab.key(r)[0]==s]
                log = "\n".join(["BALANCE_GAME "+json.dumps(r) for r in g]+[m.lab.RECEIPT])
                stored = copy.deepcopy(g)
                if a==arms[0] and s==m.lab.scenarios(mode,cohort)[0]:
                    if damage=="log": log += "\nSCRIPT ERROR: injected"
                    if damage=="rows": stored[0]["decision_p95_us"] += 1
                z.writestr(stem+".log",log)
                z.writestr(stem+".jsonl","\n".join(json.dumps(r) for r in stored))
        if damage=="summary": report["groups"][0]["first"] += 1
        z.writestr("summary.json",json.dumps(report))
        if damage=="extra": z.writestr("unplanned.log","extra")
    return rows


class ArtifactTests(unittest.TestCase):
    def test_training_and_frozen_plan(self):
        with tempfile.TemporaryDirectory() as d:
            paths = []
            rows = []
            for mode in m.lab.RULESETS:
                for c in m.selector.TRAINING:
                    p = Path(d)/(mode+c+".zip")
                    rows += write_archive(p,mode,c,m.lab.CANDIDATES)
                    paths.append(p)
            plan = m.selector.select(rows)
            report = m.audit(paths,plan,"training")
            self.assertEqual((report["rows"],report["shards"]),(900,225))
            with self.assertRaises(ValueError): m.audit(paths[:-1],plan,"training")
            with self.assertRaises(ValueError): m.audit(paths+[paths[0]],plan,"training")
            wrong = copy.deepcopy(plan)
            wrong["training_sha256"] = "e"*64
            with self.assertRaises(ValueError): m.audit(paths,wrong,"training")

    def test_every_artifact_layer_checked(self):
        allowed = {("classic","fixed"):("baseline","opening_3")}
        with tempfile.TemporaryDirectory() as d:
            p = Path(d)/"fixture.zip"
            for kind in ("log","rows","summary","extra"):
                write_archive(p,"classic","fixed",allowed[("classic","fixed")],kind)
                with self.subTest(kind=kind), self.assertRaises(ValueError): m.verify_zip(p,allowed)

    def test_holdout_controls_only(self):
        plan = dict(schema=1,source=m.SOURCE,training_sha256="a"*64,modes={
            mode:dict(shortlist=[],holdout_candidates=["baseline","opening_3"]) for mode in m.lab.RULESETS})
        with tempfile.TemporaryDirectory() as d:
            paths = []
            for mode in m.lab.RULESETS:
                p = Path(d)/(mode+".zip")
                write_archive(p,mode,"holdout",("baseline","opening_3"))
                paths.append(p)
            result = m.audit(paths,plan,"holdout")
            self.assertEqual((result["rows"],result["shards"]),(64,16))
            write_archive(paths[0],"classic","holdout",("baseline","opening_3","opening_1"))
            with self.assertRaises(ValueError): m.audit(paths,plan,"holdout")


if __name__ == "__main__":
    unittest.main()
