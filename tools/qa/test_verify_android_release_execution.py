import json
import unittest
from unittest.mock import patch

import verify_android_release_execution as verifier
import test_run_android_release_preflight as fixtures


class ExecutionVerificationTests(unittest.TestCase):
    def setUp(self):
        self.tx = fixtures.TransactionTests()
        self.tx.setUp()
        self.addCleanup(self.tx.doCleanups)
        with patch.object(fixtures.runner, 'run_gate', side_effect=self.tx.fake):
            self.tx.execute()
        self.output = self.tx.output
        self.marker = self.output / 'execution.json'

    def verify(self, previous=1, certificate=None):
        return verifier.verify(self.tx.fixture.aab, self.tx.jar, certificate or self.tx.fixture.cert,
                               self.tx.pin, previous, self.output, self.tx.sources)

    def rewrite(self, path, change):
        row = json.loads(path.read_text())
        change(row)
        path.write_text(json.dumps(row))

    def test_valid(self):
        row = self.verify()
        self.assertEqual(row['status'], 'PASS')
        self.assertEqual(row['execution_sha256'], verifier.sha256(self.marker))

    def test_missing_marker_and_unexpected_files(self):
        original = self.marker.read_bytes()
        self.marker.unlink()
        with self.assertRaisesRegex(ValueError, 'inventory'):
            self.verify()
        self.marker.write_bytes(original)
        (self.output / 'other').touch()
        with self.assertRaisesRegex(ValueError, 'inventory'):
            self.verify()

    def test_symlink_receipt(self):
        target = self.tx.root / 'marker-copy'
        self.marker.rename(target)
        self.marker.symlink_to(target)
        with self.assertRaisesRegex(ValueError, 'nonsymlink'):
            self.verify()

    def test_tampering_even_if_marker_hash_updated(self):
        bound = self.output / 'release-receipts.json'
        self.rewrite(bound, lambda row: row.update(signed_entries=True))
        with self.assertRaisesRegex(ValueError, 'digest mismatch'):
            self.verify()
        self.rewrite(self.marker, lambda row: row['receipts'].update({bound.name: verifier.sha256(bound)}))
        with self.assertRaisesRegex(ValueError, 'recomputed binding'):
            self.verify()

    def test_wrong_independent_pins_or_source(self):
        with self.assertRaises(ValueError):
            self.verify(certificate='f'*64)
        with self.assertRaises(ValueError):
            self.verify(previous=2100000000)
        (self.tx.sources / fixtures.runner.SOURCES[0]).write_text('changed')
        with self.assertRaisesRegex(ValueError, 'source digest'):
            self.verify()

    def test_marker_duplicate_and_jar_change(self):
        self.tx.jar.write_bytes(b'wrong')
        with self.assertRaisesRegex(ValueError, 'Bundletool pin'):
            self.verify()
        self.tx.jar.write_bytes(b'pinned mock jar')
        raw = self.marker.read_text()
        self.marker.write_text(raw.replace('"schema": 1', '"schema": 1, "schema": 1'))
        with self.assertRaisesRegex(ValueError, 'Duplicate JSON key'):
            self.verify()


if __name__ == '__main__':
    unittest.main()
