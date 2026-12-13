import io
import unittest
from PIL import Image
import review_m07_v16_raster_delta as audit


class DeltaTests(unittest.TestCase):
    def pair(self):
        base = Image.new('RGB', (4, 3), (20, 40, 60))
        change = base.copy()
        change.putpixel((2, 1), (30, 40, 60))
        sources = {p: 'a' for p in audit.ART}
        old = {'states': {(0, 13): (1996, 6476)}, 'sources': sources,
               'images': {n: base for n in audit.NAMES}, 'commit': 'old', 'digest': 'oldzip'}
        new = {**old, 'images': dict(old['images']), 'sources': dict(sources), 'commit': 'new', 'digest': 'newzip'}
        return old, new, change

    def test_png_effective_opacity(self):
        rgb = Image.new('RGB', (1200, 900), (20, 40, 60))
        rgb.putpixel((2, 1), (30, 40, 60))
        rgba = rgb.convert('RGBA')
        for image, options in ((rgb, {}), (rgb, {'transparency': (1, 2, 3)}), (rgba, {})):
            out = io.BytesIO()
            image.save(out, format='PNG', **options)
            self.assertEqual(audit.decode_opaque_frame(out.getvalue(), 'opaque.png').tobytes(), rgb.tobytes())
        rgba.putpixel((2, 1), (30, 40, 60, 128))
        for image, options in ((rgb, {'transparency': (20, 40, 60)}), (rgba, {})):
            out = io.BytesIO()
            image.save(out, format='PNG', **options)
            with self.assertRaisesRegex(ValueError, 'nonopaque frame'):
                audit.decode_opaque_frame(out.getvalue(), 'transparent.png')

    def test_exact_control(self):
        old, new, _ = self.pair()
        r = audit.compare(old, new)
        self.assertTrue(r['baseline_exact'])
        self.assertFalse(r['candidate_changed'])
        self.assertEqual(r['interpretation'], 'unchanged art control')

    def test_material_pixel(self):
        old, new, change = self.pair()
        new['sources'][audit.SURFACE] = 'b'
        new['images']['candidate-0.png'] = change
        r = audit.compare(old, new)
        self.assertEqual(r['changed_art_sources'], [audit.SURFACE])
        self.assertEqual(r['interpretation'], 'comparable raster delta')
        d = r['candidate_deltas']['0']
        self.assertEqual((d['changed_pixels'], d['pixels_over_2'], d['pixels_over_8'], d['bounds']), (1, 1, 1, (2, 1, 3, 2)))
        self.assertAlmostEqual(d['mean_abs_rgb'], 10/36, places=6)

    def test_baseline_drift(self):
        old, new, change = self.pair()
        new['sources'][audit.SURFACE] = 'b'
        new['images']['baseline-0.png'] = change
        r = audit.compare(old, new)
        self.assertFalse(r['baseline_exact'])
        self.assertIn('baseline drift', r['interpretation'])

    def test_same_art_drift(self):
        old, new, change = self.pair()
        new['images']['candidate-0.png'] = change
        self.assertIn('same art, different raster', audit.compare(old, new)['interpretation'])

    def test_no_visible_material_change(self):
        old, new, _ = self.pair()
        new['sources'][audit.SURFACE] = 'b'
        self.assertIn('no visible raster delta', audit.compare(old, new)['interpretation'])

    def test_nonmaterial_and_budget_rejected(self):
        old, new, _ = self.pair()
        new['sources'][next(p for p in audit.ART if p != audit.SURFACE)] = 'b'
        with self.assertRaisesRegex(ValueError, 'non-material'):
            audit.compare(old, new)
        old, new, _ = self.pair()
        new['states'] = {(0, 13): (1996, 6477)}
        with self.assertRaisesRegex(ValueError, 'triangle counts'):
            audit.compare(old, new)


if __name__ == '__main__':
    unittest.main()
