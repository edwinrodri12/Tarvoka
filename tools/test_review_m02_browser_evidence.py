import copy
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path
from PIL import Image
from review_m02_browser_evidence import audit, sha, warm, difference, CASES, FRAMES, PAIRS

BASE = 'https://example.test/Tarvoka/'
EXPECTED = dict(source_commit='a'*40, bundle_sha256='b'*64, m02_source_sha256='c'*64, m02_revision='1.3.1')


def fixture():
    files, reports = {}, []
    for alias, w, h, touch in CASES:
        frames, pixels = {}, {}
        for n, name in enumerate(FRAMES):
            image = Image.new('RGBA', (w, h), (0, 0, 0, 255))
            crop = Image.new('RGBA', (80, 80))
            crop.putdata([(160+i%20, 40+n*4, 10, 255) if name == 'damage3' else (20+i%20, 20+n*15, 30, 255) for i in range(6400)])
            image.paste(crop, (4,4))
            # Vary rows as well so the 4x4 sampling contains >=12 colors.
            for y in range(80):
                for x in range(80):
                    color = (160+(x+y)%19, 40+y%13, 10, 255) if name == 'damage3' else (20+(x+y)%19, 20+n*15+y%13, 30, 255)
                    image.putpixel((x+4,y+4),color)
            crop = image.crop((4,4,84,84))
            raw = io.BytesIO(); image.save(raw,format='PNG'); data=raw.getvalue()
            files[f'{alias}-{name}.png']=data
            frames[name]=dict(frame=sha(data),viewport=sha(crop.tobytes()),crop=[4,4,84,84],colors=len({image.getpixel((i,j)) for i in range(4,84,4) for j in range(4,84,4)}),warm=sum(map(warm,crop.getdata())))
            pixels[name]=(crop,[4,4,84,84])
        settled=dict(actor='3',stage=4,sink_y=-2.5,sink_phase=1,playing=False,attack=False,foam=False)
        reports.append(dict(alias=alias,width=w,height=h,touch=touch,catalog_link=BASE+'?unidad=m02',render=dict(contexts=1,draws=64,delta=32,lost=0),transfer=dict(url=BASE+'index.pck',sha256=EXPECTED['bundle_sha256'],bytes=12345),entry=dict(role='missile_boat',revision='1.3.1',lod=13,stage=0,same_selector=True,native_viewport=True,actor='1'),low=dict(lod=6,actor='2'),high=dict(lod=13,actor='3'),sink=dict(sink_y=-1.5),settled=settled,stopped=settled.copy(),blocked=settled.copy(),wreckLow=dict(settled,actor='4',lod=6),wreckHigh=dict(settled,actor='5',lod=13),repaired=dict(stage=0,sink_y=0,sink_phase=0,playing=False,wake=False,foam=False),frames=frames,pixelProof={label:difference(pixels[first],pixels[second]) for label,first,second in PAIRS}))
    return files,dict(manifest=dict(EXPECTED,m02_entry='?unidad=m02'),reports=reports)


class AuditTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.images, cls.receipt = fixture()

    def run_audit(self, mutate=lambda f,r:None, expected=EXPECTED):
        images, receipt = self.images.copy(), copy.deepcopy(self.receipt)
        mutate(images,receipt)
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/'browser.zip'
            with zipfile.ZipFile(path,'w',zipfile.ZIP_DEFLATED) as z:
                for name,data in images.items(): z.writestr(name,data)
                z.writestr('receipt.json',json.dumps(receipt))
            return audit(path,expected,BASE)

    def test_valid(self):
        result=self.run_audit();self.assertTrue(result['pass']);self.assertEqual(len(result['reports']),2)

    def test_tampered_png(self):
        with self.assertRaisesRegex(ValueError,'PNG digest'):
            self.run_audit(lambda f,r:f.update({'m02-idle.png':f['m02-move.png']}))

    def test_missing_png(self):
        with self.assertRaisesRegex(ValueError,'PNG inventory'):
            self.run_audit(lambda f,r:f.pop('m02-idle.png'))

    def test_identity(self):
        with self.assertRaisesRegex(ValueError,'identity: source_commit'):
            self.run_audit(expected=dict(EXPECTED,source_commit='d'*40))

    def test_forged_pixel_counts(self):
        with self.assertRaisesRegex(ValueError,'raster receipt mismatch'):
            self.run_audit(lambda f,r:r['reports'][0]['pixelProof']['move'].update(changed_pixels=9999))

    def test_moved_crop(self):
        with self.assertRaisesRegex(ValueError,'viewport digest'):
            self.run_audit(lambda f,r:r['reports'][0]['frames']['idle'].update(crop=[5,4,85,84]))

    def test_wrong_link(self):
        with self.assertRaisesRegex(ValueError,'wrong catalog link'):
            self.run_audit(lambda f,r:r['reports'][1].update(catalog_link=BASE+'m02/'))

    def test_resurfaced_wreck(self):
        with self.assertRaisesRegex(ValueError,'wreck continuity'):
            self.run_audit(lambda f,r:r['reports'][0]['wreckHigh'].update(sink_y=0))

    def test_wrong_pck(self):
        with self.assertRaisesRegex(ValueError,'PCK receipt'):
            self.run_audit(lambda f,r:r['reports'][0]['transfer'].update(sha256='e'*64))

    def test_alpha_only_ignored(self):
        a=Image.new('RGBA',(80,80),(15,20,25,255));b=Image.new('RGBA',(80,80),(15,20,25,0));self.assertEqual(difference((a,[0,0,80,80]),(b,[0,0,80,80]))['changed_pixels'],0)

if __name__=='__main__': unittest.main(verbosity=2)
