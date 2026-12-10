"""Negative controls for exact external radar support; tiny synthetic images."""
import unittest
from unittest.mock import patch
import review_m03_radar_full_pose as audit


class ExternalSupportContract(unittest.TestCase):
    def setUp(self):
        self.w, self.h = 6, 3
        self.r0, self.r1 = [0, 0, 1, 1], [5, 0, 1, 1]
        self.base = bytes([80, 80, 80]) * (self.w * self.h)
        self.p = patch.multiple(audit, WIDTH=self.w, HEIGHT=self.h)
        self.p.start()
        self.addCleanup(self.p.stop)

    def pixel(self, raw, x, y, rgb):
        b = bytearray(raw)
        i = (y * self.w + x) * 3
        b[i:i+3] = bytes(rgb)
        return bytes(b)

    def compare(self, old, new):
        return audit.support_comparison(self.base, old, self.base, new,
                                        self.r0, self.r1)

    def common(self):
        return self.pixel(self.base, 2, 1, (110, 80, 80))

    def test_union_allows_changes_in_either_region_only(self):
        old = self.pixel(self.common(), 0, 0, (110, 80, 80))
        new = self.pixel(self.common(), 5, 0, (110, 80, 80))
        x = self.compare(old, new)
        self.assertEqual(x['inside_xor'], 2)
        self.assertEqual(x['outside_xor'], 0)
        self.assertEqual(x['outside_signed_delta_over_3'], 0)
        self.assertEqual(x['outside_old_support'], 1)

    def test_reject_gap_between_disjoint_projections(self):
        old = self.common()
        new = self.pixel(old, 3, 0, (110, 80, 80))
        with self.assertRaisesRegex(ValueError, 'outside both radar'):
            self.compare(old, new)

    def test_reject_signed_delta_even_when_support_matches(self):
        old = self.common()
        new = self.pixel(old, 2, 1, (114, 80, 80))
        with self.assertRaisesRegex(ValueError, 'outside both radar'):
            self.compare(old, new)

    def test_signed_delta_boundary_is_strict(self):
        old = self.common()
        new = self.pixel(old, 2, 1, (113, 80, 80))
        self.assertEqual(self.compare(old, new)['outside_signed_delta_over_3'], 0)

    def test_threshold_support_boundary_must_not_move(self):
        old = self.pixel(self.common(), 3, 2, (83, 80, 80))
        new = self.pixel(old, 3, 2, (84, 80, 80))
        with self.assertRaisesRegex(ValueError, 'outside both radar'):
            self.compare(old, new)

    def test_reject_absent_external_action(self):
        old = self.pixel(self.base, 0, 0, (110, 80, 80))
        new = self.pixel(self.base, 5, 0, (110, 80, 80))
        with self.assertRaisesRegex(ValueError, 'missing contrast or action'):
            self.compare(old, new)

    def test_reject_wrong_buffer_size(self):
        with self.assertRaisesRegex(ValueError, 'full frame RGB size'):
            self.compare(self.common(), b'invalid')

    def test_reject_out_of_bounds_projection(self):
        self.r1 = [6, 0, 1, 1]
        with self.assertRaises(ValueError):
            self.compare(self.common(), self.common())


if __name__ == '__main__':
    unittest.main()
