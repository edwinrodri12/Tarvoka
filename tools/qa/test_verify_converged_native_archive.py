"""Synthetic archive fixtures only: no native, visual or Android certification."""
import copy
import io
import json
from pathlib import Path
import re
import tempfile
import unittest
import zipfile
from PIL import Image
import verify_converged_native_archive as v
from verify_combined_qa_archive import TAGS, sha, tree_from_inventory


def png(size):
    out=io.BytesIO()
    Image.new('RGB',size,(12,34,56)).save(out,format='PNG')
    return out.getvalue()


def encoded(value):
    return json.dumps(value).encode()


def ref(controls,states):
    return dict(schema=1,battle_view='3d',canvas=[1520,720],physical=[2280,1080],
                points={x:[0.3,0.4] for x in controls},
                **{key:dict(version=1,winner=-1,faction=0,units=[{'id':'A','pos':[i,0]}],terrain=[['plain']]) for i,key in enumerate(states)})


class Audit(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.path=Path(self.tmp.name)/'native.zip'
        self.source='a'*40;self.harness='b'*40
        inv=b'100644 blob '+b'c'*40+b'\tproject.godot\n'
        self.count,self.tree=tree_from_inventory(inv)
        self.files={'source_commit.txt':self.source,'source_tree.txt':self.tree,'harness_commit.txt':self.harness,
                    'source-tree-inventory.txt':inv,'results.tsv':'\n'.join('PASS\t'+x for x in v.PATTERNS)+'\n',
                    'engine-version.txt':'4.3.stable.official.77dcf97d8\n','import.log':'ok','reimport.log':'ok',
                    'bake.log':'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes\n',
                    'atlas.log':'PASS TARVOKA atlas 32 x 4 = 128 real raster frames at (768, 1536); sha256 '+'f'*64+'\n'}
        for key,pattern in v.PATTERNS.items():
            line=pattern.replace('[1-9][0-9]*','1').replace(r'\ ', ' ').replace(r'\.', '.')
            self.files[key+'.log']=line+'\n'
        frame=png((960,720))
        self.files.update({tag+'.png':frame for tag in TAGS})
        self.files['receipt.json']=encoded(dict(source_commit=self.source,revision='1.6.0',failures=0,variants=27,artistic_approval=False,
            inventory={'6':{'triangles':512,'parts':6},'8':{'triangles':640,'parts':6},'13':{'triangles':2016,'parts':10}},
            frames={tag:dict(width=960,height=720,png_sha256=sha(frame)) for tag in TAGS}))
        self.files['android-active-3d.json']=encoded(ref(v.ACTIVE,('initial','after_first','after_second','after_third')))
        self.files['android-pending-3d.json']=encoded(ref(v.PENDING,('baseline','after_a','after_b')))
        self.files.update({name:png(size) for name,size in v.C02.items()})
        self.files['tarvoka_biomes_v20_delta_in_battle.png']=png((1280,800))

    def verify(self,files):
        with zipfile.ZipFile(self.path,'w',zipfile.ZIP_DEFLATED) as z:
            for name,content in files.items():z.writestr(name,content)
        return v.verify(self.path,harness=self.harness,source=self.source,tree=self.tree,count=self.count)

    def test_positive_fixture(self):
        r=self.verify(self.files)
        self.assertEqual(r['suites'],24);self.assertEqual(len(r['c02_frame_sha256']),12)
        self.assertFalse(r['production_approved']);self.assertFalse(r['physical_device_approved'])

    def test_rejections(self):
        cases=[('wrong harness',{'harness_commit.txt':'d'*40}),('wrong tree',{'source-tree-inventory.txt':b'bad'}),
               ('missing roster',{'results.tsv':self.files['results.tsv'].split('\n',1)[1]}),
               ('missing PASS',{'test_m04_confirmed_motion_v1.log':'not passed'}),
               ('script error',{'test_m08_confirmed_motion_v1.log':self.files['test_m08_confirmed_motion_v1.log']+'SCRIPT ERROR: fail'}),
               ('duplicate PASS',{'test_sfx_mix_headroom.log':self.files['test_sfx_mix_headroom.log']*2}),
               ('wrong engine',{'engine-version.txt':'4.4'}),('import error',{'import.log':'Parse Error: bad'}),
               ('wrong A03 image',{'front.png':png((128,128))}),
               ('wrong C02 image',{'960x540_initial.png':png((1280,720))}),
               ('unexpected C02 image',{'960x540_unexpected.png':png((960,540))}),
               ('biome cap',{'tarvoka_biomes_v20_delta_in_battle.png':png((1281,800))})]
        key='android-active-3d.json';base=json.loads(self.files[key])
        for name,mutate in [('2D reference',lambda x:x.update(battle_view='2d')),
            ('wrong control roster',lambda x:x['points'].pop('home')),
            ('out-of-bounds',lambda x:x['points'].update(home=[1.01,0.5])),
            ('boolean coordinate',lambda x:x['points'].update(home=[True,0.5])),
            ('NaN coordinate',lambda x:x['points'].update(home=[float('nan'),0.5])),
            ('repeated state',lambda x:x.update(after_first=x['initial'])),
            ('winner changed',lambda x:x['initial'].update(winner=0))]:
            row=copy.deepcopy(base);mutate(row);cases.append((name,{key:encoded(row)}))
        cases.append(('duplicate JSON key',{key:self.files[key].replace(b'"schema": 1',b'"schema": 1, "schema": 1')}))
        for name,delta in cases:
            with self.subTest(name=name),self.assertRaises((ValueError,KeyError)):
                self.verify({**self.files,**delta})
        self.assertEqual(len(cases),20)


if __name__=='__main__': unittest.main()
