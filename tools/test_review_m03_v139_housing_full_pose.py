"""Negative controls for disjoint projected housing regions."""
import unittest
from review_m03_v139_housing_full_pose import external_residual,contrast,physical_mask_inventory

class FullPoseContract(unittest.TestCase):
    def setUp(self):
        self.w,self.h=8,2
        self.base=bytes([80,80,80])*16
        self.regions=[[0,0,1,1],[7,0,1,1],[1,0,1,1],[6,0,1,1]]

    def put(self,raw,x,value):
        b=bytearray(raw)
        b[3*x]=value
        return bytes(b)

    def delta(self,a,b):
        return external_residual(a,b,self.regions,self.w,self.h)

    def support(self,a,b,c,d):
        return contrast(a,b,c,d,self.regions,self.w,self.h)

    def test_disjoint_regions(self):
        f=self.base
        for x in (0,1,6,7):
            f=self.put(f,x,100)
        self.assertEqual(self.delta(self.base,f),{})
        f=self.put(f,3,100)
        self.assertEqual(self.delta(self.base,f),{(3,0):(20,0,0)})

    def test_signed_and_threshold(self):
        a=self.put(self.base,3,76)
        b=self.put(self.base,3,83)
        self.assertEqual(self.delta(self.base,a),{(3,0):(-4,0,0)})
        self.assertEqual(self.delta(self.base,b),{})

    def test_strict_external_support(self):
        b=self.put(self.base,3,110)
        d=self.put(b,0,100)
        self.assertEqual(self.support(self.base,b,self.base,d)["inside_xor"],1)

    def test_reject_gap_support(self):
        b=self.put(self.base,3,110)
        d=self.put(b,4,110)
        with self.assertRaisesRegex(ValueError,"external contrast changed"):
            self.support(self.base,b,self.base,d)

    def test_reject_changed_sign(self):
        b=self.put(self.base,3,110)
        d=self.put(self.base,3,50)
        with self.assertRaisesRegex(ValueError,"external contrast changed"):
            self.support(self.base,b,self.base,d)

    def test_reject_missing_external_action(self):
        b=self.put(self.base,0,110)
        with self.assertRaisesRegex(ValueError,"missing external contrast"):
            self.support(self.base,b,self.base,b)

    def test_reject_bad_rectangle(self):
        self.regions[0]=[8,0,1,1]
        with self.assertRaises(ValueError):
            self.delta(self.base,self.base)

    def test_physical_binary_mask(self):
        bg=bytes((38,58,72))
        fg=bytes((255,255,255))
        self.assertEqual(physical_mask_inventory(bg+fg+bg+fg,2,2),2)

    def test_reject_empty_physical_mask(self):
        with self.assertRaisesRegex(ValueError,"empty or full"):
            physical_mask_inventory(bytes((38,58,72))*4,2,2)

    def test_reject_unexpected_physical_color(self):
        bg=bytes((38,58,72))
        fg=bytes((255,255,255))
        with self.assertRaisesRegex(ValueError,"unexpected physical mask color"):
            physical_mask_inventory(bg+fg+bytes((100,100,100))+bg,2,2)

    def test_reject_wrong_physical_background(self):
        with self.assertRaisesRegex(ValueError,"physical background"):
            physical_mask_inventory(bytes((255,255,255))*4,2,2)

    def test_reject_bad_buffer(self):
        with self.assertRaisesRegex(ValueError,"RGB size"):
            self.delta(self.base,b"bad")

if __name__=="__main__":
    unittest.main()
