"""Synthetic identity tests; independent component parsers have their own tests."""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import json
import zipfile
import audit_android_release_bundle as audit


class BundleTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.apk_zip = self.root/'apk.zip'
        self.identity_zip = self.root/'identity.zip'
        self.apk = self.root/'raw.apk'
        self.apk.write_bytes(b'fixture-only')
        self.policy = {'source_commit':'a'*40, 'run_id':'123', 'run_attempt':'2', 'event':'pull_request',
                       'apk_sha256':audit.digest(self.apk)}
        self.receipt = {**self.policy, 'schema':2, 'package':'com.edwinrodri12.tarvoka', 'label':'TARVOKA',
                        'launch_orientation':'landscape', 'abis':['arm64-v8a'], 'version_code':1,
                        'version_name':'0.1.0', 'launcher_verified_pngs':12, 'physical_android_validation':False,
                        'debug_signing_mode':'ephemeral', 'certificate_sha256':'b'*64, 'apk_bytes':self.apk.stat().st_size}
        self.save()

    def save(self, extras=False):
        with zipfile.ZipFile(self.apk_zip,'w') as z:
            z.writestr(audit.APK_NAME,self.apk.read_bytes())
            if extras:
                z.writestr('extra.apk',b'x')
        with zipfile.ZipFile(self.identity_zip,'w') as z:
            z.writestr(audit.IDENTITY_NAME,json.dumps(self.receipt))
        self.policy.update(apk_zip_sha256=audit.digest(self.apk_zip),identity_zip_sha256=audit.digest(self.identity_zip))

    def verify(self, aligned=True, wrong_component=False):
        sha = self.policy['apk_sha256']
        with patch.object(audit.audio,'inspect',return_value={'apk_sha256':sha,'clips':list(range(12)),'scripts':list(range(8))}), \
             patch.object(audit.campaign,'inspect',return_value={'apk_sha256':'f'*64 if wrong_component else sha,'campaign_scenes':50,'script_count_including_main':31}), \
             patch.object(audit.native,'inspect_page_size',return_value={'apk_sha256':sha,'static_alignment_pass':aligned}):
            return audit.verify(self.apk_zip,self.identity_zip,self.policy,16384)

    def test_exact_valid_bundle_never_certifies_release(self):
        result=self.verify()
        self.assertTrue(result['requested_structural_gates_pass'])
        self.assertFalse(result['commercial_release_certified'])
        self.assertFalse(result['physical_android_certified'])

    def test_alignment_failure_reported(self):
        self.assertFalse(self.verify(False)['requested_structural_gates_pass'])

    def test_wrong_zip_digest(self):
        self.policy['apk_zip_sha256']='f'*64
        with self.assertRaisesRegex(ValueError,'ZIP SHA256 mismatch'):
            self.verify()

    def test_wrong_identity_digest(self):
        self.policy['identity_zip_sha256']='f'*64
        with self.assertRaisesRegex(ValueError,'ZIP SHA256 mismatch'):
            self.verify()

    def test_unexpected_extra_archive_entry(self):
        self.save(extras=True)
        with self.assertRaisesRegex(ValueError,'Unexpected artifact inventory'):
            self.verify()

    def test_wrong_checkout_attempt_run_event(self):
        for key,value in [('source_commit','c'*40),('run_attempt','1'),('run_id','99'),('event','workflow_dispatch')]:
            with self.subTest(key=key):
                old=self.receipt[key];self.receipt[key]=value;self.save()
                with self.assertRaisesRegex(ValueError,'Build receipt differs'):
                    self.verify()
                self.receipt[key]=old

    def test_wrong_apk_payload_with_new_zip_digest(self):
        self.apk.write_bytes(b'fixture-bad!');self.save()
        with self.assertRaisesRegex(ValueError,'APK SHA256 mismatch'):
            self.verify()

    def test_wrong_component_digest(self):
        with self.assertRaisesRegex(ValueError,'Component audit APK identity mismatch'):
            self.verify(wrong_component=True)

    def test_duplicate_json_fields(self):
        with self.assertRaisesRegex(ValueError,'Duplicate JSON key'):
            audit.read_json(b'{"a":1,"a":2}')

    def test_invalid_policy_fields(self):
        self.policy['run_attempt']='0'
        with self.assertRaisesRegex(ValueError,'Invalid run_attempt'):
            self.verify()

    def test_unsafe_identity_claims(self):
        for field,value in [('debug_signing_mode','persistent'),('physical_android_validation',True),('abis',['x86_64'])]:
            with self.subTest(field=field):
                old=self.receipt[field];self.receipt[field]=value;self.save()
                with self.assertRaises(ValueError): self.verify()
                self.receipt[field]=old


if __name__ == '__main__':
    unittest.main(verbosity=2)
