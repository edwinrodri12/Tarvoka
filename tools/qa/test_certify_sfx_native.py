#!/usr/bin/env python3
"""Test the admission coordinator, not the underlying native engine."""
import io
import json
from pathlib import Path
import unittest
from unittest.mock import patch
import zipfile

import certify_sfx_native as gate


class Admission(unittest.TestCase):
    def setup_bytes(self):
        pre = gate.PRE
        ev = gate.captures.PREFIX
        data = {pre+'harness_commit.txt':'a'*40+'\n',pre+'engine-version.txt':gate.ENGINE+'\n',ev+'engine_version.txt':gate.ENGINE+'\n',ev+'engine.sha256':gate.ENGINE_SHA256+'  /tmp/godot\n',pre+'recovery.json':json.dumps({'transport_verified':True,'tracks':43,'master_list_blob':gate.source_archive.MASTER_BLOB,'bundle_sha256':'0b5f49f6d2f5ede6c9d90d59b9ccf1ff6083103b695de7deb4cd5ee7d75bb7f6'})}
        for name, n in [('harness.log',8),('final-inventory.log',2),('pack-audit-test.log',3),('replay-test.log',5),('v33-replay-test.log',5)]:
            data[pre+name]=f'Ran {n} tests in 0.01s\n\nOK\n'
        data[pre+'insets-freshness.log']='PASS native safe-insets freshness checks=146\nPASS source SHA256 '+gate.JAVA_SHA256+'\n'
        data[pre+'insets-java.log']=''.join(f'PASS group {i}\n' for i in range(8))+'PASS real plugin source SHA256 '+gate.JAVA_SHA256+'\n'
        return data

    def zip(self, data):
        buf=io.BytesIO()
        with zipfile.ZipFile(buf,'w') as z:
            for name, value in data.items():z.writestr(name,value)
        return zipfile.ZipFile(buf)

    def test_preflight(self):
        with self.zip(self.setup_bytes()) as z:
            self.assertTrue(gate.preflight(z,'a'*40,True)['java_mock_contracts'])

    def test_mutations(self):
        pre=gate.PRE; ev=gate.captures.PREFIX
        for name in (pre+'harness_commit.txt',pre+'engine-version.txt',ev+'engine_version.txt',ev+'engine.sha256',pre+'harness.log',pre+'v33-replay-test.log',pre+'insets-freshness.log',pre+'insets-java.log'):
            with self.subTest(name=name):
                data=self.setup_bytes();data[name]='WRONG\n'
                with self.zip(data) as z, self.assertRaises(ValueError):gate.preflight(z,'a'*40,True)

    def run_admission(self, outcome='success', native_pass=True, mismatch=False, bad_plan=False):
        plan=b'independent plan\n'
        args=dict(sha256='b'*64,source='c'*40,tree='d'*40,harness='a'*40,plan=plan,plan_blob='0'*40 if bad_plan else gate.source_archive.git_hash('blob',plan),run_conclusion=outcome,merged=True)
        source={'verified_evidence_files':80,'pcm_receipt_identity':'x'}
        capture={'verified_files':79 if mismatch else 80,'pcm_identity':'x','native_pass':native_pass,'capture_frames':10,'capture_peaks':{'one':.2}}
        with patch.object(gate.source_archive,'replay',return_value=source),patch.object(gate.captures,'replay',return_value=capture),patch.object(gate.stereo,'replay',return_value={'frames':10,'peak':.2}),patch.object(gate.zipfile,'ZipFile',return_value=self.zip(self.setup_bytes())):
            return gate.certify(Path('fixture.zip'),**args)

    def test_native_pass_scope(self):
        r=self.run_admission()
        self.assertEqual(r['status'],'PASS_EXACT_LINUX_NATIVE_ONLY')
        self.assertTrue(r['native_pass'])
        self.assertFalse(any(r[k] for k in ('release_approved','physical_audio_approved','android_approved','web_approved')))

    def test_valid_failed_diagnostic(self):
        self.assertEqual(self.run_admission('failure',False)['status'],'DIAGNOSTIC_FAILED_NATIVE')

    def test_reject_wrong_identity_or_status(self):
        for args in ({'outcome':'success','native_pass':False},{'outcome':'failure','native_pass':True},{'mismatch':True},{'bad_plan':True},{'outcome':'in_progress'}):
            with self.subTest(args=args), self.assertRaises(ValueError):self.run_admission(**args)

if __name__=='__main__':unittest.main()
