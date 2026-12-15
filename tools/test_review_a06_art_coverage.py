import json
from pathlib import Path
import tempfile
import unittest
from PIL import Image
from review_a06_art_coverage import audit, EXPECTED

SOURCE = 'a' * 40


class CoverageTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)
        self.receipt = {'source_commit': SOURCE, 'review_only': True, 'failures': 0,
                        'frames': {}, 'budgets': {str(n): {'triangles': t, 'meshes': 50, 'materials': 8}
                        for n, t in ((6, 2500), (8, 3700), (13, 5500))}}
        for i, (tag, (role, faction, lod, category)) in enumerate(EXPECTED.items()):
            # Synthetic fixtures verify the validator only, never engine evidence.
            seed = 0 if tag == 'faction_restored' else i
            camera = category if category in ('faction', 'lod') else tag
            if tag == 'faction_restored': camera = 'faction'
            image = Image.new('RGBA', (128, 128))
            image.putdata([((x+seed)%256, (x//128+seed*7)%256, seed, 255) for x in range(128*128)])
            image.save(self.folder / (tag + '.png'))
            self.receipt['frames'][tag] = dict(role=role, faction=faction, lod=lod,
                category=category, camera=camera, size=5.0, width=128, height=128)
        self.save()

    def save(self):
        (self.folder / 'receipt.json').write_text(json.dumps(self.receipt))

    def test_complete(self):
        result = audit(self.folder, SOURCE)
        self.assertEqual(result['frame_count'], 38)
        self.assertFalse(result['artistic_approval'])
        self.assertFalse(result['android_fps_measured'])

    def test_wrong_commit(self):
        with self.assertRaisesRegex(ValueError, 'Wrong source'): audit(self.folder, 'b'*40)

    def test_missing_png(self):
        (self.folder / 'macro_gear.png').unlink()
        with self.assertRaisesRegex(ValueError, 'PNGs'): audit(self.folder, SOURCE)

    def test_duplicate_faction(self):
        (self.folder / 'faction_1.png').write_bytes((self.folder / 'faction_0.png').read_bytes())
        with self.assertRaisesRegex(ValueError, 'not distinct'): audit(self.folder, SOURCE)

    def test_repaint_drift(self):
        (self.folder / 'faction_restored.png').write_bytes((self.folder / 'faction_1.png').read_bytes())
        with self.assertRaisesRegex(ValueError, 'restoration'): audit(self.folder, SOURCE)

    def test_camera_drift(self):
        self.receipt['frames']['lod_8']['size'] = 6.0
        self.save()
        with self.assertRaisesRegex(ValueError, 'LOD camera drift'): audit(self.folder, SOURCE)

    def test_blank(self):
        Image.new('RGBA', (128,128)).save(self.folder / 'macro_gear.png')
        with self.assertRaisesRegex(ValueError, 'low-information'): audit(self.folder, SOURCE)

    def test_budget(self):
        self.receipt['budgets']['8']['triangles'] = 3801
        self.save()
        with self.assertRaisesRegex(ValueError, 'LOD 8 budget'): audit(self.folder, SOURCE)

    def test_wrong_role(self):
        self.receipt['frames']['bastion_front']['role'] = 'transport_heli'
        self.save()
        with self.assertRaisesRegex(ValueError, 'Wrong frame identity'): audit(self.folder, SOURCE)

    def test_repeat_angle(self):
        self.receipt['frames']['orbit_045']['camera'] = 'orbit_000'
        self.save()
        with self.assertRaisesRegex(ValueError, 'Repeated orbit camera'): audit(self.folder, SOURCE)

    def test_missing_record(self):
        del self.receipt['frames']['macro_ramp']
        self.save()
        with self.assertRaisesRegex(ValueError, 'coverage records'): audit(self.folder, SOURCE)


if __name__ == '__main__':
    unittest.main()
