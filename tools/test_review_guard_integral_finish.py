"""Synthetic controls: no Godot/renderer claims."""
import json
import shutil
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from review_guard_integral_finish import audit, STATES


class IntegralAuditTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(); self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name); self.source = 'a'*40
        self.r = {'source_commit': self.source, 'failures': 0, 'retired': 8, 'retained': 0, 'rows': []}
        for i in range(8):
            self.r['rows'].append(dict(faction=i, body_textures=39, head_textures=11, parts=11, visible_meshes=67, lower_triangles=512, lower_original_triangles=864, lower_textures=3, lower_contact=.005, front_bbox=[20,10,120,110], base_triangles=5720, triangles=6048, prior_mask=0 if i%2==0 else 2048, exact_restore=True, warm_exact=True, head_bbox=[20,20,60,60], closeup=dict(same_actor=True, same_resources=True, focus_active=True, body_camera_size=2.0, camera_size=0.5, head_bbox=[20,10,120,110])))
            a = Image.new('RGBA', (160,120), (30,40,50,255))
            for j in range(64): a.putpixel((j,0),(j,i,100,255))
            b = a.copy(); b.paste((220,20,30,255),(30,30,40,40))
            c = b.copy(); c.paste((30,180,70,255),(30,20,90,80))
            front=c.copy(); front.paste((210,180,30,255),(55,20,100,80))
            for name in STATES: (front if name=='front' else c if name == 'closeup' else b if name in ('integral','warm') else a).save(self.root/f'f{i}_{name}.png')
        self.write()
    def write(self): (self.root/'receipt.json').write_text(json.dumps(self.r))
    def run_audit(self): return audit(self.root,self.source)
    def pixel(self,name,point):
        p=self.root/name
        with Image.open(p) as im: frame=im.copy()
        frame.putpixel(point,(0,0,0,0));frame.save(p)
    def test_pass(self):
        out=self.run_audit();self.assertEqual(out['frames'],48);self.assertEqual(out['rows'][0]['changed_pixels'],100)
    def test_outside(self):
        for name in ('integral','warm'):self.pixel(f'f0_{name}.png',(1,1))
        with self.assertRaisesRegex(ValueError,'localized'):self.run_audit()
    def test_restore_alpha(self):
        self.pixel('f0_restored.png',(1,1))
        with self.assertRaisesRegex(ValueError,'exact RGBA'):self.run_audit()
    def test_warm(self):
        self.pixel('f0_warm.png',(30,30))
        with self.assertRaisesRegex(ValueError,'exact RGBA'):self.run_audit()
    def test_missing(self):
        (self.root/'f7_closeup.png').unlink()
        with self.assertRaisesRegex(ValueError,'inventory'):self.run_audit()
    def test_duplicate(self):
        for name in STATES:shutil.copyfile(self.root/f'f0_{name}.png',self.root/f'f7_{name}.png')
        with self.assertRaisesRegex(ValueError,'duplicate faction'):self.run_audit()
    def test_false_scope(self):
        self.r['rows'][0]['head_bbox']=[0,0,160,120];self.write()
        with self.assertRaisesRegex(ValueError,'head bounds'):self.run_audit()
    def test_old_body(self):
        self.r['rows'][0]['base_triangles']=5508;self.write()
        with self.assertRaisesRegex(ValueError,'triangle budget'):self.run_audit()
    def test_wrong_prior(self):
        self.r['rows'][1]['prior_mask']=0;self.write()
        with self.assertRaisesRegex(ValueError,'selection restoration'):self.run_audit()
    def test_wrong_source(self):
        self.r['source_commit']='b'*40;self.write()
        with self.assertRaisesRegex(ValueError,'source identity'):self.run_audit()

    def test_closeup_alias(self):
        shutil.copyfile(self.root/'f0_integral.png',self.root/'f0_closeup.png')
        with self.assertRaisesRegex(ValueError,'distinct closeup'):self.run_audit()
    def test_closeup_alias_original(self):
        shutil.copyfile(self.root/'f0_body.png',self.root/'f0_closeup.png')
        with self.assertRaisesRegex(ValueError,'distinct closeup'):self.run_audit()
    def test_closeup_duplicate_faction(self):
        shutil.copyfile(self.root/'f0_closeup.png',self.root/'f7_closeup.png')
        with self.assertRaisesRegex(ValueError,'duplicate faction'):self.run_audit()
    def test_closeup_wrong_viewport(self):
        p=self.root/'f0_closeup.png'
        with Image.open(p) as im: frame=im.resize((80,60))
        frame.save(p)
        with self.assertRaisesRegex(ValueError,'paired viewport'):self.run_audit()
    def test_closeup_identity(self):
        self.r['rows'][0]['closeup']['same_resources']=1;self.write()
        with self.assertRaisesRegex(ValueError,'closeup runtime identity'):self.run_audit()
    def test_closeup_missing_receipt(self):
        del self.r['rows'][0]['closeup'];self.write()
        with self.assertRaisesRegex(ValueError,'closeup runtime identity'):self.run_audit()
    def test_closeup_camera(self):
        self.r['rows'][0]['closeup']['camera_size']=2.0;self.write()
        with self.assertRaisesRegex(ValueError,'camera magnification'):self.run_audit()
    def test_closeup_enlargement(self):
        self.r['rows'][0]['closeup']['head_bbox']=[20,20,60,60];self.write()
        with self.assertRaisesRegex(ValueError,'projected head enlargement'):self.run_audit()
    def test_boolean_counts(self):
        self.r['retained']=False;self.write()
        with self.assertRaisesRegex(ValueError,'native lifecycle'):self.run_audit()
    def test_float_inventory(self):
        self.r['rows'][0]['body_textures']=39.0;self.write()
        with self.assertRaisesRegex(ValueError,'resource inventory'):self.run_audit()
    def test_boolean_faction(self):
        self.r['rows'][0]['faction']=False;self.write()
        with self.assertRaisesRegex(ValueError,'eight factions'):self.run_audit()
    def test_duplicate_receipt_key(self):
        p=self.root/'receipt.json';p.write_text(p.read_text().replace('"failures": 0','"failures": 1, "failures": 0'))
        with self.assertRaisesRegex(ValueError,'duplicate receipt key'):self.run_audit()
    def test_animated_closeup(self):
        p=self.root/'f0_closeup.png'
        with Image.open(p) as im: first=im.copy()
        second=first.copy();second.putpixel((5,5),(200,10,20,255))
        first.save(p,save_all=True,append_images=[second],duration=100,loop=0)
        with self.assertRaisesRegex(ValueError,'PNG frame'):self.run_audit()

    def test_contact_gap(self):
        self.r['rows'][0]['lower_contact']=.001;self.write()
        with self.assertRaisesRegex(ValueError,'visor contact'):self.run_audit()
    def test_contact_excess(self):
        self.r['rows'][0]['lower_contact']=.01;self.write()
        with self.assertRaisesRegex(ValueError,'visor contact'):self.run_audit()
    def test_wrong_triangle_delta(self):
        self.r['rows'][0]['triangles']=6047;self.write()
        with self.assertRaisesRegex(ValueError,'exact lower armor'):self.run_audit()
    def test_front_alias(self):
        shutil.copyfile(self.root/'f0_closeup.png',self.root/'f0_front.png')
        with self.assertRaisesRegex(ValueError,'distinct front'):self.run_audit()
    def test_front_bounds(self):
        self.r['rows'][0]['front_bbox']=[20,20,60,60];self.write()
        with self.assertRaisesRegex(ValueError,'front projected'):self.run_audit()

if __name__ == '__main__':unittest.main()
