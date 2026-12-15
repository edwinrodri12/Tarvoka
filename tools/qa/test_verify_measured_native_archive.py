"""Synthetic native archive with genuine historical tactical references."""
import copy
import io
import json
from pathlib import Path
import tempfile
import unittest
import zipfile
from PIL import Image, ImageDraw

import verify_converged_native_archive as base
import verify_3d_back_archive as back
import verify_measured_native_archive as measured
import verify_focused_3d_receipts as focused
from verify_combined_qa_archive import TAGS, sha, tree_from_inventory

BASELINE = Path(__file__).resolve().parents[2]/'qa/reference-baselines/m06-api36-16825620655'


def png(size, index=None):
    image=Image.new('RGB',size,(12,34,56))
    if index is not None:ImageDraw.Draw(image).rectangle((index*20,20,index*20+30,60),fill=(220,100,60))
    out=io.BytesIO();image.save(out,format='PNG');return out.getvalue()


def encoded(value):return json.dumps(value).encode()


class MeasuredNative(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.path=Path(self.tmp.name)/'fixture.zip';self.harness='b'*40;self.source='a'*40
        inv=b'100644 blob '+b'c'*40+b'\tproject.godot\n';self.count,self.tree=tree_from_inventory(inv)
        self.proof=dict(status='FOCUSED_NATIVE_RECEIPT_EVIDENCE_ONLY',source_commit=self.source,source_tree=self.tree,run_id=focused.RUN,harness_commit=focused.HEAD,suites=5,**dict.fromkeys(('runtime_approved','visual_approved','physical_device_approved','production_approved'),False))
        self.patterns={**base.PATTERNS,**measured.EXTRA}
        self.files={'source_commit.txt':self.source,'source_tree.txt':self.tree,'harness_commit.txt':self.harness,'source-tree-inventory.txt':inv,'results.tsv':'\n'.join('PASS\t'+x for x in self.patterns)+'\n','engine-version.txt':'4.3.stable.official.77dcf97d8\n','import.log':'ok','reimport.log':'ok','bake.log':'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes\n','atlas.log':'PASS TARVOKA atlas 32 x 4 = 128 real raster frames at (768, 1536); sha256 '+'f'*64+'\n','reference-layout.json':encoded(back.LAYOUT),'focused-proof.json':encoded(self.proof)}
        for name,pattern in self.patterns.items():self.files[name+'.log']=pattern.replace('[1-9][0-9]*','1').replace(r'\ ',' ').replace(r'\.','.')+'\n'
        self.files['test_android_pending_order_reference.log']+=back.BACK+'\n'
        frame=png((960,720));self.files.update({tag+'.png':frame for tag in TAGS})
        self.files['receipt.json']=encoded(dict(source_commit=self.source,revision='1.6.0',failures=0,variants=27,artistic_approval=False,inventory={'6':{'triangles':512,'parts':6},'8':{'triangles':640,'parts':6},'13':{'triangles':2016,'parts':10}},frames={tag:dict(width=960,height=720,png_sha256=sha(frame)) for tag in TAGS}))
        for kind,(name,digest) in measured.BASELINES.items():
            raw=(BASELINE/name).read_bytes();self.assertEqual(sha(raw),digest)
            r=json.loads(raw);r['battle_view']='3d';r['points']={key:[.5,.5] for key in r['points']}
            self.files['android-'+kind+'-3d.json']=encoded(r)
        self.files.update({name:png(size) for name,size in base.C02.items()})
        self.files['tarvoka_biomes_v20_delta_in_battle.png']=png((1280,800))
        self.files.update({'desktop-3d-calibration/'+tag+'.png':png((1520,720),i) for i,tag in enumerate(sorted(back.CAPTURES))})

    def write(self,files):
        with zipfile.ZipFile(self.path,'w',zipfile.ZIP_DEFLATED) as z:
            for name,raw in files.items():z.writestr(name,raw)

    def verify(self,files,proof=None):
        self.write(files)
        return measured.verify(self.path,harness=self.harness,source=self.source,tree=self.tree,count=self.count,focused_proof=self.proof if proof is None else proof,baseline_dir=BASELINE)

    def test_full_25_with_historical_states(self):
        r=self.verify(self.files)
        self.assertEqual(r['status'],'PASS_MEASURED_3D_NATIVE_ARCHIVE_CONTENT_ONLY');self.assertEqual(r['suites'],25)
        self.assertTrue(r['measured_receipt_regression']);self.assertFalse(r['production_approved'])
        self.assertEqual(len(r['desktop_calibration_sha256']),16)

    def test_legacy_24_still_works(self):
        files=dict(self.files);files['results.tsv']='\n'.join('PASS\t'+x for x in base.PATTERNS)+'\n'
        files.pop('test_android_3d_safe_receipt_identity.log');files.pop('focused-proof.json')
        self.write(files)
        self.assertEqual(back.verify(self.path,harness=self.harness,source=self.source,tree=self.tree,count=self.count)['suites'],24)
        with self.assertRaises(ValueError):self.verify(files)

    def test_optional_moved_is_false_but_not_integer(self):
        raw=self.files['android-pending-3d.json'];r=json.loads(raw)
        self.assertNotIn('moved',r['baseline']['units'][0]);back.safe_reference(raw,'pending')
        for value in (0,None,True):
            bad=copy.deepcopy(r);bad['baseline']['units'][0]['moved']=value
            with self.subTest(value=value),self.assertRaises(ValueError):back.safe_reference(encoded(bad),'pending')
        # Unrelated boolean cannot be converted to an integer in a move.
        bad=copy.deepcopy(r);bad['after_a']['units'][2]['acted']=int(bad['after_a']['units'][2]['acted'])
        with self.assertRaises(ValueError):back.safe_reference(encoded(bad),'pending')

    def test_reject_wrong_proof_or_tactical_type_even_with_valid_other_suites(self):
        for name,raw in [('focused-proof.json',encoded({**self.proof,'suites':4})),('test_android_3d_safe_receipt_identity.log','missing'),('results.tsv',self.files['results.tsv']+'PASS\textra\n')]:
            with self.subTest(name=name),self.assertRaises(ValueError):self.verify({**self.files,name:raw})
        with self.assertRaises(ValueError):self.verify(self.files,{**self.proof,'production_approved':True})
        name='android-active-3d.json';r=json.loads(self.files[name]);r['after_first']['units'][0]['acted']=int(r['after_first']['units'][0]['acted'])
        with self.assertRaises(ValueError):self.verify({**self.files,name:encoded(r)})


if __name__=='__main__':unittest.main()
