"""Negative controls for physical sinking masks and restored material passes."""
import copy
import unittest
from review_m03_v139_sink_mask import MODES,EXACT,verify_case

class SinkMaskContract(unittest.TestCase):
    def setUp(self):
        bg=bytes((38,58,72))
        self.mask=bg+bytes((255,255,255))+bg*2
        self.frames={m:self.mask if m.startswith("shape") else bytes((80,90,100))*4
                     for m in MODES}
        self.row=dict(phase=0.5,prefix="1_",physical=copy.deepcopy(EXACT),
                      baseline_restore=copy.deepcopy(EXACT),candidate_restore=copy.deepcopy(EXACT))
    def run_case(self):
        return verify_case(self.row,self.frames,1,2,2)
    def test_valid(self):
        self.assertEqual(self.run_case()["foreground"],1)
    def test_reject_wrong_phase(self):
        self.row["phase"]=0.25
        with self.assertRaisesRegex(ValueError,"phase identity"):
            self.run_case()
    def test_reject_missing_frame(self):
        del self.frames["baseline"]
        with self.assertRaisesRegex(ValueError,"RGB inventory"):
            self.run_case()
    def test_reject_mask_change(self):
        self.frames["shape_candidate"]=self.mask[:3]+self.mask[6:]+self.mask[3:6]
        with self.assertRaisesRegex(ValueError,"nonexact raster physical"):
            self.run_case()
    def test_reject_single_level_restore(self):
        self.frames["candidate_restored"]=bytes((81,90,100))+self.frames["candidate"][3:]
        with self.assertRaisesRegex(ValueError,"nonexact raster candidate_restore"):
            self.run_case()
    def test_reject_forged_exact_receipt(self):
        self.row["physical"]["exact"]=False
        with self.assertRaisesRegex(ValueError,"nonexact receipt"):
            self.run_case()
    def test_reject_two_identically_empty_masks(self):
        self.frames["shape_baseline"]=self.frames["shape_candidate"]=bytes((38,58,72))*4
        with self.assertRaisesRegex(ValueError,"empty or full"):
            self.run_case()

if __name__=="__main__":
    unittest.main()
