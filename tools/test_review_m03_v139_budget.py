import copy
import unittest
from review_m03_v139_budget import ART,ART_IDENTITIES,COLOR_COUNTS,native_budget

class V139Budget(unittest.TestCase):
    def setUp(self):
        self.a=dict(revision="1.38",source_sha256={ART:ART_IDENTITIES[0]},
                    budgets={"13":{"allocated_triangles":6496}},
                    unique_resources=166,instances=3960,
                    silhouettes={k:{"bounds":[1,2,3,4],"foreground":1000}
                                 for k in COLOR_COUNTS})
        self.a["silhouettes"]["sunk.png"]=None
        self.b=copy.deepcopy(self.a)
        self.b.update(revision="1.39",source_sha256={ART:ART_IDENTITIES[1]})
        for k,d in COLOR_COUNTS.items():
            self.b["silhouettes"][k]["foreground"]+=d
        self.w=dict(revision="1.38",states=list(range(135)),
                    unique_resources=166,instances=3960)
        self.z={**self.w,"revision":"1.39"}

    def audit(self):
        return native_budget(self.a,self.b,self.w,self.z)

    def test_exact_budget_only(self):
        self.assertFalse(self.audit()["physical_silhouette_certified"])

    def test_reject_unrelated_art(self):
        self.b["source_sha256"][ART]="a"*64
        with self.assertRaisesRegex(ValueError,"art identity"):
            self.audit()

    def test_reject_resource_change(self):
        self.b["unique_resources"]+=1
        with self.assertRaisesRegex(ValueError,"cache changed"):
            self.audit()

    def test_reject_extra_triangle(self):
        self.b["budgets"]["13"]["allocated_triangles"]+=1
        with self.assertRaisesRegex(ValueError,"triangle budget"):
            self.audit()

    def test_reject_bounds_change(self):
        self.b["silhouettes"]["view_0.png"]["bounds"][0]+=1
        with self.assertRaisesRegex(ValueError,"bounds changed"):
            self.audit()

    def test_reject_unexpected_color_delta(self):
        self.b["silhouettes"]["view_0.png"]["foreground"]+=1
        with self.assertRaisesRegex(ValueError,"color-derived silhouette"):
            self.audit()

    def test_reject_workload_change(self):
        self.z["states"]=list(range(134))+[999]
        with self.assertRaisesRegex(ValueError,"workload changed"):
            self.audit()

if __name__=="__main__":
    unittest.main()
