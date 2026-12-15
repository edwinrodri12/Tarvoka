import copy
import json
from pathlib import Path
import tempfile
import unittest
import zipfile

import assess_modern_tempo as m
from test_run_initiative_experiments import fixture


def cohort(c):
    rows = []
    for a in m.ARMS:
        for r in fixture("modern",c,a):
            r.update(source=m.SOURCE,reply_orders=3)
            # Current native opening is deliberately skewed in the fixture.
            if a == "modern_external_6" and r["map"] in (0,2):
                r.update(winner=1-r["first"],outcome="second_win")
            rows.append(r)
    return rows


def archive(path, rows, mismatch=False):
    with zipfile.ZipFile(path,"w") as z:
        for a in m.ARMS:
            for s in m.lab.scenarios("modern","fixed"):
                g = [r for r in rows if r["candidate"] == a and m.lab.key(r)[0] == s]
                stem = f"modern/fixed/{a}/{s}"
                z.writestr(stem+".log","\n".join(["BALANCE_GAME "+json.dumps(r) for r in g]+[m.lab.RECEIPT]))
                stored = copy.deepcopy(g)
                if mismatch and a == "baseline" and s == 0:
                    stored[0]["decision_p95_us"] += 1
                z.writestr(stem+".jsonl","\n".join(json.dumps(r) for r in stored))


class TempoSelection(unittest.TestCase):
    def test_full_matrix_and_predeclared_checks(self):
        result = m.assess(cohort("fixed")+cohort("calibration"))
        self.assertTrue(result["complete"])
        self.assertEqual(result["rows"],320)
        self.assertEqual(result["shortlist"],["modern_external_6"])
        self.assertEqual(result["native_external_three"],{"games":32,"final_hash_matches":32})

    def test_fixed_only_never_selects(self):
        rows = cohort("fixed")
        result = m.assess(rows,True)
        self.assertEqual(result["checks"],{})
        self.assertEqual(result["shortlist"],[])
        with self.assertRaises(ValueError): m.assess(rows)

    def test_invalid_source_duplicate_and_holdout(self):
        rows = cohort("fixed")+cohort("calibration")
        bad = copy.deepcopy(rows)
        bad[0]["source"] = "e"*40
        with self.assertRaises(ValueError): m.assess(bad)
        with self.assertRaises(ValueError): m.assess(rows[1:]+[rows[1]])
        with self.assertRaises(ValueError): m.assess(cohort("fixed")+cohort("holdout"))

    def test_fixed_side_false_parity_rejected(self):
        rows = cohort("fixed")+cohort("calibration")
        for r in rows:
            if r["candidate"] == "modern_external_6":
                r.update(winner=0,outcome="first_win" if r["first"]==0 else "second_win")
        result = m.assess(rows)
        self.assertFalse(result["checks"]["modern_external_6"]["no_more_fixed_side"])
        self.assertEqual(result["shortlist"],[])

    def test_receipts_and_jsonl_must_agree(self):
        rows = cohort("fixed")
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)/"fixture.zip"
            archive(path,rows)
            self.assertEqual(len(m.read_zip(path,"fixed")),160)
            archive(path,rows,True)
            with self.assertRaises(ValueError): m.read_zip(path,"fixed")

    def test_unresolved_not_drawn(self):
        rows = cohort("fixed")
        for r in rows:
            if r["candidate"] == "modern_external_6" and r["map"] == 0:
                r.update(winner=-1,outcome="censored",stop="phase_cap")
        result = m.assess(rows,True)
        self.assertEqual(result["profiles"]["modern_external_6"]["overall"]["censored"],4)


if __name__ == "__main__":
    unittest.main()
