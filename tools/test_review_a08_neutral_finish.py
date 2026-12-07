import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path
from PIL import Image,ImageDraw
import review_a08_neutral_finish as audit

SOURCE='a'*40
HASHES={p:audit.digest(p.encode()) for p in audit.SOURCES}


def png(im):
    out=io.BytesIO()
    im.save(out,format='PNG')
    return out.getvalue()


def render(shift=0,finish=False):
    im=Image.new('RGB',audit.SIZE,(35,55,67))
    d=ImageDraw.Draw(im)
    for i in range(30):
        color=(120+i*3,100+i*2,90+i)
        if finish and i%3==0:
            color=tuple(x-12 for x in color)
        d.rectangle((220+shift+i*15,210,234+shift+i*15,435),fill=color)
    return im


class Contracts(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.path=Path(self.tmp.name)/'proof.zip'
    def tearDown(self):
        self.tmp.cleanup()
    def data(self):
        a,b=render(),render(finish=True)
        files={}
        for i in range(3):
            files[f'exhaust_{i}.png']=png(a)
            files[f'finish_{i}.png']=png(b)
        difference=audit.compare(a,b)
        files['receipt.json']=json.dumps({'source_commit':SOURCE,'pairs':675,'failures':0,'budgets':{'6':[0,0],'8':[0,0],'13':[8,1000]}}).encode()
        files['raster.json']=json.dumps({'source_commit':SOURCE,'sha256':{n:audit.digest(files[n]) for n in audit.NAMES},'differences':{str(i):difference for i in range(3)}}).encode()
        files['source.sha256']=''.join(f'{v}  {k}\n' for k,v in HASHES.items()).encode()
        files['native.log']=b'PASS A08 NEUTRAL PANEL FINISH: 27 variants, 675 action pairs, unchanged geometry and texture budget, six native frames\n'
        return files
    def write(self,files):
        with zipfile.ZipFile(self.path,'w',compression=zipfile.ZIP_DEFLATED) as z:
            for name,data in files.items():
                z.writestr(name,data)
    def test_valid(self):
        self.write(self.data())
        result=audit.audit(self.path,SOURCE,HASHES)
        self.assertEqual(result['status'],'PASS_NATIVE_MATERIAL_EVIDENCE')
        self.assertTrue(all(x['silhouette_difference']==x['outside_model']==0 for x in result['views'].values()))
    def test_wrong_source(self):
        self.write(self.data())
        with self.assertRaisesRegex(ValueError,'Wrong source commit'):
            audit.audit(self.path,'b'*40,HASHES)
        wrong=dict(HASHES);wrong[next(iter(wrong))]='c'*64
        with self.assertRaisesRegex(ValueError,'Source digest mismatch'):
            audit.audit(self.path,SOURCE,wrong)
    def test_mutated_png(self):
        files=self.data();files['finish_0.png']=png(render(shift=20,finish=True))
        self.write(files)
        with self.assertRaisesRegex(ValueError,'Raster SHA256'):
            audit.audit(self.path,SOURCE,HASHES)
    def test_shift_rejected_even_if_rehashed(self):
        files=self.data();files['finish_0.png']=png(render(shift=20,finish=True))
        r=json.loads(files['raster.json']);r['sha256']['finish_0.png']=audit.digest(files['finish_0.png'])
        files['raster.json']=json.dumps(r).encode();self.write(files)
        with self.assertRaisesRegex(ValueError,'silhouette'):
            audit.audit(self.path,SOURCE,HASHES)
    def test_invisible_change(self):
        with self.assertRaisesRegex(ValueError,'Insufficient visible'):
            audit.compare(render(),render())
    def test_background_change(self):
        b=render(finish=True);b.putpixel((0,0),(0,0,0))
        with self.assertRaisesRegex(ValueError,'Background'):
            audit.compare(render(),b)
    def test_tactical_budget(self):
        files=self.data();r=json.loads(files['receipt.json']);r['budgets']['8']=[1,256]
        files['receipt.json']=json.dumps(r).encode();self.write(files)
        with self.assertRaisesRegex(ValueError,'Tactical texture'):
            audit.audit(self.path,SOURCE,HASHES)
    def test_unsafe_archive(self):
        files=self.data();files['../receipt.json']=files['receipt.json'];self.write(files)
        with self.assertRaisesRegex(ValueError,'Unsafe archive path'):
            audit.audit(self.path,SOURCE,HASHES)
    def test_wrong_claimed_count(self):
        files=self.data();r=json.loads(files['raster.json']);r['differences']['0']['rgb_gt6']+=1
        files['raster.json']=json.dumps(r).encode();self.write(files)
        with self.assertRaisesRegex(ValueError,'Raster count'):
            audit.audit(self.path,SOURCE,HASHES)
    def test_missing_frame(self):
        files=self.data();del files['finish_2.png'];self.write(files)
        with self.assertRaisesRegex(ValueError,'Incomplete evidence'):
            audit.audit(self.path,SOURCE,HASHES)


if __name__=='__main__':
    unittest.main()
