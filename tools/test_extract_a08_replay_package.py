"""Synthetic ZIP fixtures; not a real browser certificate."""
import json
from pathlib import Path
import tempfile
import unittest
import warnings
from zipfile import ZipFile
from extract_a08_replay_package import ROOTS,SOURCES,CAPS,digest,file_digest,extract
from review_a08_pck import MODEL,FINISH,SIX_MODE_EXTRA
from test_review_a08_pck import fixture

SOURCE='a'*40
PACK=fixture((MODEL,FINISH)+SIX_MODE_EXTRA)
BUNDLE=digest(PACK)
def read_source(source,name):
    assert source==SOURCE
    return name.encode()

class ReplayTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name)
        self.z=self.root/'candidate.zip';self.dest=self.root/'web'
        self.manifest={'source_commit':SOURCE,'bundle_sha256':BUNDLE,'a08':'V1.10.3 EN REVISION',**CAPS,
                       **{k:digest(read_source(SOURCE,n)) for k,n in SOURCES.items()}}
    def tearDown(self):self.tmp.cleanup()
    def write(self,omit='',duplicate='',pack=PACK,extra=None):
        with ZipFile(self.z,'w') as z:
            for name in ROOTS:
                if name==omit:continue
                body=json.dumps(self.manifest).encode() if name=='studio-version.json' else pack if name=='index.pck' else b'root fixture'
                z.writestr(name,body)
                if name==duplicate:
                    with warnings.catch_warnings():warnings.simplefilter('ignore');z.writestr(name,body)
            if extra:z.writestr('../ignored',b'outside')
    def run_extract(self,archive=None):
        return extract(self.z,self.dest,archive or file_digest(self.z),SOURCE,BUNDLE,read_source)
    def test_valid(self):
        self.write(extra=True);r=self.run_extract()
        self.assertEqual(set(r['files']),ROOTS)
        self.assertEqual(r['files']['index.pck']['sha256'],BUNDLE)
        self.assertEqual(len(r['compiled_resources']['resources']),14)
        self.assertFalse((self.root/'ignored').exists())
    def test_wrong_archive(self):
        self.write()
        with self.assertRaisesRegex(ValueError,'archive ZIP'):self.run_extract('b'*64)
    def test_missing_and_duplicate(self):
        for kw in ({'omit':'index.wasm'},{'duplicate':'index.pck'}):
            self.write(**kw)
            with self.assertRaisesRegex(ValueError,'root file'):self.run_extract()
    def test_wrong_pack(self):
        self.write(pack=b'forged')
        with self.assertRaisesRegex(ValueError,'PCK digest'):self.run_extract()
    def test_valid_hash_cannot_hide_missing_or_corrupt_compiled_resource(self):
        for pack in (fixture((MODEL,FINISH)),fixture((MODEL,FINISH)+SIX_MODE_EXTRA,bad='md5')):
            actual=digest(pack)
            self.manifest['bundle_sha256']=actual
            self.write(pack=pack)
            with self.assertRaisesRegex(ValueError,'Missing packaged resource|Internal PCK MD5 mismatch'):
                extract(self.z,self.dest,file_digest(self.z),SOURCE,actual,read_source)
            self.assertFalse(self.dest.exists())

    def test_manifest_source_and_capability_and_digest(self):
        for key,value,reason in [('source_commit','b'*40,'manifest identity'),('a08_wing_review','bad','capability'),('a08_wing_source_sha256','c'*64,'source digest')]:
            old=self.manifest[key];self.manifest[key]=value;self.write()
            with self.assertRaisesRegex(ValueError,reason):self.run_extract()
            self.manifest[key]=old
    def test_no_overwrite(self):
        self.write();self.dest.mkdir()
        with self.assertRaisesRegex(ValueError,'overwrite'):self.run_extract()

if __name__=='__main__':unittest.main()
