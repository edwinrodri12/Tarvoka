import unittest
from review_m03_glazing_batch_archive import audit_receipt,FRAMES,KEYS

def fixture():
    return {"revision":"1.39","models":36,"lod8":8,"lod6":28,"glazing_source_meshes":180,
            "glazing_batches":36,"mesh_instances_removed":144,"batch_us_including_inventory_checks":10,
            "candidate_pass":True,"control_stable":True,"exact_raster_parity":True,"draw_calls_reduced_all_cases":True,
            "frames":dict.fromkeys(FRAMES,"a"*64),
            "cases":[dict(angle=a,phase=p,before_draw_calls=1000,repeat_draw_calls=1000,batched_draw_calls=856,
                          repeat_exact=True,batched_exact=True) for a,p in sorted(KEYS)]}

class ReceiptContract(unittest.TestCase):
    def test_exact(self):
        self.assertEqual(len(audit_receipt(fixture())),6)
    def reject(self,change,reason):
        r=fixture()
        change(r)
        with self.assertRaisesRegex(ValueError,reason):
            audit_receipt(r)
    def test_fake_model_count(self):
        self.reject(lambda r:r.update(models=36.0),"fleet identity")
    def test_not_approved(self):
        self.reject(lambda r:r.update(candidate_pass=False),"not approved")
    def test_no_reduction(self):
        self.reject(lambda r:r["cases"][0].update(batched_draw_calls=1000),"draw-call contract")
    def test_unstable_repeat(self):
        self.reject(lambda r:r["cases"][0].update(repeat_draw_calls=1001),"draw-call contract")
    def test_duplicate(self):
        self.reject(lambda r:r["cases"].append(r["cases"][0]),"duplicate")
    def test_missing(self):
        self.reject(lambda r:r["cases"].pop(),"incomplete")
    def test_boolean_phase(self):
        self.reject(lambda r:r["cases"][0].update(phase=False),"invalid case")
    def test_raster_mismatch(self):
        self.reject(lambda r:r["cases"][0].update(batched_exact=False),"raster mismatch")
    def test_missing_frame(self):
        self.reject(lambda r:r["frames"].pop(next(iter(FRAMES))),"frame manifest")
    def test_invalid_timing(self):
        self.reject(lambda r:r.update(batch_us_including_inventory_checks=True),"timing")

if __name__=="__main__":
    unittest.main()
