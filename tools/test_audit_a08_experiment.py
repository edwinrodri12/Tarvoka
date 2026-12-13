"""Synthetic controls for the independent comparison; never native model evidence."""
import copy
import unittest
from PIL import Image
import audit_a08_experiment as audit


class CrossArchiveContract(unittest.TestCase):
    def setUp(self):
        receipt = {'source_commit': 'baseline', 'final': {'camera': 'fixed'}, 'bastion': {'camera': 'fixed'}}
        variants = {key: {'reference': str(key), 'production': {'lod': key[0]}} for key in audit.KEYS}
        images = {(tag, angle): Image.new('RGBA', (8, 8), (40, 80, 120, 255))
                  for tag in ('final', 'approved', 'bastion') for angle in audit.ANGLES}
        self.baseline = receipt, variants, images
        self.candidate = copy.deepcopy(self.baseline)
        self.candidate[0]['source_commit'] = 'candidate'
        for key in audit.KEYS:
            if key[0] == 13:
                self.candidate[1][key]['reference'] += '-hero-repair'

    def check_rejects(self, message):
        with self.assertRaisesRegex(ValueError, message):
            audit.compare(self.baseline, self.candidate)

    def test_reports_rgb_without_claiming_release(self):
        for tag in ('final', 'approved'):
            self.candidate[2][tag, 'right'].putpixel((2, 3), (41, 82, 124, 255))
        result = audit.compare(self.baseline, self.candidate)
        self.assertEqual(result['tactical_variants_exact'], 18)
        self.assertEqual(len(result['hero_variants_changed']), 9)
        self.assertEqual(result['cross_version_approved']['right'],
                         {'pixels': 1, 'alpha_pixels': 0, 'bbox': (2, 3, 3, 4), 'max_rgba_delta': [1, 2, 4, 0]})
        self.assertFalse(result['release_approved'])
        self.assertTrue(result['requires_visual_review'])

    def test_failed_raster_report_retains_all_angles(self):
        self.candidate[2]['final', 'right'].putpixel((2, 3), (41, 80, 120, 255))
        self.candidate[2]['bastion', 'top'].putpixel((1, 1), (41, 80, 120, 255))
        report = audit.compare(self.baseline, self.candidate, report_only=True)
        self.assertFalse(report['contract_passed'])
        self.assertFalse(report['release_approved'])
        self.assertEqual(report['checks'], {'strict_rgba': False, 'bastion_exact': False, 'approved_alpha_exact': True})
        for key in ('strict_candidate', 'cross_version_approved', 'bastion_control'):
            self.assertEqual(set(report[key]), set(audit.ANGLES))
        self.assertEqual(report['strict_candidate']['right']['pixels'], 1)
        self.assertEqual(report['bastion_control']['top']['pixels'], 1)

    def test_report_only_does_not_bypass_tactical_contract(self):
        self.candidate[1][8, 0]['reference'] = 'changed'
        with self.assertRaisesRegex(ValueError, 'tactical variant changed'):
            audit.compare(self.baseline, self.candidate, report_only=True)

    def test_rejects_tactical_change(self):
        self.candidate[1][6, -1]['reference'] = 'changed'
        self.check_rejects('tactical variant changed')

    def test_rejects_budget_change(self):
        self.candidate[1][13, 7]['production']['triangles'] = 42
        self.check_rejects('production evidence changed')

    def test_rejects_unchanged_hero(self):
        self.candidate[1][13, 7]['reference'] = self.baseline[1][13, 7]['reference']
        self.check_rejects('all nine hero variants')

    def test_rejects_same_commit(self):
        self.candidate[0]['source_commit'] = 'baseline'
        self.check_rejects('different commit')

    def test_rejects_camera_change(self):
        self.candidate[0]['final']['camera'] = 'changed'
        self.check_rejects('camera, framing')

    def test_rejects_strict_rgb_difference(self):
        self.candidate[2]['final', 'right'].putpixel((2, 3), (41, 80, 120, 255))
        self.check_rejects('strict RGBA mismatch')

    def test_rejects_strict_alpha_difference(self):
        self.candidate[2]['final', 'right'].putpixel((2, 3), (40, 80, 120, 254))
        self.check_rejects('strict RGBA mismatch')

    def test_rejects_reference_alpha_change(self):
        for tag in ('final', 'approved'):
            self.candidate[2][tag, 'right'].putpixel((2, 3), (40, 80, 120, 254))
        self.check_rejects('alpha changed')

    def test_rejects_bastion_change(self):
        self.candidate[2]['bastion', 'top'].putpixel((2, 3), (41, 80, 120, 255))
        self.check_rejects('Bastion control changed')


if __name__ == '__main__':
    unittest.main()
