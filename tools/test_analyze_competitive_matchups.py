import json
import unittest
import analyze_competitive_matchups as m

def fixture(shard):
    rows=[]
    for a in m.ROLES[4*shard:4*shard+4]:
        for d in m.ROLES:
            rows.append(dict(attacker=a,defender=d,attacker_domain=m.DOMAINS[a],defender_domain=m.DOMAINS[d],
                             distance=1,attacker_cost=200,defender_cost=200,
                             hp_weighted_value_dealt=40,hp_weighted_value_lost=20,
                             exchange=dict(legal=True,visible=True,consumed=False,damage=2,counter_damage=1,loss_hp=1,winner=-1)))
    return "\n".join(["MATCHUP_ROW "+json.dumps(r) for r in rows]+
                      ["MATCHUP_TOTAL "+json.dumps(dict(shard=shard,rows=128,exchanges=1000,legal=500)),m.RECEIPT])

class MatrixReportTests(unittest.TestCase):
    def test_complete(self):
        result=m.consolidate(fixture(s) for s in range(8))
        self.assertTrue(result["complete"])
        self.assertEqual(result["rows"],1024)
        self.assertEqual(result["exchanges"],8000)
        self.assertEqual(result["by_role"]["line"]["all"]["positive_trade"],32)

    def test_partial_and_duplicate(self):
        with self.assertRaises(ValueError):
            m.consolidate([fixture(1)])
        self.assertFalse(m.consolidate([fixture(1)],True)["complete"])
        with self.assertRaises(ValueError):
            m.consolidate([fixture(1),fixture(1)],True)

    def test_missing_receipt_and_rows(self):
        log=fixture(0)
        for broken in (log.replace(m.RECEIPT,""),log+"\nSCRIPT ERROR: injected","\n".join(log.splitlines()[1:])):
            with self.assertRaises(ValueError):
                m.parse_shard(broken)

    def test_mixed_price(self):
        with self.assertRaises(ValueError):
            m.consolidate([fixture(0),fixture(1).replace('"attacker_cost": 200','"attacker_cost": 201')],True)

    def test_equivalent_armed_signatures(self):
        _,rows=m.parse_shard(fixture(0))
        for r in rows:
            if r["attacker"]=="scout":
                r["attacker_cost"]=250
        result=m.equivalent_attack_signatures(rows)
        self.assertIn(dict(cheaper="line",more_expensive="scout",cheaper_cost=200,
                           more_expensive_cost=250,matched_targets=32,legal_targets=32,minimum_range=1),result)
        # One real difference invalidates the equivalence.
        rows[32]["exchange"]["damage"]=3
        self.assertEqual(m.equivalent_attack_signatures(rows),[])
        self.assertEqual(m.equivalent_attack_signatures(rows[:31]),[])

    def test_illegal_damage(self):
        with self.assertRaises(ValueError):
            m.parse_shard(fixture(0).replace('"legal": true','"legal": false',1))

if __name__=="__main__":
    unittest.main()
