import copy
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from review_guard_android_tactical import audit_tactical, STATES

class TacticalTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(); self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name); self.size = [400, 300]
        self.receipt = {k: True for k in ('state_unchanged','same_resources','banks_released','exact_restore','peer_exact','selected_exact')}
        self.receipt.update(masks=[0,4095,0,4095,0,0,4095,0], textures=39, parts=29, texture_retirements=[39]*3, retained_textures=[0]*3, activation_inventory=[{'parts':29,'textures':39,'contacts':True} for _ in range(3)], actor_bbox=[80,80,160,160], depth_clip={'near':.05,'far':48,'default_far':4000})
        base=Image.new('RGBA',self.size,(20,30,40,255))
        for i in range(64): base.putpixel((i,0),(i,0,0,255))
        active=base.copy(); active.paste((255,0,0,255),(100,100,110,110))
        for name in STATES: (active if name in ('active','reactivated','selected') else base).save(self.root/f'map_{name}.png')
    def audit(self): return audit_tactical(self.root,self.receipt,self.size)
    def pixel(self,name,xy):
        p=self.root/f'map_{name}.png'
        with Image.open(p) as im: out=im.copy()
        out.putpixel(xy,(0,0,0,0));out.save(p)
    def test_pass(self):
        a=self.audit();self.assertEqual(a['frames'],8);self.assertEqual(a['comparisons']['activation']['changed_pixels'],100)
    def test_outside(self):
        self.pixel('active',(0,1))
        with self.assertRaisesRegex(ValueError,'localized'): self.audit()
    def test_peer(self):
        self.pixel('peer',(100,100))
        with self.assertRaisesRegex(ValueError,'exact replay peer'): self.audit()
    def test_reactivate(self):
        self.pixel('reactivated',(100,100))
        with self.assertRaisesRegex(ValueError,'exact replay reactivated'): self.audit()
    def test_selected_restored(self):
        self.pixel('selected_restored',(0,1))
        with self.assertRaisesRegex(ValueError,'exact replay selected_restored'): self.audit()
    def test_missing(self):
        (self.root/'map_peer.png').unlink()
        with self.assertRaisesRegex(ValueError,'inventory'): self.audit()
    def test_fake_receipt(self):
        self.receipt['banks_released']=1
        with self.assertRaisesRegex(ValueError,'runtime proof'): self.audit()
    def test_wrong_mask(self):
        self.receipt['masks'][3]=2048
        with self.assertRaisesRegex(ValueError,'masks'): self.audit()
    def test_invalid_depth(self):
        for v in (True,float('nan'),4000,31):
            with self.subTest(v=v):
                self.receipt['depth_clip']['far']=v
                with self.assertRaises(ValueError):self.audit()
    def test_whole_screen(self):
        self.receipt['actor_bbox']=[0,0,400,300]
        with self.assertRaisesRegex(ValueError,'region too broad'):self.audit()
    def test_retained_texture(self):
        self.receipt['retained_textures'][2]=1
        with self.assertRaisesRegex(ValueError,'texture retirement'):self.audit()
    def test_missing_retirement(self):
        del self.receipt['texture_retirements']
        with self.assertRaisesRegex(ValueError,'texture retirement'):self.audit()
    def test_incomplete_retirement(self):
        self.receipt['texture_retirements'][0]=38
        with self.assertRaisesRegex(ValueError,'texture retirement'):self.audit()
    def test_no_visual_change(self):
        (self.root/'map_active.png').write_bytes((self.root/'map_original.png').read_bytes())
        with self.assertRaisesRegex(ValueError,'localized'):self.audit()
    def test_boolean_zero_mask(self):
        self.receipt['masks'][0]=False
        with self.assertRaisesRegex(ValueError,'masks'):self.audit()
    def test_boolean_zero_retained(self):
        self.receipt['retained_textures'][1]=False
        with self.assertRaisesRegex(ValueError,'texture retirement'):self.audit()
    def test_float_inventory(self):
        self.receipt['textures']=39.0
        with self.assertRaisesRegex(ValueError,'resource inventory'):self.audit()
    def test_missing_cycle(self):
        self.receipt['activation_inventory'].pop()
        with self.assertRaisesRegex(ValueError,'activation inventory'):self.audit()
    def test_cycle_incorrect_parts(self):
        self.receipt['activation_inventory'][1]['parts']=28
        with self.assertRaisesRegex(ValueError,'activation inventory'):self.audit()
    def test_cycle_contact(self):
        self.receipt['activation_inventory'][2]['contacts']=1
        with self.assertRaisesRegex(ValueError,'activation inventory'):self.audit()
    def test_invalid_clip_object(self):
        self.receipt['depth_clip']=None
        with self.assertRaisesRegex(ValueError,'clip values'):self.audit()
if __name__=='__main__':unittest.main()
