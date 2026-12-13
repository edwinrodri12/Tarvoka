"""Archive consistency controls, not Android or renderer execution."""
import hashlib
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from android_battle_trace_integrity import verify_attempts


class TraceIntegrityTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.rows = []
        for i, status in enumerate(('READY', 'REJECT', 'READY', 'READY'), 1):
            name = f'launch-attempt-{i:02d}.png'
            path = self.root / name
            Image.new('RGB', (16, 16), (i, 10, 20)).save(path)
            sha = hashlib.sha256(path.read_bytes()).hexdigest()
            row = dict(file=name, pid='123', status=status, capture_sha256=sha)
            if status == 'READY':
                row['evidence'] = {'sha256': sha}
            else:
                row['reason'] = 'Not ready'
            self.rows.append(row)

    def verify(self):
        return verify_attempts(self.root, 'launch', '123', self.rows)

    def test_all_attempts_bound(self):
        self.assertEqual(self.verify(), {'ready': 3, 'rejected': 1, 'captures': 4})

    def test_rejected_and_early_ready_cannot_be_replaced(self):
        for row in self.rows[:2]:
            path = self.root / row['file']
            data = path.read_bytes()
            path.write_bytes(data + b'changed')
            with self.subTest(row=row), self.assertRaisesRegex(ValueError, 'capture digest mismatch'):
                self.verify()
            path.write_bytes(data)

    def test_rejected_metadata_must_not_claim_acceptance(self):
        row = self.rows[1]
        for field, value in [('reason', ''), ('evidence', {}), ('delta', .1), ('hud_clear', {}), ('status', 'UNKNOWN')]:
            original = dict(row)
            row[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.verify()
            row.clear()
            row.update(original)

    def test_no_capture_after_two_ready_frames(self):
        row = self.rows[1]
        row.update(status='READY', evidence={'sha256': row['capture_sha256']})
        del row['reason']
        with self.assertRaisesRegex(ValueError, 'continued after readiness'):
            self.verify()

    def test_missing_and_extra_capture(self):
        path = self.root / self.rows[1]['file']
        data = path.read_bytes()
        path.unlink()
        with self.assertRaisesRegex(ValueError, 'Missing or unsafe'):
            self.verify()
        path.write_bytes(data)
        (self.root / 'launch-attempt-05.png').write_bytes(data)
        with self.assertRaisesRegex(ValueError, 'inventory mismatch'):
            self.verify()

    def test_pid_path_and_accepted_digest_mismatch(self):
        row = self.rows[0]
        for field, value in [('pid', '999'), ('file', '../outside.png'), ('evidence', {'sha256': '0'*64})]:
            original = row[field]
            row[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.verify()
            row[field] = original

    def test_final_pair_required(self):
        row = self.rows[-1]
        row.update(status='REJECT', reason='Not ready')
        del row['evidence']
        with self.assertRaisesRegex(ValueError, 'Missing two accepted frames'):
            self.verify()


if __name__ == '__main__':
    unittest.main(verbosity=2)
