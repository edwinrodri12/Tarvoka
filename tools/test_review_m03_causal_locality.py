"""Strict causal locality regression cases; no image library dependency."""
import copy
import unittest

from review_m03_causal_locality import MODES, metrics, rectangle, verify_case


def pixel(data, x, y, rgb):
    result = bytearray(data)
    i = (y*3+x)*3
    result[i:i+3] = bytes(rgb)
    return bytes(result)


def fixture():
    base = bytes([50, 60, 70])*6
    uv = pixel(base, 1, 0, (80, 60, 70))
    old = pixel(base, 0, 1, (50, 80, 70))
    new = pixel(uv, 0, 1, (50, 80, 70))
    return dict(zip(MODES, (base, uv, base, new, old, new)))


def receipt(frames):
    row = {'faction': -1, 'angle': 0, 'region': [1, 0, 1, 1]}
    def m(a, b):
        return metrics(frames[a], frames[b], row['region'], 3, 2)
    row['full_delta'], row['outside_delta'], _ = m('baseline', 'candidate')
    row['forward_outside'] = m('baseline', 'baseline_uv')[1]
    row['reverse_outside'] = m('candidate', 'candidate_original')[1]
    row['restoration'] = m('baseline', 'baseline_restored')[0]
    row['candidate_restoration'] = m('candidate', 'candidate_restored')[0]
    row['old_finish_cross_instance_outside'] = m('baseline', 'candidate_original')[1]
    row['new_finish_cross_instance_outside'] = m('baseline_uv', 'candidate')[1]
    row['cross_instance_zero_outside'] = row['outside_delta']['over_3'] == 0
    return row


class CausalRasterContract(unittest.TestCase):
    def test_exact_signed_residual(self):
        f = fixture()
        row = receipt(f)
        self.assertEqual(row['full_delta'],
                         {'changed': 2, 'over_3': 2, 'max_delta': 30, 'exact': False})
        self.assertEqual(row['outside_delta'], {'changed': 1, 'over_3': 1, 'max_delta': 20})
        self.assertEqual(verify_case(row, f, 3, 2)['external_residuals'],
                         [{'x': 0, 'y': 1, 'rgb_delta': [0, 20, 0]}])

    def test_zero_external_differences(self):
        f = fixture()
        f['candidate_original'] = f['baseline']
        f['candidate'] = f['candidate_restored'] = f['baseline_uv']
        self.assertEqual(verify_case(receipt(f), f, 3, 2)['cross_instance_over_3'], 0)

    def test_reject_forged_receipt(self):
        f = fixture()
        row = receipt(f)
        row['full_delta']['over_3'] = 1
        with self.assertRaisesRegex(ValueError, 'pixel receipt differs'):
            verify_case(row, f, 3, 2)

    def test_reject_external_material_intervention(self):
        f = fixture()
        f['baseline_uv'] = pixel(f['baseline_uv'], 2, 0, (90, 60, 70))
        with self.assertRaisesRegex(ValueError, 'material changed pixels outside'):
            verify_case(receipt(f), f, 3, 2)

    def test_reject_same_count_different_signed_residual(self):
        f = fixture()
        # A two-level change is under the causal threshold, but alters
        # the signed cross-instance residual. Equal counts cannot pass.
        f['baseline_uv'] = pixel(f['baseline_uv'], 0, 1, (50, 62, 70))
        row = receipt(f)
        self.assertEqual(row['forward_outside']['over_3'], 0)
        self.assertEqual(row['new_finish_cross_instance_outside']['over_3'], 1)
        with self.assertRaisesRegex(ValueError, 'unexplained external'):
            verify_case(row, f, 3, 2)

    def test_reject_inexact_restoration_even_below_threshold(self):
        f = fixture()
        f['candidate_restored'] = pixel(f['candidate_restored'], 2, 1, (51, 60, 70))
        with self.assertRaisesRegex(ValueError, 'inexact restoration'):
            verify_case(receipt(f), f, 3, 2)

    def test_reject_invisible_intervention(self):
        f = fixture()
        f['baseline_uv'] = f['baseline']
        with self.assertRaisesRegex(ValueError, 'invisible intervention'):
            verify_case(receipt(f), f, 3, 2)

    def test_rectangle_and_buffer_contract(self):
        for region in ([0, 0, 0, 1], [-1, 0, 1, 1], [0, 0, 4, 2],
                       [True, 0, 1, 1], [0, 0, 1.0, 1]):
            with self.subTest(region=region), self.assertRaises(ValueError):
                rectangle(region, 3, 2)
        with self.assertRaisesRegex(ValueError, 'invalid RGB buffers'):
            metrics(b'123', b'456', [0, 0, 1, 1], 3, 2)


if __name__ == '__main__':
    unittest.main()
