"""Synthetic receipts only: no actual AAB or signature certification."""
import copy
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import audit_android_release_receipts as qa


class ReceiptTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.aab = root / 'fixture.aab'
        self.aab.write_bytes(b'not an Android bundle')
        self.static = root / 'static.json'
        self.signature = root / 'signature.json'
        self.cert, self.jar = 'a' * 64, 'b' * 64
        digest = qa.sha256(self.aab)
        self.s = dict(schema=1, status='PASS', sha256=digest, bundletool_sha256=self.jar,
                      bundletool_validated=True, issues=[], bundle_page_alignment='PAGE_ALIGNMENT_16K',
                      manifest=dict(issues=[], package=qa.PACKAGE, version_code=2, min_sdk=24,
                                    target_sdk=36, debuggable=False, test_only=False),
                      game_delivery=dict(module='installTime', delivery='install-time', package=qa.PACKAGE,
                                         manifest_sha256='c'*64, asset_inventory_sha256='d'*64,
                                         asset_entries=3, asset_bytes=100, module_counts={'installTime':3}),
                      native_libraries={f'base/lib/arm64-v8a/{name}': dict(passed=True, alignments=[16384, 65536])
                                        for name in ('libgodot_android.so', 'libc++_shared.so')})
        self.j = dict(schema=1, status='PASS', aab_sha256=digest, upload_certificate_sha256=self.cert, signed_entries=3)
        self.write()

    def write(self):
        self.static.write_text(json.dumps(self.s))
        self.signature.write_text(json.dumps(self.j))

    def audit(self, previous=1, cert=None, jar=None):
        return qa.audit(self.aab, self.static, self.signature, cert or self.cert, jar or self.jar, previous)

    def test_valid_bound_receipts(self):
        row = self.audit()
        self.assertEqual(row['status'], 'PASS')
        self.assertEqual(row['aab_sha256'], qa.sha256(self.aab))
        self.assertEqual(row['static_receipt_sha256'], qa.sha256(self.static))
        self.assertEqual(row['signature_receipt_sha256'], qa.sha256(self.signature))
        self.assertEqual(row['native_libraries'], 2)

    def test_mixed_receipts_and_wrong_pins(self):
        for key in ('sha256', 'bundletool_sha256'):
            with self.subTest(key=key):
                old = self.s[key]; self.s[key] = '0' * 64; self.write()
                with self.assertRaises(ValueError): self.audit()
                self.s[key] = old
        self.write()
        for cert, jar in (('0' * 64, self.jar), (self.cert, '0' * 64)):
            with self.assertRaises(ValueError): self.audit(cert=cert, jar=jar)
        self.j['aab_sha256'] = '0' * 64; self.write()
        with self.assertRaises(ValueError): self.audit()

    def test_static_policy_fields_fail_closed(self):
        original = copy.deepcopy(self.s)
        cases = [('status', 'FAIL'), ('schema', True), ('issues', ['failure']),
                 ('bundletool_validated', 1), ('bundle_page_alignment', 'PAGE_ALIGNMENT_4K'),
                 ('native_libraries', {}), ('native_alignment', {})]
        for key, value in cases:
            with self.subTest(key=key):
                self.s = copy.deepcopy(original); self.s[key] = value; self.write()
                with self.assertRaises(ValueError): self.audit()
        self.s = original; self.write()
        for key, value in [('target_sdk', 34), ('version_code', 1), ('debuggable', True),
                           ('test_only', True), ('package', 'wrong'), ('min_sdk', True)]:
            old = self.s['manifest'][key]; self.s['manifest'][key] = value; self.write()
            with self.assertRaises(ValueError): self.audit()
            self.s['manifest'][key] = old
        self.write()
        with self.assertRaises(ValueError): self.audit(previous=2)

    def test_signature_and_native_validation(self):
        for value in (0, 1, True, '3'):
            self.j['signed_entries'] = value; self.write()
            with self.assertRaises(ValueError): self.audit()
        self.j['signed_entries'] = 3
        row = next(iter(self.s['native_libraries'].values()))
        for align in ([], [4096], [24576], [True], ['16384']):
            row['alignments'] = align; self.write()
            with self.assertRaises(ValueError): self.audit()
        row['alignments'] = [16384]; row['passed'] = False; self.write()
        with self.assertRaises(ValueError): self.audit()

    def test_delivery_receipt_is_required_and_typed(self):
        original = copy.deepcopy(self.s['game_delivery'])
        for key,value in [('module','other'),('delivery','on-demand'),('package','other'),
                          ('manifest_sha256','invalid'),('asset_inventory_sha256',None),
                          ('asset_entries',True),('asset_bytes',0),('module_counts',{'installTime':2,'base':1}),
                          ('module_counts',{'installTime':3,'other':1}),('module_counts',{'installTime':4})]:
            self.s['game_delivery'] = dict(original,**{key:value}); self.write()
            with self.assertRaises(ValueError): self.audit()
        del self.s['game_delivery']; self.write()
        with self.assertRaisesRegex(ValueError,'Missing install-time'): self.audit()
        self.s['game_delivery']=original;self.write()
        self.assertEqual(self.audit()['game_asset_inventory_sha256'],'d'*64)

    def test_duplicate_nonfinite_and_oversized_json(self):
        for raw in ('{"schema":1,"schema":1}', '{"x":NaN}', '[]', ' ' * (qa.MAX_RECEIPT + 1)):
            self.static.write_text(raw)
            with self.assertRaises(ValueError): self.audit()

    def test_candidate_changes_and_optimized_cli(self):
        self.aab.write_bytes(b'other file')
        with self.assertRaises(ValueError): self.audit()
        self.aab.write_bytes(b'not an Android bundle')
        original = qa.sha256(self.aab)
        with patch.object(qa, 'sha256', side_effect=[original, '0' * 64]):
            with self.assertRaisesRegex(ValueError, 'changed'): self.audit()
        cmd = [sys.executable, '-O', str(Path(qa.__file__)), str(self.aab), str(self.static), str(self.signature),
               '--upload-certificate-sha256', self.cert, '--bundletool-sha256', self.jar, '--previous-version-code', '1']
        good = subprocess.run(cmd, capture_output=True, text=True)
        self.assertEqual(good.returncode, 0, good.stderr)
        self.assertEqual(json.loads(good.stdout)['status'], 'PASS')
        self.j['signed_entries'] = True; self.write()
        bad = subprocess.run(cmd, capture_output=True, text=True)
        self.assertNotEqual(bad.returncode, 0)
        self.assertIn('signed payload count', bad.stderr)


if __name__ == '__main__':
    unittest.main()
