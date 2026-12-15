#!/usr/bin/env python3
"""Negative controls on copies of the exact archived M06 build evidence."""
import argparse
import json
from pathlib import Path
import tempfile
import unittest

import audit_m06_build_pair as audit


class PairTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.payload = audit.unpack(cls.apk_path.read_bytes())
        cls.evidence = audit.unpack(cls.build_path.read_bytes())

    def altered(self, name, value, message):
        evidence = dict(self.evidence)
        evidence[name] = value
        with self.assertRaisesRegex(ValueError, message):
            audit.verify(self.payload, evidence)

    def test_exact_pair(self):
        result = audit.audit(self.apk_path, self.build_path)
        self.assertEqual((result['apk_members'], len(result['native_suite_logs']), result['host_test_runs']), (1421, 9, 57))
        self.assertFalse(result['runtime_certified'])
        self.assertFalse(result['independent_apk_signature_verified'])
        self.assertFalse(result['production_approved'])

    def test_outer_pin(self):
        with tempfile.TemporaryDirectory() as directory:
            p = Path(directory)/'different.zip'
            p.write_bytes(b'wrong archive')
            with self.assertRaisesRegex(ValueError, 'Archive pin mismatch'):
                audit.audit(p, self.build_path)

    def test_source_identity(self):
        self.altered('source_tree.txt', b'0'*40+b'\n', 'Source mismatch')

    def test_reference_bytes(self):
        payload = dict(self.payload)
        payload['battle-reference.json'] += b'\n'
        with self.assertRaisesRegex(ValueError, 'Payload digest mismatch'):
            audit.verify(payload, self.evidence)

    def test_inventory(self):
        self.altered('entries.txt', self.evidence['entries.txt']+b'foreign.txt\n', 'inventory transcript mismatch')

    def test_manifest(self):
        data = json.loads(self.evidence['binary-manifest.json'])
        data['runtime_certified'] = True
        self.altered('binary-manifest.json', json.dumps(data).encode(), 'Manifest receipt mismatch')

    def test_native(self):
        data = json.loads(self.evidence['api36-preparation.json'])
        data['native']['lib/x86_64/libgodot_android.so'] = '0'*64
        self.altered('api36-preparation.json', json.dumps(data).encode(), 'Native library receipt mismatch')

    def test_back_bridge(self):
        self.altered('api36-back-bridge.java', self.evidence['api36-back-bridge.java']+b'\n', 'Back bridge receipt mismatch')

    def test_plugin(self):
        data = json.loads(self.evidence['api36-safe-insets-preparation.json'])
        data['source_sha256'] = '0'*64
        self.altered('api36-safe-insets-preparation.json', json.dumps(data).encode(), 'Plugin source receipt mismatch')

    def test_signature_transcript(self):
        self.altered('signature.txt', self.evidence['signature.txt'].replace(audit.CERT.encode(), b'0'*64), 'Signature transcript mismatch')

    def test_suite_receipt(self):
        line = audit.SUITES['rebase.log'].encode()
        self.altered('rebase.log', self.evidence['rebase.log'].replace(line, b'prefix '+line), 'Missing or repeated suite receipt')

    def test_suite_error(self):
        self.altered('back.log', self.evidence['back.log']+b'\nSCRIPT ERROR: injected\n', 'Script failure')

    def test_host_receipt(self):
        self.altered('driver.log', self.evidence['driver.log'].replace(b'Ran 5 tests', b'Ran 4 tests'), 'Host test receipt mismatch')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk_archive', type=Path)
    p.add_argument('build_archive', type=Path)
    a = p.parse_args()
    PairTests.apk_path, PairTests.build_path = a.apk_archive, a.build_archive
    unittest.main(argv=[__file__], verbosity=2)
