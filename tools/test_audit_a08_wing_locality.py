import unittest
from PIL import Image, ImageDraw
from audit_a08_wing_locality import audit_pair


class LocalityTests(unittest.TestCase):
    def setUp(self):
        self.a = Image.new('RGB', (64, 64), (40, 50, 60))
        self.b = self.a.copy()
        self.m = Image.new('RGB', self.a.size)
        ImageDraw.Draw(self.m).rectangle((16, 16, 25, 25), fill='white')
        self.b.putpixel((20, 20), (130, 140, 150))

    def test_valid(self):
        r = audit_pair(self.a, self.b, self.m, self.m)
        self.assertEqual((r['inside_gt6'], r['outside_gt6']), (1, 0))

    def test_edge_sampling(self):
        self.b.putpixel((14, 20), (130, 140, 150))
        self.assertEqual(audit_pair(self.a, self.b, self.m, self.m)['outside_gt6'], 0)

    def test_rogue_change(self):
        self.b.putpixel((13, 20), (48, 50, 60))
        with self.assertRaisesRegex(ValueError, 'beyond visible fittings'):
            audit_pair(self.a, self.b, self.m, self.m)

    def test_geometry_moved(self):
        n = self.m.copy()
        n.putpixel((26, 25), (255, 255, 255))
        with self.assertRaisesRegex(ValueError, 'geometry mask changed'):
            audit_pair(self.a, self.b, self.m, n)

    def test_empty_mask(self):
        n = Image.new('RGB', self.a.size)
        with self.assertRaisesRegex(ValueError, 'invalid fitting coverage'):
            audit_pair(self.a, self.b, n, n)

    def test_missing_visible_detail(self):
        with self.assertRaisesRegex(ValueError, 'no visible changes'):
            audit_pair(self.a, self.a, self.m, self.m)

    def test_effect_view_diagnostic(self):
        self.b.putpixel((40, 40), (100, 100, 100))
        r = audit_pair(self.a, self.b, self.m, self.m, enforce=False)
        self.assertEqual(r['outside_gt18'], 1)


if __name__ == '__main__':
    unittest.main()
