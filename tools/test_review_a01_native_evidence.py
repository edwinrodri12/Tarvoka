"""Synthetic archive tests; no claim of Godot rendering or visual quality."""
import io
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from PIL import Image
from review_a01_native_evidence import compare, load, WORKLOAD, EXPECTED_STATES


def png(size=(12, 8), color=(30, 50, 70)):
    out = io.BytesIO()
    Image.new('RGB', size, color).save(out, 'PNG')
    return out.getvalue()


def fixture(path, *, frames=None, tweak=None):
    states = [{'faction': f, 'lod': l, 'damage': d,
               'geometry': {'meshes': 45, 'triangles': 2824, 'materials': 32}}
              for f, l, d in sorted(EXPECTED_STATES)]
    data = {'states': states, 'fleet_d4': {'count': 12, 'meshes': 612, 'triangles': 38736}}
    if tweak:
        tweak(data)
    with ZipFile(path, 'w') as archive:
        archive.writestr(WORKLOAD, json.dumps(data))
        for name, image in (frames if frames is not None else {'a01-v1/base.png': png()}).items():
            archive.writestr(name, image)


class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.a = Path(self.temp.name) / 'a.zip'
        self.b = Path(self.temp.name) / 'b.zip'
        fixture(self.a)

    def test_identical(self):
        fixture(self.b)
        self.assertTrue(compare(self.a, self.b)['passed'])

    def test_addition_requires_explicit_allowance(self):
        fixture(self.b, frames={'a01-v1/base.png': png(), 'a01-v11/macro.png': png()})
        self.assertFalse(compare(self.a, self.b)['passed'])
        self.assertTrue(compare(self.a, self.b, ['a01-v11/macro.png'])['passed'])

    def test_missing_image(self):
        fixture(self.b, frames={})
        self.assertFalse(compare(self.a, self.b)['passed'])

    def test_different_dimensions(self):
        fixture(self.b, frames={'a01-v1/base.png': png((8, 8))})
        self.assertFalse(compare(self.a, self.b)['passed'])

    def test_geometry_change_rejected(self):
        fixture(self.b, tweak=lambda d: d['states'][0]['geometry'].update(triangles=2825))
        self.assertFalse(compare(self.a, self.b)['passed'])

    def test_exact_hero_only_delta(self):
        def relief(data):
            for row in data['states']:
                if row['lod'] == 13:
                    row['geometry']['triangles'] += 80
        fixture(self.b, tweak=relief)
        self.assertFalse(compare(self.a, self.b)['passed'])
        report = compare(self.a, self.b, hero_triangle_delta=80)
        self.assertTrue(report['passed'])
        self.assertEqual(report['equal_resource_states'], 40)
        self.assertEqual(report['expected_resource_states'], 80)
        self.assertFalse(compare(self.a, self.b, hero_triangle_delta=79)['passed'])

    def test_hero_allowance_rejects_other_changes(self):
        def relief(data):
            for row in data['states']:
                if row['lod'] == 13:
                    row['geometry']['triangles'] += 80
            data['states'][0]['geometry']['triangles'] += 1
            data['states'][-1]['geometry']['materials'] += 1
        fixture(self.b, tweak=relief)
        report = compare(self.a, self.b, hero_triangle_delta=80)
        self.assertFalse(report['passed'])
        self.assertEqual(len(report['resource_mismatches']), 2)

    def test_negative_delta_rejected(self):
        fixture(self.b)
        with self.assertRaises(ValueError):
            compare(self.a, self.b, hero_triangle_delta=-1)

    def test_duplicate_state_rejected(self):
        fixture(self.b, tweak=lambda d: d['states'].append(d['states'][0]))
        with self.assertRaises(ValueError):
            load(self.b)

    def test_pixel_delta(self):
        fixture(self.b, frames={'a01-v1/base.png': png(color=(38, 50, 70))})
        report = compare(self.a, self.b)
        self.assertTrue(report['passed'])
        self.assertEqual(report['views'][0]['pixels_changed_over_6_fraction'], 1.0)


if __name__ == '__main__':
    unittest.main()
