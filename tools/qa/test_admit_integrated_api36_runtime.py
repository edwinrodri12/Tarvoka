"""Synthetic lab archive tests. Manifest/package audit is mocked for extraction cases."""
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile
import admit_integrated_api36_runtime as gate
import validate_api36_lab_prerequisite as upstream

class LabAdmission(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root=Path(temp.name)
        self.head='a'*40; self.run_id=100
        self.run={'id':self.run_id,'head_sha':self.head,'repository':{'full_name':upstream.REPO,'id':1450879714},'head_branch':gate.BRANCH,'path':gate.PATH,'event':'push','status':'completed','conclusion':'success','run_attempt':1}
        self.jobs={'total_count':1,'jobs':[{'name':'build','run_id':self.run_id,'head_sha':self.head,'run_attempt':1,'status':'completed','conclusion':'success'}]}
        self.rows={n:('synthetic:'+n).encode() for n in gate.PAYLOAD}
        def put(name,obj): self.rows[name]=json.dumps(obj).encode()
        self.rows['identity.txt']=(upstream.SOURCE+'\n'+upstream.TREE+'\n').encode()
        self.rows['harness.txt']=(self.head+'\n').encode()
        cal={'schema':1,'source_commit':upstream.SOURCE,'source_tree':upstream.TREE,'desktop_only':True,'physical_device_approved':False,'production_approved':False,'sha256':{n:upstream.sha(self.rows[n]) for n in upstream.FILES}}
        put('desktop-calibration-receipt.json',cal)
        put('lab-prerequisite.json',{'schema':1,'status':'ADMITTED_API36_LAB_INPUT_ONLY','source_commit':upstream.SOURCE,'source_tree':upstream.TREE,'upstream_run':upstream.RUN,'upstream_head':upstream.HEAD,'android_runtime_approved':False,'physical_device_approved':False,'production_approved':False,'calibration_sha256':upstream.sha(self.rows['desktop-calibration-receipt.json'])})
        put('api36-preparation.json',{'scope':'api36_x86_behavior_only','package':gate.PACKAGE,'target_sdk':36,'activity_back_dispatcher_bridge':True,'navigation_visibility_experiment':'api36_status_hidden_navigation_visible','arm64_certified':False,'production_approved':False,'native':{n:'b'*64 for n in gate.NATIVE}})
        put('safe-insets-preparation.json',{'scope':'api36_safe_hud_experiment','plugin':'org.godotengine.plugin.v2.TarvokaSafeInsets','class':'com.godot.game.TarvokaSafeInsets','production_approved':False})
        self.refresh()

    def refresh(self,checksums=None):
        if checksums is None: checksums=''.join(f'{upstream.sha(v)}  ./{n}\n' for n,v in sorted(self.rows.items())).encode()
        self.archive=self.root/'lab.zip'
        with ZipFile(self.archive,'w') as z:
            for n,v in self.rows.items(): z.writestr(n,v)
            z.writestr('SHA256SUMS',checksums)
        self.artifacts={'total_count':1,'artifacts':[{'id':200,'name':gate.NAME,'expired':False,'size_in_bytes':self.archive.stat().st_size,'digest':'sha256:'+upstream.file_sha(self.archive),'workflow_run':{'id':self.run_id,'head_sha':self.head,'repository_id':1450879714}}]}

    def admit(self):
        return gate.admit(self.run,self.jobs,self.artifacts,self.archive,self.root/'output',self.run_id,self.head)

    def test_valid_extraction_not_runtime(self):
        with patch.object(gate,'verify_apk') as audit:
            r=self.admit()
        audit.assert_called_once()
        self.assertEqual(r['status'],'ADMITTED_INTEGRATED_API36_BUILD_ONLY')
        self.assertFalse(r['emulator_runtime_approved'])
        self.assertEqual(r['apk_sha256'],upstream.sha(self.rows[gate.APK]))

    def test_wrong_run(self):
        self.run['id']=99
        with self.assertRaisesRegex(ValueError,'not approved'): self.admit()

    def test_wrong_job(self):
        self.jobs['jobs'][0]['head_sha']='c'*40
        with self.assertRaisesRegex(ValueError,'job identity'): self.admit()

    def test_expired(self):
        self.artifacts['artifacts'][0]['expired']=True
        with self.assertRaisesRegex(ValueError,'artifact provenance'): self.admit()

    def test_archive_mutation(self):
        with self.archive.open('ab') as f: f.write(b'changed')
        with self.assertRaisesRegex(ValueError,'Artifact bytes'): self.admit()

    def test_unexpected_payload(self):
        self.rows['unrelated.apk']=b'bad'; self.refresh()
        with self.assertRaisesRegex(ValueError,'payload roster'): self.admit()

    def test_changed_checksum(self):
        rows=''.join(f'{upstream.sha(v)}  ./{n}\n' for n,v in sorted(self.rows.items()))
        self.refresh(rows.replace(upstream.sha(self.rows[gate.APK]),'0'*64).encode())
        with self.assertRaisesRegex(ValueError,'payload checksum differs'): self.admit()

    def test_stale_calibration(self):
        self.rows['battle-reference.json']=b'changed'; self.refresh()
        with self.assertRaisesRegex(ValueError,'Lab calibration changed'): self.admit()

    def test_wrong_source(self):
        self.rows['identity.txt']=b'old\n'; self.refresh()
        with self.assertRaisesRegex(ValueError,'Wrong lab source'): self.admit()

    def test_fake_physical_approval(self):
        p=json.loads(self.rows['lab-prerequisite.json']);p['physical_device_approved']=True
        self.rows['lab-prerequisite.json']=json.dumps(p).encode();self.refresh()
        with self.assertRaisesRegex(ValueError,'Wrong upstream lab prerequisite'): self.admit()

if __name__=='__main__': unittest.main(verbosity=2)
