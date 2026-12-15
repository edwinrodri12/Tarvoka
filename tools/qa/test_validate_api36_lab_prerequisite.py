"""Offline synthetic provenance tests; no genuine Android APK is used."""
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
import validate_api36_lab_prerequisite as gate

class Prerequisite(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)
        self.run={'id':gate.RUN,'head_sha':gate.HEAD,'repository':{'full_name':gate.REPO,'id':1450879714},'event':'push','path':'.github/workflows/qa-3d-sfx-ost43-native.yml','status':'completed','conclusion':'success','run_attempt':1}
        self.jobs={'total_count':4,'jobs':[{'name':name,'run_id':gate.RUN,'head_sha':gate.HEAD,'run_attempt':1,'status':'completed','conclusion':'success'} for name in sorted(gate.JOBS)]}
        self.native={n:('synthetic:'+n).encode() for n in gate.FILES}
        self.cal={'schema':1,'source_commit':gate.SOURCE,'source_tree':gate.TREE,'desktop_only':True,'physical_device_approved':False,'production_approved':False,'sha256':{n:gate.sha(v) for n,v in self.native.items()}}
        self.approval={'schema':1,'status':'ADMITTED_COMBINED_PACKAGE_AND_DESKTOP_ONLY','source_commit':gate.SOURCE,'source_tree':gate.TREE,'music_resources':43,'sfx_resources':67,'a03_resources':10,'apk_sha256':'a'*64,'android_runtime_approved':False,'physical_device_approved':False,'production_approved':False}
        self.refresh()

    def refresh(self):
        raw=json.dumps(self.cal).encode()
        self.approval['calibration_sha256']=gate.sha(raw)
        self.native['desktop-calibration-receipt.json']=raw
        self.native['identity.txt']=(gate.SOURCE+'\n'+gate.TREE+'\n').encode()
        self.native.setdefault('results.txt',('\n'.join(sorted(gate.ROSTER))+'\n').encode())
        rows=[]
        for i,(role,entries) in enumerate((('native',self.native),('admission',{'combined.json':json.dumps(self.approval).encode()}))):
            path=self.root/(role+'.zip')
            with ZipFile(path,'w') as z:
                for n,v in entries.items(): z.writestr('nested/'+n,v)
            rows.append({'name':gate.NAMES[role],'id':i+1,'size_in_bytes':path.stat().st_size,'digest':'sha256:'+gate.file_sha(path),'expired':False,'workflow_run':{'id':gate.RUN,'head_sha':gate.HEAD,'repository_id':1450879714}})
        self.artifacts={'total_count':len(rows),'artifacts':rows}

    def admit(self):
        return gate.admit(self.run,self.jobs,self.artifacts,self.root/'native.zip',self.root/'admission.zip',self.root/'output')

    def test_valid(self):
        r=self.admit()
        self.assertEqual(r['status'],'ADMITTED_API36_LAB_INPUT_ONLY')
        self.assertFalse(r['android_runtime_approved'])
        self.assertEqual((self.root/'output/battle-reference.json').read_bytes(),self.native['battle-reference.json'])

    def test_pending(self):
        self.run['status']='queued'
        with self.assertRaisesRegex(ValueError,'not approved'): self.admit()

    def test_wrong_attempt(self):
        self.jobs['jobs'][0]['run_attempt']=2
        with self.assertRaisesRegex(ValueError,'Unapproved upstream job'): self.admit()

    def test_foreign_artifact(self):
        self.artifacts['artifacts'][0]['workflow_run']['id']=1
        with self.assertRaisesRegex(ValueError,'provenance'): self.admit()

    def test_corrupt_archive(self):
        with (self.root/'native.zip').open('ab') as f: f.write(b'changed')
        with self.assertRaisesRegex(ValueError,'Artifact bytes'): self.admit()

    def test_wrong_source(self):
        self.approval['source_tree']='f'*40; self.refresh()
        with self.assertRaisesRegex(ValueError,'combined admission'): self.admit()

    def test_changed_capture(self):
        self.native['desktop-3d-calibration/active_home.png']=b'changed'; self.refresh()
        with self.assertRaisesRegex(ValueError,'Calibration member differs'): self.admit()

    def test_failed_native(self):
        self.native['results.txt']=self.native['results.txt'].replace(b'exit=0',b'exit=1',1); self.refresh()
        with self.assertRaisesRegex(ValueError,'native success'): self.admit()

    def test_substituted_suite(self):
        self.native['results.txt']=self.native['results.txt'].replace(b'test_ost43_masters',b'test_unrelated_suite',1); self.refresh()
        with self.assertRaisesRegex(ValueError,'native success'): self.admit()

    def test_duplicate_suite(self):
        rows=self.native['results.txt'].splitlines()
        rows[0]=rows[1]
        self.native['results.txt']=b'\n'.join(rows)+b'\n'; self.refresh()
        with self.assertRaisesRegex(ValueError,'native success'): self.admit()

    def test_zip_escape(self):
        self.native['../unsafe']=b'bad'; self.refresh()
        with self.assertRaisesRegex(ValueError,'Unsafe archive'): self.admit()

    def test_false_approval(self):
        self.approval['production_approved']=True; self.refresh()
        with self.assertRaisesRegex(ValueError,'combined admission'): self.admit()

    def test_no_overwrite(self):
        self.admit()
        with self.assertRaises(FileExistsError): self.admit()

if __name__=='__main__': unittest.main(verbosity=2)
