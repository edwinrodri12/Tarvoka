"""Strict independent ceiling, dependency and compiled-resource replay fixtures."""
import json
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile, BadZipFile, ZIP_STORED
from extract_a08_replay_package import ROOTS, LAYERS, LEVELS, capability_contract, digest, file_digest, extract
from review_a08_pck import MODEL,FINISH
from test_review_a08_pck import fixture

SOURCE='a'*40
def read_source(source,name):
    assert source==SOURCE
    return name.encode()

class LayeredReplayTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.root=Path(self.tmp.name)
        self.path=self.root/'candidate.zip'
        self.dest=self.root/'web'
    def tearDown(self):self.tmp.cleanup()
    def build(self,level,alter=None,missing=None):
        caps,pins,_,extra=capability_contract(level)
        pack=fixture(tuple(s for s in (MODEL,FINISH,*extra) if s!=missing))
        bundle=digest(pack)
        manifest=dict(source_commit=SOURCE,bundle_sha256=bundle,a08='V1.10.3 EN REVISION',
                      **caps,**{k:digest(read_source(SOURCE,n)) for k,n in pins.items()})
        if alter:alter(manifest)
        with ZipFile(self.path,'w',compression=ZIP_STORED) as z:
            for name in ROOTS:
                data=json.dumps(manifest).encode() if name=='studio-version.json' else pack if name=='index.pck' else b'exact root '+name.encode()
                z.writestr(name,data)
            z.writestr('../ignored',b'not extracted')
        return bundle
    def run_extract(self,level,bundle):
        return extract(self.path,self.dest,file_digest(self.path),SOURCE,bundle,read_source,level)
    def reject(self,level,bundle,message):
        with self.assertRaisesRegex(ValueError,message):self.run_extract(level,bundle)
        self.assertFalse(self.dest.exists())
    def test_all_strict_ceilings(self):
        for level,count in zip(LEVELS,(14,16,22,24,26,28)):
            with self.subTest(level=level):
                bundle=self.build(level)
                self.dest=self.root/f'web-{level}'
                r=self.run_extract(level,bundle)
                self.assertEqual(r['expected_modes'],level)
                self.assertEqual(len(r['compiled_resources']['resources']),count)
                self.assertEqual(set(r['files']),ROOTS)
        self.assertFalse((self.root/'ignored').exists())
    def test_wrong_ceiling(self):
        self.reject(8,self.build(9),'Unsupported')
        self.reject(10,self.build(9),'capability')
        self.reject(7,self.build(10),'Unexpected upper')
    def test_missing_predecessor_claim(self):
        self.reject(11,self.build(11,lambda m:m.pop('a08_skin_review')),'capability')
    def test_missing_predecessor_source(self):
        self.reject(10,self.build(10,lambda m:m.pop('a08_ventral_stack_source_sha256')),'source digest')
    def test_wrong_source_pin(self):
        self.reject(11,self.build(11,lambda m:m.update(a08_dorsal_source_sha256='0'*64)),'source digest')
    def test_upper_hash_without_claim(self):
        self.reject(9,self.build(9,lambda m:m.update(a08_skin_source_sha256='0'*64)),'Unexpected upper')
    def test_missing_compiled_despite_valid_hash(self):
        self.reject(10,self.build(10,missing='A08VentralSkinDetailReview'),'Missing packaged resource')
        self.reject(11,self.build(11,missing='A08DorsalControlFairingsReview'),'Missing packaged resource')
    def test_satin_predecessors_and_ceiling(self):
        self.reject(12,self.build(12,lambda m:m.pop('a08_dorsal_review')),'capability')
        self.reject(12,self.build(12,lambda m:m.pop('a08_satin_source_sha256')),'source digest')
        self.reject(12,self.build(12,missing='A08ControlSurfaceSatinReview'),'Missing packaged resource')
        self.reject(11,self.build(12),'Unexpected upper')
    def test_corrupt_root_crc_never_exposed(self):
        bundle=self.build(10)
        raw=self.path.read_bytes()
        marker=b'exact root index.js'
        self.assertEqual(raw.count(marker),1)
        self.path.write_bytes(raw.replace(marker,b'x'+marker[1:],1))
        with self.assertRaises(BadZipFile):self.run_extract(10,bundle)
        self.assertFalse(self.dest.exists())
    def test_legacy_unchanged(self):
        bundle=self.build(10)
        r=self.run_extract(None,bundle)
        self.assertNotIn('expected_modes',r)
        self.assertEqual(len(r['compiled_resources']['resources']),14)

if __name__=='__main__':unittest.main()
