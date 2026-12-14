import copy
import unittest
from audit_release_android_imports import compare, NAMES

def fixture():
    row={"symbol":"f@LIBC","binding":"GLOBAL","type":"FUNC","declared_provider":"libc.so","available_providers":["libc.so"]}
    weak={"symbol":"w","binding":"WEAK","type":"FUNC","declared_provider":None,"available_providers":[]}
    a={"strong_count":1,"weak_count":1,"missing_strong":[],"stub_sha256":{"libc.so":"fixture"},"rows":[row,weak]}
    return {n:{"needed":["libc.so"],"levels":{str(l):copy.deepcopy(a) for l in (21,23)}} for n in NAMES}

class ReplayTests(unittest.TestCase):
    def test_equal(self):
        a=fixture()
        d,s=compare(a,copy.deepcopy(a))
        self.assertEqual(d,[])
        self.assertEqual(s[NAMES[0]]["21"]["unresolved_weak"],["w"])
    def test_changed_weak_availability(self):
        a=fixture(); b=copy.deepcopy(a)
        b[NAMES[0]]["levels"]["23"]["rows"][1]["available_providers"]=["libc.so"]
        self.assertEqual(compare(a,b)[0][0]["kind"],"availability_changed")
    def test_new_import_even_if_available(self):
        a=fixture(); b=copy.deepcopy(a)
        x=b[NAMES[0]]["levels"]["21"]
        r=copy.deepcopy(x["rows"][0]); r["symbol"]="new";x["rows"].append(r);x["strong_count"]+=1
        self.assertEqual(compare(a,b)[0][0]["kind"],"added")
    def test_missing_strong(self):
        a=fixture(); b=copy.deepcopy(a)
        x=b[NAMES[1]]["levels"]["23"];x["rows"][0]["available_providers"]=[];x["missing_strong"]=["f@LIBC"]
        self.assertIn("missing_strong",[r["kind"] for r in compare(a,b)[0]])
    def test_stub_and_needed_drift(self):
        a=fixture(); b=copy.deepcopy(a)
        b[NAMES[0]]["needed"].append("libm.so")
        b[NAMES[0]]["levels"]["21"]["stub_sha256"]["libc.so"]="different"
        self.assertEqual([r["kind"] for r in compare(a,b)[0]],["needed_order_or_inventory","stub_identity_changed"])
    def test_duplicate_and_counts(self):
        a=fixture();b=copy.deepcopy(a); x=b[NAMES[0]]["levels"]["21"];x["rows"].append(copy.deepcopy(x["rows"][0]))
        with self.assertRaises(ValueError):compare(a,b)
        b=copy.deepcopy(a);b[NAMES[0]]["levels"]["21"]["strong_count"]=9
        with self.assertRaises(ValueError):compare(a,b)
if __name__=="__main__":unittest.main(verbosity=2)
