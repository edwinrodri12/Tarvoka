"""Synthetic negative controls; no substitute for actual housing rasters."""
import copy
import unittest
from review_m03_service_housing_diagnosis import MODES, metrics, verify_case


class ServiceHousingContract(unittest.TestCase):
    def setUp(self):
        self.width, self.height = 5, 2
        self.left, self.right = [0, 0, 1, 1], [4, 0, 1, 1]
        base = bytes([80, 80, 80])*10
        def pixel(raw, x, value):
            data = bytearray(raw)
            data[3*x] = value
            return bytes(data)
        self.base = base
        self.pixel = pixel
        self.frames = dict(baseline=base, satin_pair=pixel(pixel(base, 0, 95), 4, 90),
                           uv_left=pixel(base, 0, 110), uv_right=pixel(base, 4, 120),
                           uv_pair=pixel(pixel(base, 0, 110), 4, 120),
                           baseline_restored=base)
        self.rows = {}
        for m, frame in self.frames.items():
            boxes = [self.left] if m == "uv_left" else [self.right] if m == "uv_right" else [self.left, self.right]
            stats, outside = metrics(base, frame, boxes, 5, 2)
            self.rows[m] = dict(left_region=self.left[:], right_region=self.right[:],
                                triangles_per_body=60, protected_parts=18, stats=stats,
                                outside_over_3=outside)

    def verify(self):
        return verify_case(self.rows, self.frames, self.width, self.height)

    def alter(self, mode, frame, boxes):
        self.frames[mode] = frame
        stats, outside = metrics(self.base, frame, boxes, 5, 2)
        self.rows[mode].update(stats=stats, outside_over_3=outside)

    def test_valid(self):
        self.assertEqual(self.verify()["uv_pair"]["over_3"], 2)

    def test_single_side_cannot_change_other_side(self):
        self.alter("uv_left", self.frames["uv_pair"], [self.left])
        with self.assertRaisesRegex(ValueError, "escaped"):
            self.verify()

    def test_gap_between_projected_boxes_is_not_permitted(self):
        self.alter("uv_pair", self.pixel(self.frames["uv_pair"], 2, 100),
                   [self.left, self.right])
        with self.assertRaisesRegex(ValueError, "escaped"):
            self.verify()

    def test_restore_even_one_level_must_be_exact(self):
        self.alter("baseline_restored", self.pixel(self.base, 0, 81),
                   [self.left, self.right])
        with self.assertRaisesRegex(ValueError, "not restored"):
            self.verify()

    def test_reject_invisible_pair(self):
        self.alter("uv_pair", self.base, [self.left, self.right])
        with self.assertRaisesRegex(ValueError, "not visible"):
            self.verify()

    def test_reject_forged_metrics(self):
        self.rows["uv_left"]["stats"]["over_3"] = 0
        with self.assertRaisesRegex(ValueError, "receipt mismatch"):
            self.verify()

    def test_reject_moved_projection_and_missing_part(self):
        original = copy.deepcopy(self.rows)
        self.rows["uv_left"]["left_region"] = [1, 0, 1, 1]
        with self.assertRaisesRegex(ValueError, "projection changed"):
            self.verify()
        self.rows = original
        self.rows["uv_left"]["protected_parts"] = 17
        with self.assertRaisesRegex(ValueError, "inventory"):
            self.verify()

    def test_reject_bad_rectangle_even_for_equal_pixels(self):
        with self.assertRaisesRegex(ValueError, "outside raster"):
            metrics(self.base, self.base, [[5, 0, 1, 1]], 5, 2)


if __name__ == "__main__":
    unittest.main()
