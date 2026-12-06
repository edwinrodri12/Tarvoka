import copy
import io
import json
import tarfile
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from review_m03_cross_proof import verify_native,receipt,sha,ART,CONTROLS,FRAME,framing,verify_bundle
from review_m03_evidence import budget,frame_inventory

def fixture():
    frames={name:name.encode() for name in frame_inventory('1.4')}
    rows=[dict(faction=f,lod=l,damage=d,allocated_meshes=40+l,allocated_triangles=1000+l*50,visible_meshes=0 if d==4 else 25+d,visible_triangles=0 if d==4 else 500+l*30+d*30) for f in range(-1,8) for l in (6,8,13) for d in range(5)]
    workload=dict(revision='1.4',states=rows,unique_resources=50,instances=9*sum(40+l for l in (6,8,13)))
    raw=json.dumps(workload).encode()
    sources={ART:sha(b'art'),'tests/test_m03_corvette_v1.gd':sha(b'test')}
    def txt(d):
        return ''.join(f'{v}  {k}\n' for k,v in d.items()).encode()
    proof={'schema':1,'revision':'1.4','checkout':'a'*40,'states':135,'frames':24,'source_sha256':sources,'workload_sha256':sha(raw),'png_sha256':{k:sha(v) for k,v in frames.items()},'budgets':budget(workload,'1.4'),'unique_resources':workload['unique_resources'],'instances':workload['instances']}
    frames.update({'native-proof.json':json.dumps(proof).encode(),'checkout.txt':b'a'*40,'source-sha256.txt':txt(sources),'workload.json':raw,'native.log':b'Godot Engine v4.3\nPASS M03 V1.4: 27 variants, 135 states, 24 actual native renders','controls.log':b'Godot Engine v4.3\nPASS M03 native controls: actual buttons, selectors, rebuild, delayed effects, sinking and detach','frame.log':b'Godot Engine v4.3\nPASS M03 shared-camera helper: three viewport shapes, two aspect modes, four angles, stable D4 and zoom','controls-audit-sha256.txt':txt({CONTROLS:sha(b'controls')}),'frame-sha256.txt':txt({FRAME:sha(b'frame')})})
    return frames

class CrossTests(unittest.TestCase):
    def test_strict(self):
        self.assertEqual(len(verify_native(fixture())[1]),3)
    def test_duplicate_receipt(self):
        with self.assertRaisesRegex(ValueError,'duplicate'):
            receipt(('a'*64+'  a\n') .encode()*2)
    def test_missing_frame(self):
        f=fixture(); del f['frame-sha256.txt']
        with self.assertRaisesRegex(ValueError,'camera receipt absent'):
            verify_native(f)
    def test_historical_not_v14(self):
        with self.assertRaisesRegex(ValueError,'only V1.3'):
            verify_native(fixture(),True)
    def test_tampered_frame(self):
        f=fixture(); f['clean.png']=b'altered'
        with self.assertRaisesRegex(ValueError,'PNG hash'):
            verify_native(f)
    def test_tampered_workload(self):
        f=fixture(); f['workload.json']=b'altered'
        with self.assertRaisesRegex(ValueError,'workload hash'):
            verify_native(f)
    def test_wrong_checkout(self):
        f=fixture(); f['checkout.txt']=b'b'*40
        with self.assertRaisesRegex(ValueError,'native checkout'):
            verify_native(f)
    def test_extra_frame(self):
        f=fixture(); f['extra.png']=b'new'
        with self.assertRaisesRegex(ValueError,'inventory'):
            verify_native(f)

    def test_forged_budget(self):
        f=fixture(); p=json.loads(f['native-proof.json']); p['budgets']['13']['visible_triangles_D0_D4'][0]+=1; f['native-proof.json']=json.dumps(p).encode()
        with self.assertRaisesRegex(ValueError,'recomputed budget'):
            verify_native(f)
    def test_native_failed_log(self):
        f=fixture(); f['frame.log']+=b'\nERROR: actual failure'
        with self.assertRaisesRegex(ValueError,'native log failed'):
            verify_native(f)
    def test_forged_frame_inventory(self):
        f=fixture(); p=json.loads(f['native-proof.json']); p['png_sha256']['fake.png']=p['png_sha256'].pop('clean.png'); f['fake.png']=f.pop('clean.png'); f['native-proof.json']=json.dumps(p).encode()
        with self.assertRaisesRegex(ValueError,'inventory'):
            verify_native(f)
    def test_frame_guards(self):
        i=dict(width_ratio=.6,height_ratio=.5,center_x=.5,center_y=.5,viewport_width=600,viewport_height=390,frame_points=100,compact_panel=dict(state_row=True,quick_actions=2,min_touch_height=44,min_visible_ratio=1))
        framing(i,844,390)
        for key,value in [('center_x',.95),('width_ratio',float('nan')),('frame_points',True),('viewport_width',845)]:
            invalid=copy.deepcopy(i); invalid[key]=value
            with self.assertRaises(ValueError):
                framing(invalid,844,390)
        i['compact_panel']['min_visible_ratio']=1.2
        with self.assertRaisesRegex(ValueError,'controls clipped'):
            framing(i,844,390)
    def test_actual_bundle_and_mutations(self):
        manifest={'bundle_sha256':sha(b'PCK')}
        def write(path, pck=b'PCK', duplicate=False, navigation=True):
            buf=io.BytesIO()
            with tarfile.open(fileobj=buf,mode='w') as tar:
                members=[('./index.pck',pck),('./studio-version.json',json.dumps(manifest).encode()),('./index.html',b'?unidad=m03' if navigation else b'other')]
                if duplicate: members.append(('index.pck',pck))
                for name,data in members:
                    item=tarfile.TarInfo(name); item.size=len(data); tar.addfile(item,io.BytesIO(data))
            with ZipFile(path,'w') as z: z.writestr('artifact.tar',buf.getvalue())
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/'bundle.zip'
            write(path); self.assertEqual(verify_bundle(path,manifest),manifest['bundle_sha256'])
            write(path,pck=b'fake')
            with self.assertRaisesRegex(ValueError,'PCK hash'):
                verify_bundle(path,manifest)
            write(path,duplicate=True)
            with self.assertRaisesRegex(ValueError,'duplicate'):
                verify_bundle(path,manifest)
            write(path,navigation=False)
            with self.assertRaisesRegex(ValueError,'public navigation'):
                verify_bundle(path,manifest)

if __name__=='__main__':
    unittest.main()
