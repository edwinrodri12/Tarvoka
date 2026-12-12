"""Synthetic orchestration controls, not an emulator render or Android runtime proof."""
import copy
import unittest
from verify_m03_android_render import (INVENTORY,COUNT_KEYS,INPUT_SCOPE,NAMES,
                                      RESTORES,validate_receipt,validate_pixels)

class AndroidRenderContract(unittest.TestCase):
    def setUp(self):
        self.receipt=dict(schema=1,revision="1.39",runtime_os="Android",
                          android_feature=True,physical_phone=False,failures=[],
                          input=INPUT_SCOPE,engine={"major":4,"minor":3},
                          configured_mobile_renderer="gl_compatibility",frame_size=[900,650],
                          workloads=[dict(faction=f,lod=l,**dict(zip(COUNT_KEYS,INVENTORY[l])))
                                     for f in range(-1,8) for l in (6,8,13)],
                          frames={n+".png":"a"*64 for n in NAMES})
        healthy=bytes([80,90,100])*4
        self.frames={n:healthy for n in NAMES}
        for i,n in enumerate(sorted(NAMES-{"healthy"}-set(RESTORES))):
            self.frames[n]=bytes([90+8*i,90,100])+healthy[3:]

    def test_valid_receipt(self):
        validate_receipt(self.receipt)
    def test_reject_desktop(self):
        self.receipt["runtime_os"]="Linux"
        with self.assertRaisesRegex(ValueError,"runtime receipt"):validate_receipt(self.receipt)
    def test_reject_false_hardware_claim(self):
        self.receipt["physical_phone"]=True
        with self.assertRaisesRegex(ValueError,"runtime receipt"):validate_receipt(self.receipt)
    def test_reject_false_touch_claim(self):
        self.receipt["input"]="physical phone touch"
        with self.assertRaisesRegex(ValueError,"input scope"):validate_receipt(self.receipt)
    def test_reject_duplicate_variant(self):
        self.receipt["workloads"][0]=copy.deepcopy(self.receipt["workloads"][1])
        with self.assertRaisesRegex(ValueError,"variant inventory"):validate_receipt(self.receipt)
    def test_reject_changed_visible_meshes(self):
        self.receipt["workloads"][0]["visible_meshes"]+=1
        with self.assertRaisesRegex(ValueError,"four-field native budget"):validate_receipt(self.receipt)
    def test_reject_missing_frame(self):
        del self.receipt["frames"]["tactical6.png"]
        with self.assertRaisesRegex(ValueError,"frame inventory"):validate_receipt(self.receipt)
    def test_valid_pixel_contract(self):
        self.assertEqual(len(validate_pixels(self.frames)),9)
    def test_reject_single_level_restore(self):
        self.frames["repaired"]=bytes([81,90,100])+self.frames["healthy"][3:]
        with self.assertRaisesRegex(ValueError,"nonexact Android restoration"):validate_pixels(self.frames)
    def test_reject_invisible_attack(self):
        self.frames["attack"]=self.frames["healthy"]
        with self.assertRaisesRegex(ValueError,"missing actual render changes"):validate_pixels(self.frames)
    def test_reject_indistinct_impacts(self):
        self.frames["bullet"]=self.frames["explosive"]
        with self.assertRaisesRegex(ValueError,"indistinct impacts"):validate_pixels(self.frames)
    def test_reject_indistinct_lods(self):
        self.frames["tactical6"]=self.frames["tactical8"]
        with self.assertRaisesRegex(ValueError,"indistinct tactical LODs"):validate_pixels(self.frames)

if __name__=="__main__":unittest.main()
