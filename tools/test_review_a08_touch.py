"""Synthetic fixtures only; not evidence of a real browser run."""
import io
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from PIL import Image, ImageDraw
from review_a08_touch import audit, digest, delta, thumb, BASE, ACTIONS, AREA, SIDEBAR

SOURCE, MODEL, BUNDLE, REV = 'a'*40, 'b'*64, 'c'*64, '1.10.2'


def fixture():
    base = Image.new('RGB',(844,390),(20,20,20))
    ImageDraw.Draw(base).rectangle((840,0,840,168),fill=(120,120,120))
    flight = base.copy()
    ImageDraw.Draw(flight).rectangle((100,100,140,140),fill=(200,200,200))
    scroll = base.copy()
    draw=ImageDraw.Draw(scroll)
    draw.rectangle((840,0,840,168),fill=(20,20,20))
    draw.rectangle((840,112,840,280),fill=(120,120,120))
    draw.rectangle((550,100,600,140),fill=(200,200,200))
    frames={n:base for n in BASE}
    frames.update({'flight-0':flight,'scrolled':scroll})
    files={}
    for n,im in frames.items():
        f=io.BytesIO(); im.save(f,format='PNG'); files[n+'.png']=f.getvalue()
    events=[dict(type=t,x=x,y=y,trusted=True,target='CANVAS') for t,x,y in [('touchstart',680,362),('touchend',680,362),('touchstart',840,84),('touchmove',840,140),('touchend',840,196)]]
    report=dict(source=SOURCE,model=MODEL,revision=REV,manifest=dict(source_commit=SOURCE,a08_source_sha256=MODEL,bundle_sha256=BUNDLE,a08='V'+REV+' EN REVISION'),errors=[],modelArea=dict(x=8,y=42,w=514,h=340),hashes={n:digest(files[n+'.png']) for n in BASE},receipt=dict(role='bomber',revision=REV,same_selector=True,lod=13,stage=0,transparent=0,factions=8,damage_states=5,triangles=3520,visible_meshes=75,actions=sorted(ACTIONS)),initialNoise=0,motion=[delta(base,flight),0,0],restoration=0,sidebarDelta=delta(base,scroll,SIDEBAR),first=thumb(base),moved=thumb(scroll),events=events)
    return files,report


class TouchTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.path=Path(self.tmp.name)/'proof.zip'
    def tearDown(self):
        self.tmp.cleanup()
    def write(self,files,report,duplicate=False):
        with ZipFile(self.path,'w') as z:
            for k,v in files.items(): z.writestr(k,v)
            z.writestr('report.json',json.dumps(report)); z.writestr('touch.log','synthetic')
            if duplicate: z.writestr('initial.png',files['initial.png'])
    def run_audit(self,extended=False):
        return audit(self.path,SOURCE,MODEL,BUNDLE,REV,extended)
    def test_valid(self):
        self.write(*fixture()); self.assertEqual(self.run_audit()['frames'],7)
    def test_identity(self):
        files,r=fixture(); r['manifest']['bundle_sha256']='d'*64; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'package identity'): self.run_audit()
    def test_pixel_receipt(self):
        files,r=fixture(); r['motion'][0]+=1; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'receipt mismatch'): self.run_audit()
    def test_tampered_image(self):
        files,r=fixture(); files['flight-0.png']=files['initial.png']; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'hash mismatch'): self.run_audit()
    def test_untrusted_or_wrong_target(self):
        for field,value in [('trusted',False),('target','BODY')]:
            with self.subTest(field=field):
                files,r=fixture(); r['events'][0][field]=value; self.write(files,r)
                with self.assertRaisesRegex(ValueError,'Untrusted'): self.run_audit()
    def test_missing_touch_end(self):
        files,r=fixture(); r['events'].pop(); self.write(files,r)
        with self.assertRaisesRegex(ValueError,'sequence count'): self.run_audit()
    def test_wrong_native_stage(self):
        files,r=fixture(); r['receipt']['stage']=4; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'LOD/damage'): self.run_audit()
    def test_inventory(self):
        files,r=fixture(); del files['initial.png']; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'ZIP inventory'): self.run_audit()
        self.write(*fixture())
        with self.assertRaisesRegex(ValueError,'ZIP inventory'): self.run_audit(True)
    def test_duplicate(self):
        with self.assertWarns(UserWarning): self.write(*fixture(),duplicate=True)
        with self.assertRaisesRegex(ValueError,'ZIP inventory'): self.run_audit()


if __name__=='__main__': unittest.main()
