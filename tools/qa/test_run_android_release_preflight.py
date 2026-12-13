"""Orchestration fixtures: mock the two external gates, use the real binder."""
import json
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

import run_android_release_preflight as runner
import test_audit_android_release_receipts as fixtures


class TransactionTests(unittest.TestCase):
    def setUp(self):
        self.fixture = fixtures.ReceiptTests()
        self.fixture.setUp()
        self.addCleanup(self.fixture.doCleanups)
        self.root = self.fixture.aab.parent
        self.jar = self.root / 'bundletool.jar'
        self.jar.write_bytes(b'pinned mock jar')
        self.pin = runner.sha256(self.jar)
        self.fixture.s['bundletool_sha256'] = self.pin
        self.fixture.write()
        self.output = self.root / 'release'
        self.sources = self.root / 'sources'
        self.sources.mkdir()
        for name in runner.SOURCES:
            (self.sources / name).write_text(name)
        patcher = patch.object(runner, 'HERE', self.sources)
        patcher.start()
        self.addCleanup(patcher.stop)

    def execute(self):
        return runner.execute(self.fixture.aab, self.jar, self.fixture.cert, self.pin, 1, self.output)

    def fake(self, command, path):
        source = self.fixture.static if command[0] != 'java' else self.fixture.signature
        path.write_bytes(source.read_bytes())

    def test_success_and_no_reuse(self):
        with patch.object(runner, 'run_gate', side_effect=self.fake) as gate:
            record = self.execute()
            self.assertEqual(gate.call_count, 2)
            self.assertEqual(record['status'], 'PASS')
            self.assertEqual(set(p.name for p in self.output.iterdir()), set(runner.OUTPUTS))
            for name, digest in record['receipts'].items():
                self.assertEqual(runner.sha256(self.output / name), digest)
            self.assertEqual(json.loads((self.output / 'execution.json').read_text()), record)
            with self.assertRaisesRegex(ValueError, 'new directory'):
                self.execute()
            self.assertEqual(gate.call_count, 2)

    def test_failure_and_timeout_never_publish(self):
        for error in (subprocess.CalledProcessError(1, ['fake']), subprocess.TimeoutExpired(['fake'], 1)):
            with self.subTest(error=type(error).__name__):
                with patch.object(runner, 'run_gate', side_effect=error) as gate:
                    with self.assertRaises(type(error)):
                        self.execute()
                    self.assertEqual(gate.call_count, 1)
                self.assertFalse(self.output.exists())
                self.assertFalse(list(self.root.glob('.tarvoka-preflight-*')))

    def test_invalid_receipts_never_publish(self):
        self.fixture.j['signed_entries'] = True
        self.fixture.write()
        with patch.object(runner, 'run_gate', side_effect=self.fake):
            with self.assertRaisesRegex(ValueError, 'signed payload'):
                self.execute()
        self.assertFalse(self.output.exists())

    def test_candidate_jar_or_source_changes(self):
        for path in (self.fixture.aab, self.jar, self.sources / runner.SOURCES[0]):
            original = path.read_bytes()
            def mutate(command, receipt_path):
                self.fake(command, receipt_path)
                if command[0] == 'java':
                    path.write_bytes(b'mutated')
            with self.subTest(path=path.name), patch.object(runner, 'run_gate', side_effect=mutate):
                with self.assertRaises(ValueError):
                    self.execute()
            path.write_bytes(original)
            self.assertFalse(self.output.exists())

    def test_wrong_pin_and_destination_fail_before_gate(self):
        with patch.object(runner, 'run_gate') as gate:
            self.jar.write_bytes(b'wrong')
            with self.assertRaisesRegex(ValueError, 'pin mismatch'):
                self.execute()
            self.jar.write_bytes(b'pinned mock jar')
            self.output.symlink_to(self.root / 'missing')
            with self.assertRaisesRegex(ValueError, 'new directory'):
                self.execute()
            gate.assert_not_called()

    def test_real_subprocess_gate_rejects_nonzero(self):
        import sys
        path = self.root / 'raw.json'
        runner.run_gate([sys.executable, '-c', 'print("{}")'], path)
        self.assertEqual(path.read_bytes(), b'{}\n')
        path.unlink()
        with self.assertRaises(subprocess.CalledProcessError):
            runner.run_gate([sys.executable, '-c', 'print("PASS");raise SystemExit(2)'], path)
        self.assertFalse(path.exists())


if __name__ == '__main__':
    unittest.main()
