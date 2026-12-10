"""Adversarial locality and source pin checks for the archived native proof."""
import unittest
from copy import deepcopy
from PIL import Image, ImageDraw
from review_a08_eleven_native_archive import local_raster, projected_box, PATHS

class ElevenArchiveTests(unittest.TestCase):
    def setUp(self):
        self.a=Image.new('RGB',(200,160),(90,100,110))
        self.b=self.a.copy()
        self.rows=[]
        draw=ImageDraw.Draw(self.b)
        for i,path in enumerate(sorted(PATHS)):
            x=15+i*45
            self.rows.append(dict(path=path,screen_rect=[x/200,0.25,(x+20)/200,0.375]))
            draw.rectangle((x+2,42,x+10,53),fill=(200,100,110))
        self.holder=[0,0,1,1]

    def run_raster(self,**kw):
        d=dict(before=self.a,after=self.b,restored=self.a,bottom_before=self.a,
               bottom_after=self.a,rows=self.rows,holder=self.holder)
        d.update(kw)
        return local_raster(**d)

    def test_valid(self):
        result=self.run_raster()
        self.assertEqual(result['changed'],432)
        self.assertEqual(set(result['per_part'].values()),{108})

    def test_outside_even_one_level(self):
        self.b.putpixel((0,0),(91,100,110))
        with self.assertRaisesRegex(ValueError,'nonlocal'):
            self.run_raster()

    def test_exact_restoration(self):
        restored=self.a.copy()
        restored.putpixel((1,1),(91,100,110))
        with self.assertRaisesRegex(ValueError,'restoration'):
            self.run_raster(restored=restored)

    def test_ventral_change(self):
        with self.assertRaisesRegex(ValueError,'ventral'):
            self.run_raster(bottom_after=self.b)

    def test_invisible_fitting(self):
        a,b,c,d=projected_box(self.rows[0]['screen_rect'],self.holder,self.a.size)
        self.b.paste(self.a.crop((a,b,c,d)),(a,b))
        with self.assertRaisesRegex(ValueError,'invisible'):
            self.run_raster()

    def test_duplicate_projection(self):
        rows=deepcopy(self.rows)
        rows[1]['screen_rect']=rows[0]['screen_rect']
        with self.assertRaisesRegex(ValueError,'overlapping'):
            self.run_raster(rows=rows)

    def test_invalid_projection(self):
        with self.assertRaisesRegex(ValueError,'projection'):
            projected_box([0.1,0.2,float('nan'),0.4],self.holder,self.a.size)

    def test_oversized_projection(self):
        with self.assertRaisesRegex(ValueError,'oversized'):
            projected_box([0,0,0.9,0.9],self.holder,self.a.size)

if __name__=='__main__':unittest.main()
