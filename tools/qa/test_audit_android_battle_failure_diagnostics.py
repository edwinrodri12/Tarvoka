"""Read-only archive tests; no Android or ADB execution."""
import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from android_battle_failure_diagnostics import COMMANDS, collect
from audit_android_battle_failure_diagnostics import audit
from test_classify_android_battle_failure import STARTUP


class FailureAuditTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.diag = self.root / 'failure-diagnostics'
        (self.root / 'first-auto.json').write_text('{"turn":1}')
        (self.root / 'first-manual.json').write_text('{"turn":1}')

    def capture(self, *args, timeout):
        if args == COMMANDS['pid.txt']:
            raise subprocess.CalledProcessError(1, args)
        if args == COMMANDS['gfxinfo.txt']:
            raise subprocess.TimeoutExpired(args, timeout, output=b'partial')
        if args == COMMANDS['logcat.txt']:
            return STARTUP.encode()
        if args == COMMANDS['save-auto.json']:
            return b'{"turn":1}'
        if args == COMMANDS['save-manual.json']:
            return b'{"turn":2}'
        return b'evidence'

    def setup_report(self):
        return collect(self.root, ValueError('pidof failed'), self.capture)

    def mutate(self, transform):
        path = self.diag / 'receipt.json'
        data = json.loads(path.read_text())
        transform(data)
        path.write_text(json.dumps(data))

    def test_valid_failure_is_not_a_gameplay_pass(self):
        self.setup_report()
        result = audit(self.root)
        self.assertEqual(result['status'], 'FAILURE_EVIDENCE_VERIFIED')
        self.assertFalse(result['certifies_recovery'])
        self.assertEqual(result['commands'], len(COMMANDS))
        self.assertEqual(result['command_errors'], 2)
        self.assertEqual(result['classification']['classification'], 'NATIVE_STARTUP_RECREATION_CRASH')
        self.assertEqual(result['save_comparison']['auto']['status'], 'SAME_AS_LAST_OBSERVED')
        self.assertEqual(result['save_comparison']['manual']['status'], 'DIFFERENT_FROM_LAST_OBSERVED')

    def test_digest_and_partial_output_mutations(self):
        self.setup_report()
        for name in ('logcat.txt', 'gfxinfo.txt.stdout', 'save-auto.json'):
            path = self.diag / name
            data = path.read_bytes()
            path.write_bytes(b'x' + data[1:])
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, 'digest mismatch'):
                audit(self.root)
            path.write_bytes(data)

    def test_receipt_metadata_mutations(self):
        self.setup_report()
        path = self.diag / 'receipt.json'
        original = path.read_bytes()
        for transform in (
            lambda r: r['commands']['logcat.txt'].update(command=['shell', 'am', 'force-stop']),
            lambda r: r['commands']['gfxinfo.txt']['stdout'].update(file='../outside'),
            lambda r: r['commands']['pid.txt'].update(status='PASS'),
            lambda r: r['commands'].pop('windows.txt'),
            lambda r: r['commands']['logcat.txt'].update(truncated=True),
            lambda r: r['classification'].update(classification='PASS'),
            lambda r: r['save_comparison']['manual'].update(status='SAME_AS_LAST_OBSERVED'),
            lambda r: r.update(physical_phone=True),
        ):
            self.mutate(transform)
            with self.assertRaises(ValueError):
                audit(self.root)
            path.write_bytes(original)

    def test_previous_save_mutation_detected(self):
        self.setup_report()
        (self.root / 'first-auto.json').write_text('{"turn":5}')
        with self.assertRaisesRegex(ValueError, 'Save comparison mismatch'):
            audit(self.root)

    def test_unexpected_file_and_success_receipt_rejected(self):
        self.setup_report()
        stale = self.diag / 'old.txt'
        stale.write_text('old')
        with self.assertRaisesRegex(ValueError, 'file inventory'):
            audit(self.root)
        stale.unlink()
        (self.root / 'active-battle-receipt.json').write_text('{}')
        with self.assertRaisesRegex(ValueError, 'completion receipt'):
            audit(self.root)

    def test_missing_log_does_not_change_when_final_log_arrives(self):
        def failed(*args, timeout):
            if args == COMMANDS['logcat.txt']:
                raise subprocess.CalledProcessError(1, args)
            return self.capture(*args, timeout=timeout)
        collect(self.root, ValueError('fail'), failed)
        before = audit(self.root)
        (self.root / 'final-logcat.txt').write_text(STARTUP)
        self.assertEqual(audit(self.root), before)
        self.assertEqual(before['classification']['classification'], 'INCOMPLETE_OR_OTHER_FAILURE')

    def test_pid_log_must_match_captured_pid(self):
        def alive(*args, timeout):
            if args == COMMANDS['pid.txt']:
                return b'1234'
            return self.capture(*args, timeout=timeout)
        collect(self.root, ValueError('fail'), alive)
        self.assertEqual(audit(self.root)['commands'], len(COMMANDS) + 1)
        self.mutate(lambda r: r['commands']['process-logcat.txt'].update(command=['logcat','-d','--pid=5678','-v','brief']))
        with self.assertRaisesRegex(ValueError, 'Unexpected diagnostic command'):
            audit(self.root)


if __name__ == '__main__':
    unittest.main(verbosity=2)
