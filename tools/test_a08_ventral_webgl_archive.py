"""Regression fixtures for the independent seventh-mode archive auditor."""
import io
import unittest
from zipfile import ZipFile
from PIL import Image
from review_a08_ventral_webgl_archive import Archive, PARTS, recheck_raster, verify_transfer

class ArchiveAuditTests(unittest.TestCase):
    def setUp(self):
        self.base=Image.new('RGB',(160,160))
        self.base.putdata([(x%251,(x*7)%251,(x*13)%251) for x in range(160*160)])
        self.after=self.base.copy()
        paths=sorted(PARTS)
        self.parts=[dict(path=p,rect=[20+i*30,30,40+i*30,50],changed=100 if i==0 else 0) for i,p in enumerate(paths)]
        for y in range(32,42):
            for x in range(22,32):
                self.after.putpixel((x,y),tuple((c+128)%256 for c in self.base.getpixel((x,y))))
        self.receipt=dict(region=[0,0,160,160],parts=self.parts,inside=100,outside=0,maxOutside=0,
            colorsBefore=len(set(self.base.getdata())),colorsAfter=len(set(self.after.getdata())))

    def test_recompute(self):
        self.assertEqual(recheck_raster(self.base,self.after,self.base,self.receipt),
            dict(inside=100,outside=0,restored=dict(changed=0,max=0)))

    def test_forged_count(self):
        self.receipt['inside']=101
        with self.assertRaisesRegex(ValueError,'count mismatch'):
            recheck_raster(self.base,self.after,self.base,self.receipt)

    def test_forged_part(self):
        self.parts[0]['changed']=0
        with self.assertRaisesRegex(ValueError,'per-part'):
            recheck_raster(self.base,self.after,self.base,self.receipt)

    def test_nonlocal(self):
        for y in range(100,110):
            for x in range(100,110):
                self.after.putpixel((x,y),tuple((c+128)%256 for c in self.base.getpixel((x,y))))
        with self.assertRaisesRegex(ValueError,'nonlocal'):
            recheck_raster(self.base,self.after,self.base,self.receipt)

    def test_restoration(self):
        with self.assertRaisesRegex(ValueError,'restoration'):
            recheck_raster(self.base,self.after,self.after,self.receipt)

    def test_rectangle(self):
        self.parts[0]['rect']=[-1,30,40,50]
        with self.assertRaisesRegex(ValueError,'out of bounds'):
            recheck_raster(self.base,self.after,self.base,self.receipt)

    def archive(self,entries):
        b=io.BytesIO()
        with ZipFile(b,'w') as z:
            for name,content in entries:z.writestr(name,content)
        return ZipFile(b)

    def test_unsafe_zip(self):
        with self.archive([('../escape',b'a')]) as z:
            with self.assertRaisesRegex(ValueError,'unsafe'):Archive(z)

    def test_ambiguous_member(self):
        with self.archive([('a/index.pck',b'a'),('b/index.pck',b'b')]) as z:
            with self.assertRaisesRegex(ValueError,'ambiguous'):
                Archive(z).get('index.pck',100)

    def test_duplicate_json(self):
        with self.archive([('test.json',b'{"a":1,"a":2}')]) as z:
            with self.assertRaisesRegex(ValueError,'Duplicate'):
                Archive(z).json('test.json')

    def test_transfer(self):
        source='a'*40
        t=dict(url='http://127.0.0.1:8129/index.pck?rev='+source,sha256='b'*64,bytes=123)
        verify_transfer(t,'b'*64,123,source)
        for change in [dict(bytes=124),dict(sha256='c'*64),dict(url='http://localhost/index.pck?rev=wrong')]:
            with self.assertRaises(ValueError):
                verify_transfer(dict(t,**change),'b'*64,123,source)

if __name__=='__main__':unittest.main()
