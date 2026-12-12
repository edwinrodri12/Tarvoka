"""Synthetic negative controls for Android native touch evidence."""
import copy
import unittest
from verify_m03_android_touch import validate_tap,validate_receipt,validate_physical_mapping,STEPS,COUNTS,COUNT_KEYS,INPUT_SCOPE,NAMES

class TouchContract(unittest.TestCase):
    def setUp(self):
        self.request=dict(index=0,label="NAVEGAR",x=1000,y=200,screen=[1280,720],bounds=[900,150,200,60])
        self.row={**self.request,"events":[dict(pressed=True,index=0,x=1000,y=200),dict(pressed=False,index=0,x=1000,y=200)]}
        self.tap=(0,1000,200)
        self.receipt=dict(schema=1,revision="1.39",runtime_os="Android",android_feature=True,physical_phone=False,
                          failures=[],input=INPUT_SCOPE,frame_size=[900,650],pressed_labels=STEPS[:],
                          touches=[{} for _ in STEPS],frames={n+".png":"a"*64 for n in NAMES},
                          workloads=[dict(faction=f,lod=l,**dict(zip(COUNT_KEYS,COUNTS[l])))
                                     for f in range(-1,8) for l in (6,8,13)])
    def verify(self):
        validate_tap(self.row,self.request,self.tap,(1280,720),0)
    def test_good_tap(self):self.verify()
    def test_good_receipt(self):validate_receipt(self.receipt)
    def test_wrong_button(self):
        self.row["label"]="ATACAR"
        with self.assertRaisesRegex(ValueError,"request identity"):self.verify()
    def test_forged_adb_coordinates(self):
        self.tap=(0,999,200)
        with self.assertRaisesRegex(ValueError,"ADB coordinate identity"):self.verify()
    def test_missing_release(self):
        self.row["events"].pop()
        with self.assertRaisesRegex(ValueError,"two native"):self.verify()
    def test_wrong_release_index(self):
        self.row["events"][1]["index"]=1
        with self.assertRaisesRegex(ValueError,"down/up"):self.verify()
    def test_outside_hitbox(self):
        self.row["events"][0]["x"]=899
        with self.assertRaisesRegex(ValueError,"inside native button"):self.verify()
    def test_wrong_screen(self):
        with self.assertRaisesRegex(ValueError,"screenshot dimensions"):
            validate_tap(self.row,self.request,self.tap,(720,1280),0)
    def test_reject_physical_claim(self):
        self.receipt["physical_phone"]=True
        with self.assertRaisesRegex(ValueError,"runtime receipt"):validate_receipt(self.receipt)
    def test_reject_fake_signal_input(self):
        self.receipt["input"]="signal emission only"
        with self.assertRaisesRegex(ValueError,"input scope"):validate_receipt(self.receipt)
    def test_reject_changed_budget(self):
        self.receipt["workloads"][0]["visible_meshes"]+=1
        with self.assertRaisesRegex(ValueError,"four-field native budget"):validate_receipt(self.receipt)
    def test_reject_duplicate_variant(self):
        self.receipt["workloads"][0]=copy.deepcopy(self.receipt["workloads"][1])
        with self.assertRaisesRegex(ValueError,"variant inventory"):validate_receipt(self.receipt)

class PhysicalMappingContract(unittest.TestCase):
    def setUp(self):
        # Actual failing screenshot: root logical 1520x720, Android 2280x1080.
        # The old 979x122 request missed the physical button.
        self.row=dict(bounds=[800,100,358,44],viewport=[0,0,1520,720],
                      scale=[1.5,1.5],screen=[2280,1080],x=1469,y=183,
                      events=[dict(x=979.333333,y=122),dict(x=979.333333,y=122)])

    def test_real_observed_scale(self):
        validate_physical_mapping(self.row)

    def test_old_logical_coordinates_rejected(self):
        self.row.update(x=979,y=122)
        with self.assertRaisesRegex(ValueError,"logical button center"):
            validate_physical_mapping(self.row)

    def test_wrong_event_but_inside_hitbox(self):
        self.row["events"][0]["x"]=950
        with self.assertRaisesRegex(ValueError,"actual ADB position"):
            validate_physical_mapping(self.row)

    def test_nonuniform_scale(self):
        self.row["scale"]=[1.5,1.4]
        with self.assertRaisesRegex(ValueError,"uniform physical scale"):
            validate_physical_mapping(self.row)

    def test_false_display_size(self):
        self.row["screen"]=[1920,1080]
        with self.assertRaisesRegex(ValueError,"physical viewport dimensions"):
            validate_physical_mapping(self.row)

    def test_nonzero_viewport_origin(self):
        self.row["viewport"]=[10,20,1520,720]
        self.row["bounds"]=[810,120,358,44]
        for e in self.row["events"]:
            e["x"]+=10
            e["y"]+=20
        validate_physical_mapping(self.row)

if __name__=="__main__":unittest.main()
