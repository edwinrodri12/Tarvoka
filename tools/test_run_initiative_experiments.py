import copy
import json
import unittest

import run_initiative_experiments as lab

SOURCE = "a"*40

def fixture(ruleset="classic", cohort="fixed", candidate="baseline", outcome="first_win"):
    rows = []
    for scenario, fog, first in sorted(lab.expected(ruleset, cohort)):
        winner = first if outcome == "first_win" else (1-first if outcome == "second_win" else -1)
        rows.append(dict(ruleset=ruleset, cohort=cohort, candidate=candidate,
                         source=SOURCE, map=scenario if cohort=="fixed" else scenario%4,
                         seed=0 if cohort=="fixed" else scenario, fog=fog, first=first, winner=winner,
                         outcome=outcome, stop="phase_cap" if winner==-1 else "relay",
                         initial_sha256="b"*64, final_sha256="c"*64,
                         turns=5, purchases=1, captured=2, spent=150, replayed=3,
                         restored=1, decision_count=5, decision_p95_us=12, first_orders=2,
                         action_counts={"move":1,"attack":1,"produce":1},
                         first_round={"hp":[10,12],"credits":[100,200]}))
    return rows

class TestInitiativeReports(unittest.TestCase):
    def setUp(self):
        self.rows = fixture()+fixture(candidate="opening_3", outcome="second_win")

    def test_counts_and_live_reference(self):
        report = lab.summarize(self.rows+fixture(candidate="combined", outcome="censored"))
        group = next(x for x in report["groups"] if x["candidate"]=="combined")
        self.assertEqual(group["first_win_bounds"], [0,1])
        self.assertEqual(group["censored"], 12)
        self.assertEqual(group["paired_transitions"], {"first_win->censored":12})
        self.assertEqual(group["live_opening_transitions"], {"second_win->censored":12})
        self.assertEqual(group["first_round"]["hp"]["mean_responder_minus_starter"],0)

    def test_missing_live_control(self):
        with self.assertRaises(ValueError):
            lab.summarize(fixture())

    def test_duplicate_and_missing(self):
        for rows in (self.rows+[self.rows[0]],self.rows[1:]):
            with self.assertRaises(ValueError):
                lab.summarize(rows)

    def test_bad_outcome_and_sha(self):
        for field, value in (("outcome","second_win"),("initial_sha256","bad"),("decision_count",0)):
            row=copy.deepcopy(self.rows[0])
            row[field]=value
            with self.assertRaises(ValueError):
                lab.validate(row)

    def test_mixed_commit(self):
        rows=copy.deepcopy(self.rows)
        rows[0]["source"]="d"*40
        with self.assertRaises(ValueError):
            lab.summarize(rows)

    def test_policy_must_preserve_initial_state(self):
        policy=fixture(candidate="urgency_first")
        policy[0]["initial_sha256"]="e"*64
        with self.assertRaises(ValueError):
            lab.summarize(self.rows+policy)

    def test_modern_noop_must_preserve_final_state(self):
        rows=fixture("modern")+fixture("modern",candidate="opening_3")+fixture("modern",candidate="round_scoring")
        rows[-1]["final_sha256"]="e"*64
        with self.assertRaises(ValueError):
            lab.summarize(rows)

    def test_modern_tempo_cap_and_initial_state(self):
        rows=fixture("modern")+fixture("modern",candidate="opening_3")
        external=fixture("modern",candidate="modern_external_4")
        for row in external:
            row["reply_orders"]=6
            row["first_orders"]=4
        summary=lab.summarize(rows+external)
        group=next(g for g in summary["groups"] if g["candidate"]=="modern_external_4")
        self.assertEqual(group["opening_orders"],{"first_mean":4,"reply_mean":6})
        bad=copy.deepcopy(external[0])
        bad["first_orders"]=5
        with self.assertRaises(ValueError):
            lab.validate(bad)
        bad=copy.deepcopy(external)
        bad[0]["initial_sha256"]="e"*64
        with self.assertRaises(ValueError):
            lab.summarize(rows+bad)
        reply=fixture("modern",candidate="modern_reply_4")
        for row in reply:
            row["reply_orders"]=5
        with self.assertRaises(ValueError):
            lab.summarize(rows+reply)
        wrong=fixture("classic",candidate="modern_external_4")[0]
        wrong["reply_orders"]=3
        with self.assertRaises(ValueError):
            lab.validate(wrong)

    def test_shard_receipt_and_identity(self):
        shard=[r for r in self.rows if r["candidate"]=="baseline" and r["map"]==0]
        log="\n".join(["BALANCE_GAME "+json.dumps(r) for r in shard]+[lab.RECEIPT])
        task=("classic","fixed","baseline",0)
        self.assertEqual(len(lab.parse_log(log,task,SOURCE)),4)
        for bad in (log.replace(lab.RECEIPT,""),log+"\nSCRIPT ERROR: injected",log+"\nBALANCE_GAME "+json.dumps(shard[0])):
            with self.assertRaises(ValueError):
                lab.parse_log(bad,task,SOURCE)
        with self.assertRaises(ValueError):
            lab.parse_log(log,("classic","fixed","opening_3",0),SOURCE)

if __name__ == "__main__":
    unittest.main()
