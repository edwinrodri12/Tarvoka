"""Negative projection and all-frame locality fixtures for four dorsal pieces."""
import unittest
from copy import deepcopy
from PIL import Image, ImageDraw
from review_a08_eleven_mode_archive import PARTS, full_locality

class ElevenWebArchiveTests(unittest.TestCase):
    def setUp(self):
        self.before=Image.new('RGB',(200,160))
        self.before.putdata([(x%251,(x*7)%251,(x*13)%251) for x in range(200*160)])
        self.after=self.before.copy()
        self.rows=[]
        self.parts=[]
        for i,path in enumerate(sorted(PARTS)):
            x=10+i*45
            self.rows.append(dict(path=path,screen_rect=[x/200,.25,(x+20)/200,.375]))
            self.parts.append(dict(path=path,rect=[x-4,36,x+24,64],changed=100))
            for yy in range(42,52):
                for xx in range(x+2,x+12):
                    self.after.putpixel((xx,yy),tuple((c+128)%256 for c in self.before.getpixel((xx,yy))))
        region=[0,0,200,140]
        self.proof=dict(region=region,parts=self.parts,inside=400,outside=0,maxOutside=0,
            colorsBefore=len(set(self.before.crop(region).getdata())),
            colorsAfter=len(set(self.after.crop(region).getdata())))
    def verify(self):
        return full_locality(self.before,self.after,self.before,self.proof,self.rows)
    def test_valid(self):
        self.assertEqual(self.verify()['inside'],400)
    def test_forged_projection(self):
        self.parts[0]['rect'][0]+=1
        with self.assertRaisesRegex(ValueError,'projection receipt'):self.verify()
    def test_outside_holder(self):
        self.after.putpixel((0,159),(255,255,255))
        with self.assertRaisesRegex(ValueError,'nonlocal full-frame'):self.verify()
    def test_missing_piece(self):
        self.rows.pop()
        self.parts.pop()
        with self.assertRaisesRegex(ValueError,'inventory'):self.verify()
    def test_invalid_projection(self):
        self.rows[0]['screen_rect'][2]=float('nan')
        with self.assertRaisesRegex(ValueError,'invalid native'):self.verify()
    def test_bad_count(self):
        self.parts[0]['changed']=99
        with self.assertRaisesRegex(ValueError,'per-part'):self.verify()

if __name__=='__main__':unittest.main()
