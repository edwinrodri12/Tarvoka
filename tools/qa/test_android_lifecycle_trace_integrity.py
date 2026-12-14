import copy
import hashlib
import tempfile
import unittest
from pathlib import Path

from android_lifecycle_trace_integrity import verify_attempts


def frame(path):
    data = path.read_bytes()
    if data == b'bad':
        raise ValueError('blank')
    return hashlib.sha256(data).hexdigest(), int(data)


class TraceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def fixture(self, stage, values):
        rows, streak = [], 0
        nav = stage in ('settings', 'return')
        for i, value in enumerate(values, 1):
            name = f'{stage}-attempt-{i:02d}.png'
            raw = b'bad' if value is None else str(value).encode()
            (self.root / name).write_bytes(raw)
            sha = hashlib.sha256(raw).hexdigest()
            row = dict(file=name, pid='42', capture_sha256=sha)
            if not nav:
                row['attempt'] = i
            if value is None:
                streak = 0
                row.update(status='REJECT', reason='blank')
                if nav:
                    row['consecutive'] = 0
            else:
                matches = (value >= 20 if stage == 'settings' else value <= 8) if nav else True
                streak = streak + 1 if matches else 0
                row.update(status=('MATCH' if nav else 'READY') if matches else 'REJECT',
                           evidence={'sha256': sha}, consecutive=streak)
                if nav:
                    row['fraction'] = value / 100
            rows.append(row)
        return rows

    def verify(self, stage, rows):
        ref = 0 if stage in ('settings', 'return') else None
        return verify_attempts(self.root, stage, '42', rows, frame, lambda a, b: abs(a-b)/100, ref)

    def test_readiness_reject_resets_streak(self):
        rows = self.fixture('resume', [1, None, 1, 1])
        self.assertEqual(self.verify('resume', rows), rows[-1]['capture_sha256'])

    def test_navigation_valid_nonmatching_and_invalid_frames(self):
        for stage, values in [('settings', [1, None, 30, 40]), ('return', [30, None, 4, 5])]:
            with self.subTest(stage=stage):
                rows = self.fixture(stage, values)
                self.assertEqual(self.verify(stage, rows), rows[-1]['capture_sha256'])

    def test_rejected_capture_tampering(self):
        rows = self.fixture('settings', [None, 30, 30])
        (self.root / rows[0]['file']).write_bytes(b'0')
        with self.assertRaisesRegex(ValueError, 'digest mismatch'):
            self.verify('settings', rows)

    def test_wrong_decisions_and_pid(self):
        rows = self.fixture('settings', [1, None, 30, 30])
        for index, key, value in [(0, 'status', 'MATCH'), (0, 'fraction', .2), (1, 'reason', ''),
                                  (2, 'pid', '43'), (2, 'consecutive', 2), (3, 'consecutive', 1)]:
            with self.subTest(index=index, key=key):
                altered = copy.deepcopy(rows)
                altered[index][key] = value
                with self.assertRaises(ValueError):
                    self.verify('settings', altered)

    def test_early_acceptance_not_reusable(self):
        rows = self.fixture('launch', [1, 1, None, 1, 1])
        with self.assertRaisesRegex(ValueError, 'continued after acceptance'):
            self.verify('launch', rows)

    def test_extra_missing_and_symlink_capture(self):
        rows = self.fixture('launch', [1, 1])
        extra = self.root / 'launch-attempt-99.png'
        extra.write_bytes(b'1')
        with self.assertRaisesRegex(ValueError, 'inventory mismatch'):
            self.verify('launch', rows)
        extra.unlink()
        path = self.root / rows[0]['file']
        path.unlink()
        with self.assertRaisesRegex(ValueError, 'Missing or unsafe'):
            self.verify('launch', rows)
        path.symlink_to(self.root / rows[1]['file'])
        with self.assertRaisesRegex(ValueError, 'Missing or unsafe'):
            self.verify('launch', rows)


if __name__ == '__main__':
    unittest.main()
