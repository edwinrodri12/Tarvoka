import copy
import unittest
import select_initiative_candidates as selector
from test_run_initiative_experiments import fixture

def full_training():
    rows=[]
    for mode in selector.lab.RULESETS:
        for cohort in selector.TRAINING:
            for c in selector.lab.CANDIDATES:
                data=fixture(mode,cohort,candidate=c)
                # Combined balances all strata: change outcomes by fixed
                # scenario/fog, not by faction, to avoid fixed-side bias.
                if c=="combined":
                    for row in data:
                        if row["fog"]:
                            row.update(winner=1-row["first"],outcome="second_win")
                rows.extend(data)
    return rows

class SelectionTests(unittest.TestCase):
    def test_shortlist_and_timing_independence(self):
        rows=full_training()
        plan=selector.select(rows)
        for mode in selector.lab.RULESETS:
            self.assertEqual(plan["modes"][mode]["shortlist"],["combined"])
        changed=copy.deepcopy(rows)
        changed[0]["decision_p95_us"]+=10
        self.assertEqual(selector.fingerprint(rows),selector.fingerprint(changed))

    def test_reject_incomplete_and_leaked_holdout(self):
        rows=full_training()
        with self.assertRaises(ValueError):
            selector.select(rows[1:])
        with self.assertRaises(ValueError):
            selector.select(rows+fixture("classic","holdout"))

    def test_missing_diagnostic_arm_rejected(self):
        rows=full_training()
        omitted=[r for r in rows if r["candidate"]!="elimination"]
        with self.assertRaises(ValueError):
            selector.select(omitted)

    def test_fixed_side_is_not_initiative_balance(self):
        rows=full_training()
        for r in rows:
            if r["candidate"]=="combined":
                r.update(winner=0,outcome="first_win" if r["first"]==0 else "second_win")
        plan=selector.select(rows)
        for mode in selector.lab.RULESETS:
            self.assertEqual(plan["modes"][mode]["shortlist"],[])
            self.assertGreater(plan["modes"][mode]["profiles"]["combined"]["pair_patterns"]["fixed_side"],0)

    def test_censor_penalty(self):
        rows=fixture()
        rows[0].update(winner=-1,outcome="censored",stop="phase_cap")
        self.assertEqual(selector.counts(rows)["risk"],0.5)

    def test_holdout_source_and_scope(self):
        plan=selector.select(full_training())
        holdout=[]
        for mode in selector.lab.RULESETS:
            for c in plan["modes"][mode]["holdout_candidates"]:
                holdout+=fixture(mode,"holdout",c)
        self.assertFalse(selector.assess_holdout(holdout,plan)["modes"]["classic"]["candidate_checks"]["combined"]["improves_parity"])
        with self.assertRaises(ValueError):
            selector.assess_holdout(holdout+fixture("classic","holdout","opening_1"),plan)
        tampered=copy.deepcopy(plan)
        tampered["modes"]["classic"]["shortlist"]=["urgency_first"]
        with self.assertRaises(ValueError):
            selector.assess_holdout(holdout,tampered)
        wrong=copy.deepcopy(holdout)
        for row in wrong:
            row["source"]="d"*40
        with self.assertRaises(ValueError):
            selector.assess_holdout(wrong,plan)

if __name__=="__main__":
    unittest.main()
