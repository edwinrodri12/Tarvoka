"""Synthetic raster controls only; not Godot evidence."""
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from audit_guard_shoulder_raster import audit, SIZE

SHA = 'a' * 40


class ShoulderAuditTests(unittest.TestCase):
    def fixture(self, *, outside=False, replay=False, broad=False, empty=False, lie=False, missing=False):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        p = Path(t.name)
        rows = []
        for side in (-1, 1):
            a = Image.new('RGBA', SIZE, (32, 50, 70, 255))
            b = a.copy()
            if not empty:
                b.paste((60, 50, 70, 255), (101, 101, 106, 106))
            if outside:
                b.putpixel((0, 0), (32, 50, 70, 254))
            d = b.copy()
            if replay:
                d.putpixel((102, 102), (32, 50, 70, 254))
            for k, im in zip(('original', 'curved', 'original_replay', 'curved_replay'), (a, b, a, d)):
                if not (missing and k == 'curved_replay' and side == 1):
                    im.save(p / f'side_{side}_{k}.png')
            rows.append({'side': side, 'bbox': [0, 0, 640, 400] if broad else [96, 96, 120, 120], 'changed_pixels': (0 if empty else 25) + int(outside) + int(lie), 'outside': int(outside), 'exact_replay': True, 'same_resources': True})
        (p / 'receipt.json').write_text(json.dumps({'source_commit': SHA, 'failures': 0, 'raster': rows}))
        return p

    def test_valid(self):
        self.assertEqual(audit(self.fixture(), SHA)['frames'], 8)

    def test_alpha_outside(self):
        with self.assertRaisesRegex(ValueError, 'localized'):
            audit(self.fixture(outside=True), SHA)

    def test_replay_alpha(self):
        with self.assertRaisesRegex(ValueError, 'nonexact replay'):
            audit(self.fixture(replay=True), SHA)

    def test_broad_region(self):
        with self.assertRaisesRegex(ValueError, 'too broad'):
            audit(self.fixture(broad=True), SHA)

    def test_no_change(self):
        with self.assertRaisesRegex(ValueError, 'localized'):
            audit(self.fixture(empty=True), SHA)

    def test_receipt_lie(self):
        with self.assertRaisesRegex(ValueError, 'receipt mismatch'):
            audit(self.fixture(lie=True), SHA)

    def test_wrong_source(self):
        with self.assertRaisesRegex(ValueError, 'source'):
            audit(self.fixture(), 'b' * 40)

    def test_missing(self):
        with self.assertRaises(FileNotFoundError):
            audit(self.fixture(missing=True), SHA)


if __name__ == '__main__':
    unittest.main()
