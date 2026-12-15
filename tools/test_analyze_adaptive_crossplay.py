import copy
import json
import unittest
import analyze_adaptive_crossplay as m

SOURCE="a"*40

def fixture(size="compact",t=0):
    rows=[]
    for fog in (False,True):
        for first in (0,1):
            for arm in m.ARMS:
                sides={"baseline":[],"starter":[first],"responder":[1-first],"both":[0,1]}[arm]
                r=dict(source=SOURCE,fixture=size,template=t,fog=fog,first=first,arm=arm,
                       dims=m.SIZES[size],seed=28120+t,weather=m.WEATHER[t],policy="adaptive_production",
                       urgent_relays=[0,0],policy_sides=sides,terrain_sha256="b"*64,initial_sha256="c"*64,
                       final_sha256="d"*64,winner=first,initiative_outcome="first",stop="victory",
                       changed_from_baseline=False,counter_purchases=[0,0],purchases=[1,1],spend=[150,150],
                       services=[0,0],cpu_us=[100,100],max_step_us=[50,50],decision_counts=[3,3],
                       reason_counts=[{"produce":1},{"produce":1}],purchased_roles=[{"scout":1},{"scout":1}],
                       actions=2,opening_trace=[{"side":first,"orders":1}])
                rows.append(r)
    return rows

def log(rows):
    t=rows[0]["template"]
    totals={}
    for arm in m.ARMS:
        g=[r for r in rows if r["arm"]==arm]
        totals[arm]={k:sum(r["initiative_outcome"]==k for r in g) for k in ("first","second","censored")}
        totals[arm]["counter_orders"]=sum(sum(r["counter_purchases"]) for r in g)
        totals[arm]["changed_games"]=sum(r["changed_from_baseline"] for r in g)
    return "\n".join(["AI_ADAPTIVE_GAME "+json.dumps(r) for r in rows]+["AI_ADAPTIVE_TOTAL "+json.dumps(dict(source=SOURCE,fixture=rows[0]["fixture"],templates=[t],games=len(rows),arms=totals)),m.RECEIPT])

class CrossplayTests(unittest.TestCase):
    def test_complete(self):
        r=m.consolidate((log(fixture(s,t)) for s in m.SIZES for t in range(4)),SOURCE)
        self.assertTrue(r["complete"])
        self.assertEqual(r["games"],192)
        self.assertEqual(r["overall"]["crossplay_pairs"],{"split":48})

    def test_incomplete_duplicate_and_dirty(self):
        l=log(fixture())
        with self.assertRaises(ValueError): m.consolidate([l],SOURCE)
        self.assertEqual(m.consolidate([l],SOURCE,True)["games"],16)
        with self.assertRaises(ValueError): m.consolidate([l,l],SOURCE,True)
        with self.assertRaises(ValueError): m.parse_log(l+"\nSCRIPT ERROR: injected",SOURCE)
        with self.assertRaises(ValueError): m.parse_log(l,"e"*40)

    def test_no_activation_cannot_change_state(self):
        r=fixture()
        r[1].update(final_sha256="e"*64,changed_from_baseline=True)
        with self.assertRaises(ValueError): m.consolidate([log(r)],SOURCE,True)

    def test_valid_activation_and_disabled_side(self):
        r=fixture()
        row=r[1]
        side=row["first"]
        row["counter_purchases"][side]=1
        row["reason_counts"][side]={"domain_counter":1}
        row.update(final_sha256="e"*64,changed_from_baseline=True)
        result=m.consolidate([log(r)],SOURCE,True)
        self.assertEqual(result["overall"]["arms"]["starter"]["activated_games"],1)
        row["counter_purchases"][1-side]=1
        with self.assertRaises(ValueError): m.parse_log(log(r),SOURCE)

    def test_different_start(self):
        r=fixture()
        r[2]["initial_sha256"]="f"*64
        with self.assertRaises(ValueError): m.consolidate([log(r)],SOURCE,True)

if __name__=="__main__":
    unittest.main()
