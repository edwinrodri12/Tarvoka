"""Negative fixtures for two-piece archive locality and native receipts."""
import unittest
from copy import deepcopy
from PIL import Image
from review_a08_nine_mode_archive import part_paths, verify_native, verify_actor
from review_a08_ventral_webgl_archive import recheck_raster, PARTS

class NineArchiveTests(unittest.TestCase):
    def setUp(self):
        self.before=Image.new('RGB',(160,160))
        self.before.putdata([(x%251,(x*7)%251,(x*13)%251) for x in range(160*160)])
        self.after=self.before.copy()
        self.paths=part_paths('relief')
        self.parts=[]
        for i,path in enumerate(sorted(self.paths)):
            x=20+i*60
            for y in range(32,42):
                for xx in range(x+2,x+12):
                    self.after.putpixel((xx,y),tuple((c+128)%256 for c in self.before.getpixel((xx,y))))
            self.parts.append(dict(path=path,rect=[x,30,x+20,50],changed=100))
        self.proof=dict(region=[0,0,160,160],parts=self.parts,inside=200,outside=0,
            maxOutside=0,colorsBefore=len(set(self.before.getdata())),
            colorsAfter=len(set(self.after.getdata())))

    def test_two_parts(self):
        self.assertEqual(recheck_raster(self.before,self.after,self.before,self.proof,self.paths)['inside'],200)

    def test_wrong_layer(self):
        with self.assertRaisesRegex(ValueError,'inventory'):
            recheck_raster(self.before,self.after,self.before,self.proof,part_paths('aft'))

    def test_forged_part_pixels(self):
        self.parts[0]['changed']=99
        with self.assertRaisesRegex(ValueError,'per-part'):
            recheck_raster(self.before,self.after,self.before,self.proof,self.paths)

    def test_invalid_actor_budget(self):
        info=dict(role='bomber',same_selector=True,review='relief',review_active=True,
            focus='bottom',lod=13,stage=0,transparent=0,visible_meshes=122,triangles=5371,
            review_extra_triangles=1716)
        with self.assertRaisesRegex(ValueError,'native actor'):
            verify_actor(info,'relief')

    def test_duplicate_plates(self):
        info=dict(role='bomber',same_selector=True,review='ventral',review_active=True,
            focus='bottom',lod=13,stage=0,transparent=0,visible_meshes=120,triangles=5116,
            review_extra_triangles=1460,ventral_fittings=dict(triangles=128,materials=1,
            new_materials=0,new_textures=0,parts=[dict(path=next(iter(PARTS)),visible=True,
            triangles=32,uv_count=96)]*4))
        with self.assertRaisesRegex(ValueError,'predecessor'):
            verify_actor(info,'ventral')

    def test_wrong_input(self):
        with self.assertRaisesRegex(ValueError,'native input'):
            verify_native(dict(input='mouse',trace=[]),'touch',2)

if __name__=='__main__':unittest.main()
