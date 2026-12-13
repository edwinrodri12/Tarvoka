"""Synthetic controls only; these do not render Godot geometry."""
import json
import shutil
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from review_guard_integral_mask import audit, FLAGS, STATES


class MaskAuditTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(); self.addCleanup(temp.cleanup)
        self.root = Path(temp.name); self.source = 'a'*40
        self.receipt = dict(source_commit=self.source, failures=0, retired=8, retained=0, retired_meshes=24, retained_meshes=0, rows=[])
        for i in range(8):
            row = dict(faction=i, original_triangles=6208, candidate_triangles=6124, visible_meshes=67, source_triangles=288, mask_triangles=204, new_textures=0, head_bbox=[20,20,60,60], close_head_bbox=[10,10,140,110])
            row.update({k: True for k in FLAGS}); self.receipt['rows'].append(row)
            a = Image.new('RGBA',(160,120),(20,30,40,255))
            for j in range(64): a.putpixel((j,0),(j,i,120,255))
            b = a.copy(); b.paste((180,20,30,255),(30,30,40,40))
            c = a.copy(); c.paste((60,110,170,255),(25,25,120,100))
            d = c.copy(); d.paste((180,20,30,255),(35,40,90,80))
            for state, frame in zip(STATES,(a,b,a,b,c,d)): frame.save(self.root/f'f{i}_{state}.png')
        self.write()

    def write(self):
        (self.root/'receipt.json').write_text(json.dumps(self.receipt))

    def run_audit(self):
        return audit(self.root,self.source)

    def pixel(self,state,point):
        p=self.root/f'f0_{state}.png'
        with Image.open(p) as im: frame=im.copy()
        frame.putpixel(point,(0,0,0,0)); frame.save(p)

    def test_pass(self):
        result=self.run_audit(); self.assertEqual(result['frames'],48); self.assertEqual(result['rows'][0]['changed_pixels'],100); self.assertEqual(result['rows'][0]['triangles_saved'],84)

    def test_missing(self):
        (self.root/'f7_close_candidate.png').unlink()
        with self.assertRaisesRegex(ValueError,'inventory'): self.run_audit()

    def test_outside(self):
        for state in ('candidate','warm'): self.pixel(state,(0,1))
        with self.assertRaisesRegex(ValueError,'localized body'): self.run_audit()

    def test_close_outside(self):
        self.pixel('close_candidate',(0,1))
        with self.assertRaisesRegex(ValueError,'localized closeup'): self.run_audit()

    def test_restore_alpha(self):
        self.pixel('restored',(1,1))
        with self.assertRaisesRegex(ValueError,'exact RGBA'): self.run_audit()

    def test_warm_alpha(self):
        self.pixel('warm',(1,1))
        with self.assertRaisesRegex(ValueError,'exact RGBA'): self.run_audit()

    def test_triangle_math(self):
        self.receipt['rows'][0]['candidate_triangles']=6123; self.write()
        with self.assertRaisesRegex(ValueError,'triangle budget'): self.run_audit()

    def test_new_texture(self):
        self.receipt['rows'][0]['new_textures']=1; self.write()
        with self.assertRaisesRegex(ValueError,'texture inventory'): self.run_audit()

    def test_retained_mesh(self):
        self.receipt['retained_meshes']=1; self.write()
        with self.assertRaisesRegex(ValueError,'resource retirement'): self.run_audit()

    def test_boolean_zero(self):
        self.receipt['retained']=False; self.write()
        with self.assertRaisesRegex(ValueError,'resource retirement'): self.run_audit()

    def test_owner(self):
        self.receipt['rows'][0]['whole_restore']=1; self.write()
        with self.assertRaisesRegex(ValueError,'ownership'): self.run_audit()

    def test_close_alias(self):
        for suffix, original in [('close_original','original'),('close_candidate','candidate')]: shutil.copyfile(self.root/f'f0_{original}.png',self.root/f'f0_{suffix}.png')
        with self.assertRaisesRegex(ValueError,'aliases body'): self.run_audit()

    def test_duplicate_faction(self):
        for state in STATES: shutil.copyfile(self.root/f'f0_{state}.png',self.root/f'f7_{state}.png')
        with self.assertRaisesRegex(ValueError,'duplicate faction'): self.run_audit()

    def test_bad_scope(self):
        self.receipt['rows'][0]['close_head_bbox']=[20,20,60,60]; self.write()
        with self.assertRaisesRegex(ValueError,'projected head scope'): self.run_audit()

    def test_apng(self):
        p=self.root/'f0_close_candidate.png'
        with Image.open(p) as im: a=im.copy()
        b=a.copy(); b.putpixel((5,5),(220,1,2,255)); a.save(p,save_all=True,append_images=[b],duration=100)
        with self.assertRaisesRegex(ValueError,'static PNG'): self.run_audit()

    def test_duplicate_receipt_key(self):
        p=self.root/'receipt.json'; p.write_text(p.read_text().replace('"retained": 0','"retained": 1, "retained": 0'))
        with self.assertRaisesRegex(ValueError,'duplicate receipt key'): self.run_audit()


if __name__ == '__main__': unittest.main()
