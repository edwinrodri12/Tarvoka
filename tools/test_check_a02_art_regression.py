"""Deterministic tests of the strict scope gate; synthetic records, not renders."""
import unittest
from unittest.mock import patch

from check_a02_art_regression import audit, expected_frames


def fixture():
    states = {(f, l, d): {'instances': 27 if l == 8 else 37,
                         'triangles': 2436 if l == 8 else 5928,
                         'unique_meshes': 19, 'unique_materials': 9}
              for f in range(8) for l in (8, 13) for d in range(5)}
    frames = {name: {'sha256': 'a' * 64} for name in expected_frames()}
    return 'synthetic', states, frames, {}


def compare(a, b, allow=(), require=(), delta=0):
    with patch('check_a02_art_regression.load', side_effect=[a, b]):
        return audit(None, None, list(allow), list(require), delta)


class ScopeGateTests(unittest.TestCase):
    def test_exact_control(self):
        self.assertTrue(compare(fixture(), fixture())['passed'])

    def test_changed_frame_must_be_authorized(self):
        a, b = fixture(), fixture()
        name = 'a02-v14-wreck-1.png'
        b[2][name]['sha256'] = 'b' * 64
        self.assertFalse(compare(a, b)['passed'])
        self.assertTrue(compare(a, b, [name], [name])['passed'])

    def test_required_change_missing(self):
        name = 'a02-v19-macro-crown.png'
        self.assertFalse(compare(fixture(), fixture(), [name], [name])['passed'])

    def test_missing_frame_rejected(self):
        a, b = fixture(), fixture()
        del b[2]['a02-f0-lod8.png']
        self.assertFalse(compare(a, b)['passed'])

    def test_exact_hero_delta(self):
        a, b = fixture(), fixture()
        for key, row in b[1].items():
            if key[1] == 13:
                row['triangles'] += 240
        self.assertFalse(compare(a, b)['passed'])
        report = compare(a, b, delta=240)
        self.assertTrue(report['passed'])
        self.assertEqual(report['expected_resource_states'], 80)
        b[1][(0, 8, 0)]['triangles'] += 1
        self.assertFalse(compare(a, b, delta=240)['passed'])
        b[1][(0, 8, 0)]['triangles'] -= 1
        b[1][(0, 13, 0)]['unique_materials'] += 1
        self.assertFalse(compare(a, b, delta=240)['passed'])

    def test_invalid_allow_pattern(self):
        self.assertFalse(compare(fixture(), fixture(), ['typo*.png'])['passed'])

    def test_negative_delta_rejected(self):
        with self.assertRaises(ValueError):
            compare(fixture(), fixture(), delta=-1)


if __name__ == '__main__':
    unittest.main()
