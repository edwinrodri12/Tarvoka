"""Small regression tests for the offline audit; no real art or Godot required."""
import io
import tempfile
import unittest
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw

from review_a07_evidence import LOG_MARKERS, REVISIONS, audit, delta, frames, read_archive


def make_png(size, color):
    image = Image.new('RGB', size, (20, 40, 50))
    ImageDraw.Draw(image).rectangle((100, 100, 180, 180), fill=color)
    buf = io.BytesIO()
    image.save(buf, format='PNG')
    return buf.getvalue()


class EvidenceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.entries = {}
        for i, name in enumerate(sorted(frames(20))):
            size = ((1152, 648) if name.startswith('a07-battle-') else (1280, 720) if name == 'a07-shared-studio.png' else (844, 390) if name == 'a07-studio-adaptive-mobile.png' else (960, 680))
            cls.entries[name] = make_png(size, ((i % 5) * 48, ((i // 5) % 5) * 48, (i // 25) * 64))
        cls.entries.update({name: (marker + '\n').encode() for name, marker in LOG_MARKERS.items()})
        cls.entries['fighter-render.log'] += ''.join(
            f'A07 aft fit lod{lod} {name} max position error: 0.00006695\n'
            for _ in range(8) for lod in (8, 13)
            for name in ('FighterAftSpineSeal', 'FighterAftSpineLid')).encode()
        cls.entries['import.log'] = b'Godot import complete\n'

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.archive = Path(self.tmp.name) / 'evidence.zip'

    def write(self, entries):
        with zipfile.ZipFile(self.archive, 'w') as archive:
            for name, data in entries.items():
                archive.writestr(name, data)

    def test_inventory(self):
        self.assertEqual({v: len(frames(v)) for v in REVISIONS}, REVISIONS)

    def test_visual_threshold_boundary(self):
        baseline = Image.new('RGB', (8, 8), (40, 40, 40))
        equal = Image.new('RGB', (8, 8), (52, 40, 40))
        above = Image.new('RGB', (8, 8), (53, 40, 40))
        self.assertEqual(delta(baseline, equal, 12)['pixels'], 0)
        self.assertEqual(delta(baseline, above, 12)['pixels'], 64)

    def test_valid_archive(self):
        self.write(self.entries)
        result = audit(self.archive, 20)
        self.assertTrue(result['image_audit_pass'])
        self.assertTrue(result['native_logs_report_pass'])
        self.assertEqual(result['images'], 81)
        self.assertEqual(len(result['controls']), 26)

    def test_failed_native_log_is_not_pass(self):
        entries = self.entries.copy()
        entries['fighter-render.log'] += b'ERROR: fit regression\n'
        self.write(entries)
        result = audit(self.archive, 20)
        self.assertTrue(result['image_audit_pass'])
        self.assertFalse(result['native_logs_report_pass'])

    def test_missing_or_out_of_range_fit(self):
        for measurement in (None, b'0.001'):
            entries = self.entries.copy()
            if measurement is None:
                entries['fighter-render.log'] = (LOG_MARKERS['fighter-render.log'] + '\n').encode()
            else:
                entries['fighter-render.log'] = entries['fighter-render.log'].replace(b'0.00006695', measurement)
            self.write(entries)
            result = audit(self.archive, 20)
            self.assertTrue(result['image_audit_pass'])
            self.assertFalse(result['native_logs_report_pass'])
            self.assertFalse(result['aft_fit']['pass'])

    def test_v322_exhaust_controls(self):
        entries = self.entries.copy()
        for i, name in enumerate(sorted(frames(22) - frames(20))):
            entries[name] = make_png((960, 680), (255, 60 + i * 40, 200))
        self.write(entries)
        result = audit(self.archive, 22)
        self.assertEqual(result['images'], 85)
        self.assertEqual(len(result['controls']), 29)
        self.assertTrue(result['native_logs_report_pass'])
        self.assertEqual(result['aft_fit']['measurements'], 32)
        entries['a07-exhaust-throttle-off.png'] = entries['a07-exhaust-throttle.png']
        self.write(entries)
        with self.assertRaisesRegex(ValueError, 'no visible change'):
            audit(self.archive, 22)

    def test_v323_canopy_controls_and_fit(self):
        entries = self.entries.copy()
        for i, name in enumerate(sorted(frames(23) - frames(20))):
            entries[name] = make_png((960, 680), (255, 30 + i * 30, 200))
        canopy_lines = ''.join(
            f'A07 canopy fit lod{lod} {name} max position error: 0.00005\n'
            for _ in range(8) for lod in (8, 13)
            for name in ('FighterWindshield', 'FighterCanopyFairing')).encode()
        entries['fighter-render.log'] += canopy_lines
        self.write(entries)
        result = audit(self.archive, 23)
        self.assertEqual(result['images'], 87)
        self.assertEqual(len(result['controls']), 31)
        self.assertTrue(result['native_logs_report_pass'])
        self.assertEqual(result['canopy_fit']['measurements'], 32)
        for invalid in (b'', canopy_lines.replace(b'0.00005', b'0.001'), canopy_lines.replace(b'0.00005', b'nan')):
            entries['fighter-render.log'] = self.entries['fighter-render.log'] + invalid
            self.write(entries)
            result = audit(self.archive, 23)
            self.assertFalse(result['native_logs_report_pass'])
            self.assertFalse(result['canopy_fit']['pass'])

    def test_canopy_weak_visible_control(self):
        entries = self.entries.copy()
        for i, name in enumerate(sorted(frames(23) - frames(20))):
            entries[name] = make_png((960, 680), (255, 30 + i * 30, 200))
        name = 'a07-optical-no-FighterCanopyFairing.png'
        with Image.open(io.BytesIO(entries['a07-view-optical-coating.png'])) as base:
            image = base.copy()
        ImageDraw.Draw(image).rectangle((0, 0, 3, 3), fill=(255, 255, 255))
        buf = io.BytesIO()
        image.save(buf, format='PNG')
        entries[name] = buf.getvalue()
        self.write(entries)
        result = audit(self.archive, 23)
        self.assertFalse(result['image_audit_pass'])
        self.assertEqual(result['weak_visual_controls'], [name])
        self.assertEqual(result['controls'][name]['native_sampled_pixels'], 4)

    def test_v324_wing_profile_controls_and_fit(self):
        entries = self.entries.copy()
        for i, name in enumerate(sorted(frames(24) - frames(20))):
            entries[name] = make_png((960, 680), (255, 30 + i * 30, 200))
        entries['fighter-render.log'] += ''.join(
            f'A07 canopy fit lod{lod} {name} max position error: 0.00005\n'
            for _ in range(8) for lod in (8, 13)
            for name in ('FighterWindshield', 'FighterCanopyFairing')).encode()
        wing_lines = ''.join(
            f'A07 wing profile fit lod{lod} side{side} max position error: 0.00007\n'
            for _ in range(8) for lod in (6, 8, 13) for side in (-1, 1)).encode()
        entries['fighter-render.log'] += wing_lines
        self.write(entries)
        result = audit(self.archive, 24)
        self.assertEqual(result['images'], 89)
        self.assertEqual(len(result['controls']), 32)
        self.assertTrue(result['native_logs_report_pass'])
        self.assertTrue(result['image_audit_pass'])
        self.assertEqual(result['wing_fit']['measurements'], 48)
        good_log = entries['fighter-render.log']
        for invalid in (wing_lines.replace(b'lod6', b'lod8'), wing_lines.replace(b'0.00007', b'0.001')):
            entries['fighter-render.log'] = good_log[:-len(wing_lines)] + invalid
            self.write(entries)
            result = audit(self.archive, 24)
            self.assertFalse(result['wing_fit']['pass'])
            self.assertFalse(result['native_logs_report_pass'])
        entries['fighter-render.log'] = good_log
        name = 'a07-wing-profile-flat.png'
        with Image.open(io.BytesIO(entries['a07-wing-profile.png'])) as base:
            image = base.copy()
        ImageDraw.Draw(image).rectangle((0, 0, 3, 3), fill=(255, 255, 255))
        buf = io.BytesIO()
        image.save(buf, format='PNG')
        entries[name] = buf.getvalue()
        self.write(entries)
        result = audit(self.archive, 24)
        self.assertFalse(result['image_audit_pass'])
        self.assertEqual(result['weak_visual_controls'], [name])
        self.assertEqual(result['controls'][name]['native_sampled_pixels'], 4)

    def test_v325_organic_smoke_control(self):
        entries = self.entries.copy()
        for i, name in enumerate(sorted(frames(25) - frames(20))):
            entries[name] = make_png((960, 680), (255, 30 + i * 25, 200))
        entries['fighter-render.log'] += ''.join(
            f'A07 canopy fit lod{lod} {name} max position error: 0.00005\n'
            for _ in range(8) for lod in (8, 13)
            for name in ('FighterWindshield', 'FighterCanopyFairing')).encode()
        entries['fighter-render.log'] += ''.join(
            f'A07 wing profile fit lod{lod} side{side} max position error: 0.00007\n'
            for _ in range(8) for lod in (6, 8, 13) for side in (-1, 1)).encode()
        self.write(entries)
        result = audit(self.archive, 25)
        self.assertEqual(result['images'], 90)
        self.assertEqual(len(result['controls']), 33)
        self.assertTrue(result['native_logs_report_pass'])
        self.assertTrue(result['image_audit_pass'])
        name = 'a07-damage-d2-legacy-smoke.png'
        with Image.open(io.BytesIO(entries['a07-damage-d2.png'])) as base:
            image = base.copy()
        ImageDraw.Draw(image).rectangle((0, 0, 3, 3), fill=(255, 255, 255))
        buf = io.BytesIO()
        image.save(buf, format='PNG')
        entries[name] = buf.getvalue()
        self.write(entries)
        result = audit(self.archive, 25)
        self.assertFalse(result['image_audit_pass'])
        self.assertEqual(result['weak_visual_controls'], [name])
        self.assertEqual(result['controls'][name]['native_sampled_pixels'], 4)

    def test_v326_sculpted_impact_control(self):
        entries = self.entries.copy()
        for i, name in enumerate(sorted(frames(26) - frames(20))):
            entries[name] = make_png((960, 680), (255, 30 + i * 17, 200))
        entries['fighter-render.log'] += ''.join(
            f'A07 canopy fit lod{lod} {name} max position error: 0.00005\n'
            for _ in range(8) for lod in (8, 13)
            for name in ('FighterWindshield', 'FighterCanopyFairing')).encode()
        entries['fighter-render.log'] += ''.join(
            f'A07 wing profile fit lod{lod} side{side} max position error: 0.00007\n'
            for _ in range(8) for lod in (6, 8, 13) for side in (-1, 1)).encode()
        self.write(entries)
        result = audit(self.archive, 26)
        self.assertEqual(result['images'], 92)
        self.assertEqual(len(result['controls']), 34)
        self.assertTrue(result['image_audit_pass'])
        name = 'a07-action-impact-legacy.png'
        with Image.open(io.BytesIO(entries['a07-action-impact.png'])) as base:
            image = base.copy()
        ImageDraw.Draw(image).rectangle((0, 0, 3, 3), fill=(255, 255, 255))
        buf = io.BytesIO()
        image.save(buf, format='PNG')
        entries[name] = buf.getvalue()
        self.write(entries)
        result = audit(self.archive, 26)
        self.assertFalse(result['image_audit_pass'])
        self.assertEqual(result['weak_visual_controls'], [name])

    def test_v327_graded_flame_and_fracture_controls(self):
        entries = self.entries.copy()
        for i, name in enumerate(sorted(frames(27) - frames(20))):
            entries[name] = make_png((960, 680), (255, 30 + i * 16, 200))
        entries['fighter-render.log'] += ''.join(
            f'A07 canopy fit lod{lod} {name} max position error: 0.00005\n'
            for _ in range(8) for lod in (8, 13)
            for name in ('FighterWindshield', 'FighterCanopyFairing')).encode()
        entries['fighter-render.log'] += ''.join(
            f'A07 wing profile fit lod{lod} side{side} max position error: 0.00007\n'
            for _ in range(8) for lod in (6, 8, 13) for side in (-1, 1)).encode()
        self.write(entries)
        result = audit(self.archive, 27)
        self.assertEqual(result['images'], 94)
        self.assertEqual(len(result['controls']), 36)
        self.assertTrue(result['image_audit_pass'])
        for control, original in (
            ('a07-damage-d3-flat-flame.png', 'a07-damage-d3.png'),
            ('a07-damage-d4-legacy-fracture.png', 'a07-damage-d4.png'),
        ):
            weak = entries.copy()
            with Image.open(io.BytesIO(entries[original])) as base:
                image = base.copy()
            ImageDraw.Draw(image).rectangle((0, 0, 3, 3), fill=(255, 255, 255))
            buf = io.BytesIO()
            image.save(buf, format='PNG')
            weak[control] = buf.getvalue()
            self.write(weak)
            result = audit(self.archive, 27)
            self.assertFalse(result['image_audit_pass'])
            self.assertEqual(result['weak_visual_controls'], [control])
            self.assertEqual(result['controls'][control]['native_sampled_pixels'], 4)

    def test_v328_cohesive_smoke_control(self):
        entries = self.entries.copy()
        for i, name in enumerate(sorted(frames(28) - frames(20))):
            entries[name] = make_png((960, 680), (255, 30 + i * 16, 200))
        entries['fighter-render.log'] += ''.join(
            f'A07 canopy fit lod{lod} {name} max position error: 0.00005\n'
            for _ in range(8) for lod in (8, 13)
            for name in ('FighterWindshield', 'FighterCanopyFairing')).encode()
        entries['fighter-render.log'] += ''.join(
            f'A07 wing profile fit lod{lod} side{side} max position error: 0.00007\n'
            for _ in range(8) for lod in (6, 8, 13) for side in (-1, 1)).encode()
        self.write(entries)
        result = audit(self.archive, 28)
        self.assertEqual(result['images'], 95)
        self.assertEqual(len(result['controls']), 37)
        self.assertTrue(result['image_audit_pass'])
        for control, original in (
            ('a07-damage-d2-spaced-smoke.png', 'a07-damage-d2.png'),
        ):
            weak = entries.copy()
            with Image.open(io.BytesIO(entries[original])) as base:
                image = base.copy()
            ImageDraw.Draw(image).rectangle((0, 0, 3, 3), fill=(255, 255, 255))
            buf = io.BytesIO()
            image.save(buf, format='PNG')
            weak[control] = buf.getvalue()
            self.write(weak)
            result = audit(self.archive, 28)
            self.assertFalse(result['image_audit_pass'])
            self.assertEqual(result['weak_visual_controls'], [control])
            self.assertEqual(result['controls'][control]['native_sampled_pixels'], 4)

    def test_missing_or_duplicate(self):
        for mutation in ('missing', 'duplicate'):
            with self.subTest(mutation=mutation):
                entries = self.entries.copy()
                name = 'a07-top-no-aft-spine.png'
                if mutation == 'missing':
                    del entries[name]
                else:
                    entries['extra/' + name] = entries[name]
                self.write(entries)
                with self.assertRaises(ValueError):
                    read_archive(self.archive, 20)

    def test_bad_hash(self):
        self.write(self.entries)
        with self.assertRaisesRegex(ValueError, 'SHA256'):
            read_archive(self.archive, 20, '0' * 64)

    def test_identical_control(self):
        entries = self.entries.copy()
        entries['a07-top-no-aft-spine.png'] = entries['a07-view-top.png']
        self.write(entries)
        with self.assertRaisesRegex(ValueError, 'no visible change'):
            audit(self.archive, 20)

    def test_corrupt_png(self):
        entries = self.entries.copy()
        entries['a07-top-no-aft-spine.png'] = b'broken'
        self.write(entries)
        with self.assertRaises(OSError):
            read_archive(self.archive, 20)


if __name__ == '__main__':
    unittest.main()
