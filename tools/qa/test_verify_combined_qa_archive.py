#!/usr/bin/env python3
"""Synthetic archive fixtures and Git tree cross-check, never a game QA receipt."""
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import zipfile
from PIL import Image
import verify_combined_qa_archive as q


def png(size,color):
    out=io.BytesIO();Image.new('RGB',size,color).save(out,format='PNG');return out.getvalue()


def write_zip(path, rows):
    with zipfile.ZipFile(path,'w',zipfile.ZIP_DEFLATED) as z:
        for name, raw in rows.items():
            z.writestr(name,raw)


def obj(data):return json.dumps(data).encode()


class Gate(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name);self.archive=self.root/'qa.zip'

    def inventory(self):
        git=self.root/'git';git.mkdir()
        def call(*args):return subprocess.check_output(['git','-C',str(git),*args])
        call('init','-q')
        for name in ('a.txt','a.b','a/x','a/z','b/z','a0'):
            p=git/name;p.parent.mkdir(exist_ok=True,parents=True);p.write_text(name)
        (git/'a0').chmod(0o755)
        call('add','.');tree=call('write-tree').decode().strip()
        raw=call('ls-tree','-r',tree)
        self.assertEqual(q.tree_from_inventory(raw),(6,tree))
        return raw,tree

    def test_tree_reconstruction_against_git(self):
        raw,tree=self.inventory()
        self.assertNotEqual(q.tree_from_inventory(raw.replace(b'a/x',b'a/y'))[1],tree)
        for bad in (raw+raw.splitlines()[0]+b'\n',raw.replace(b'a/x',b'../x'),raw.replace(b'a/x',b'a.txt/x'),raw.replace(b'100644',b'040000'),b''):
            with self.assertRaises(ValueError):q.tree_from_inventory(bad)

    def test_native_archive_and_mutations(self):
        inventory,tree=self.inventory();frame=png((960,720),(25,38,61))
        art=dict(source_commit=q.SOURCE,revision='1.6.0',failures=0,variants=27,artistic_approval=False,
                 inventory={'6':{'triangles':512,'parts':6},'8':{'triangles':640,'parts':6},'13':{'triangles':2016,'parts':10}},
                 frames={tag:dict(width=960,height=720,png_sha256=q.sha(frame)) for tag in q.TAGS})
        rows={'e/source_commit.txt':q.SOURCE,'e/source_tree.txt':tree,'e/harness_commit.txt':q.NATIVE,
              'e/source-tree-inventory.txt':inventory,'e/results.tsv':'\n'.join('PASS\t'+s for s in sorted(q.SUITES)),
              'e/test_a03_loitering_art_v1.log':q.ART_PASS,'art/receipt.json':obj(art),
              **{'art/'+tag+'.png':frame for tag in q.TAGS}}
        def run(data):write_zip(self.archive,data);return q.verify_native(self.archive,tree=tree,count=6)
        self.assertEqual(run(rows)['a03_frames'],28)
        changes=[('e/source_commit.txt','0'*40),('e/source-tree-inventory.txt',inventory.replace(b'a/x',b'a/y')),
                 ('e/results.tsv','PASS\t'+next(iter(q.SUITES))),('e/test_a03_loitering_art_v1.log','no pass'),
                 ('art/receipt.json',obj(dict(art,revision='1.5.0'))),('art/receipt.json',obj(dict(art,artistic_approval=True))),
                 ('art/receipt.json',obj(dict(art,inventory={}))),('art/front.png',png((960,720),(1,2,3))),
                 ('art/front.png',png((800,600),(25,38,61))),('other/front.png',frame),('../unsafe',b'x')]
        for name,value in changes:
            with self.subTest(name=name),self.assertRaises(ValueError):run(dict(rows,**{name:value}))
        missing=dict(rows);missing.pop('art/front.png')
        with self.assertRaises(ValueError):run(missing)

    def test_atlas_archive_and_mutations(self):
        good=png((768,1536),(25,38,61));stale=png((768,1536),(1,2,3))
        m=dict(schema=1,size=[768,1536],cell_px=96,columns=8,poses=q.POSES,atlas='tarvoka_units_32x4.png',
               frames={role+'/'+pose:[i%8*96,(i//8*4+j)*96,96,96] for i,role in enumerate(q.ROLES) for j,pose in enumerate(q.POSES)})
        rows={'source_commit.txt':q.ATLAS,'positive.log':'ATLAS import alpha_border=true fixture\n'+q.ATLAS_PASS,
              'restored.log':'ATLAS import alpha_border=true fixture\n'+q.ATLAS_PASS,'negative.log':'ERROR: Prebuilt atlas pixels differ from source raster',
              'corrected.png.import':'[params]\nprocess/fix_alpha_border=true\n','corrected.png':good,'stale.png':stale,'manifest.json':obj(m)}
        def finish(data):
            data=dict(data)
            for name,log in [('corrected.png','export.log'),('stale.png','stale-export.log')]:
                data[log]='PASS TARVOKA atlas 32 x 4 = 128 real raster frames at (768, 1536); sha256 '+q.sha(data[name])
            data['asset.sha256']='\n'.join(q.sha(data[n])+'  /tmp/evidence/'+n for n in ('corrected.png','stale.png','manifest.json'))
            return data
        def run(data):write_zip(self.archive,data);return q.verify_atlas(self.archive)
        valid=finish(rows);self.assertEqual(run(valid)['frames'],128)
        for name,value in [('source_commit.txt','0'*40),('negative.log',q.ATLAS_PASS),('positive.log','failed'),('restored.log','failed'),
                           ('corrected.png.import','process/fix_alpha_border=false'),('asset.sha256','0'*64+'  corrected.png'),
                           ('export.log','wrong digest'),('corrected.png',stale),('other/manifest.json',obj(m))]:
            with self.subTest(name=name),self.assertRaises(ValueError):run(dict(valid,**{name:value}))
        for replacement in (dict(rows,**{'manifest.json':obj(dict(m,frames={}))}),dict(rows,**{'stale.png':good}),dict(rows,**{'corrected.png':png((2,2),(1,2,3))})):
            with self.assertRaises(ValueError):run(finish(replacement))

    def test_prior_failed_atlas_is_not_approval(self):
        path=os.environ.get('TARVOKA_FAILED_ATLAS_ARCHIVE')
        if not path:self.skipTest('Historical archive not supplied')
        old=Path(path)
        self.assertEqual(q.sha(old.read_bytes()),'e190a5acb0b41e6f2354b1edd787c892413bf4987b047f55ff56c9b13d0714eb')
        with self.assertRaisesRegex(ValueError,'Wrong atlas identity'):q.verify_atlas(old)
        with self.assertRaises(ValueError):q.verify_atlas(old,harness='9dcd7902a147e2b91c712196a140ddf2213d61c2')


if __name__=='__main__':unittest.main()
