import copy
import io
import unittest

from PIL import Image
import review_logistic_native_evidence as audit


class EvidenceTest(unittest.TestCase):
    def setUp(self):
        frames = {f'other_{i}.png': str(i) for i in range(317)}
        frames.update({n: n for n in audit.LINEUPS | {'v17_infantry_logistic_kit_rear.png', 'v3_tactical_infantry_logistic_f0.png'}})
        states = {k: (1000, 50, 50, 30, 5, 1234) for k in audit.KEYS}
        self.old = (frames, states, {n: n for n in audit.LINEUPS}, {str(i): str(i) for i in range(17)})
        self.new = copy.deepcopy(self.old)
        self.new[0].update({n: 'new'+n for n in audit.PHASES | {'v17_infantry_logistic_kit_rear.png', 'v15_six_official_rear.png'}})
        for k, v in states.items():
            if k.startswith('infantry_logistic:') and k.endswith(':13'):
                self.new[1][k] = tuple(x+y for x, y in zip(v, audit.DELTA))

    def check(self):
        return audit.compare(self.old, self.new)

    def test_valid(self):
        self.assertEqual(self.check()['equal_resource_values'], 952)

    def test_exact_grid_budget(self):
        # Independent combinatorial count: two triangulated faces + perimeter.
        def count(nx, ny):
            return 4*(nx-1)*(ny-1) + 4*(nx+ny-2)
        self.assertEqual((count(5,3), count(3,8)), (56,92))
        self.assertEqual(audit.DELTA, (count(5,3)+2*count(3,8)-36, 0, 0, 0, 0, 0))

    def test_reused_macro(self):
        self.new[0][next(iter(audit.PHASES))] = self.old[0]['other_0.png']
        with self.assertRaisesRegex(ValueError, 'reused'):
            self.check()

    def test_missing_history(self):
        self.new[0].pop('other_0.png')
        with self.assertRaisesRegex(ValueError, 'historical'):
            self.check()

    def test_other_unit(self):
        self.new[0]['other_0.png'] = 'different'
        with self.assertRaisesRegex(ValueError, 'non-target'):
            self.check()

    def test_tactical_frame(self):
        self.new[0]['v3_tactical_infantry_logistic_f0.png'] = 'different'
        with self.assertRaisesRegex(ValueError, 'non-target'):
            self.check()

    def test_bounded_raster_noise(self):
        self.new[0]['other_0.png'] = 'different'
        result = audit.compare(self.old, self.new, lambda _: (228, 38, 5939))
        self.assertEqual(result['raster_variation_totals'], [228, 38, 5939])
        self.assertFalse(result['native_geometry_approved'])

    def test_raster_noise_limit(self):
        self.new[0]['other_0.png'] = 'different'
        for metric in ((257, 0, 257), (40, 41, 400), (40, 0, 6401)):
            with self.assertRaisesRegex(ValueError, 'non-target'):
                audit.compare(self.old, self.new, lambda _: metric)

    def test_aggregate_raster_noise_limit(self):
        for i in range(28):
            self.new[0][f'other_{i}.png'] = 'different'
        with self.assertRaisesRegex(ValueError, 'aggregate'):
            audit.compare(self.old, self.new, lambda _: (256, 0, 256))

    def test_legacy_hero_target_is_not_v1_geometry(self):
        for frame in (self.old[3], self.new[3]):
            frame[audit.LEGACY_TARGET] = frame.pop('0')
        self.new[3][audit.LEGACY_TARGET] = 'new detailed logistic'
        self.check()

    def test_formation_mask(self):
        self.new[2]['v15_six_official_rear.png'] = 'different'
        with self.assertRaisesRegex(ValueError, 'outside'):
            self.check()

    def test_missing_visual_change(self):
        self.new[0]['v17_infantry_logistic_kit_rear.png'] = self.old[0]['v17_infantry_logistic_kit_rear.png']
        with self.assertRaisesRegex(ValueError, 'visible rear'):
            self.check()

    def test_wrong_triangle_delta(self):
        key = 'infantry_logistic:0:13'
        self.new[1][key] = (1192, 50, 50, 30, 5, 1234)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            self.check()

    def test_tactical_resource_delta(self):
        self.new[1]['infantry_logistic:0:8'] = (1192, 50, 50, 30, 5, 1234)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            self.check()

    def test_other_role_resource_delta(self):
        self.new[1]['infantry_medic:0:13'] = (1192, 50, 50, 30, 5, 1234)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            self.check()

    def test_legacy_changed(self):
        self.new[3]['0'] = 'different'
        with self.assertRaisesRegex(ValueError, 'V1'):
            self.check()


class CanteenEvidenceTest(unittest.TestCase):
    def setUp(self):
        frames = {f'other_{i}.png': str(i) for i in range(317)}
        frames.update({n: n for n in audit.LINEUPS | audit.PHASES | {'v17_infantry_logistic_kit_rear.png', 'v3_tactical_infantry_logistic_f0.png'}})
        states = {k: (1000, 50, 50, 30, 5, 1234) for k in audit.KEYS}
        self.old = (frames, states, {n: n for n in audit.LINEUPS}, {str(i): str(i) for i in range(17)})
        self.new = copy.deepcopy(self.old)
        self.new[0].update({n: 'new'+n for n in audit.V95_PHASES | {'v17_infantry_logistic_kit_rear.png', 'v15_six_official_rear.png', 'v94_logistic_pack_0.png'}})
        for k, v in states.items():
            if k.startswith('infantry_logistic:') and k.endswith(':13'):
                self.new[1][k] = tuple(x+y for x, y in zip(v, audit.V95_DELTA))

    def check(self):
        return audit.compare(self.old, self.new, revision='V95')

    def test_exact_budget(self):
        self.assertEqual(audit.V95_DELTA, (2*(2*16*18-2*12*(4+2)),0,0,0,0,0))
        self.assertEqual(self.check()['equal_resource_values'], 952)
        self.assertEqual(self.check()['logistic_lod13_triangle_delta'], 864)
        self.assertFalse(self.check()['art_approved'])

    def test_reused_macro(self):
        self.new[0][next(iter(audit.V95_PHASES))] = self.old[0]['other_0.png']
        with self.assertRaisesRegex(ValueError, 'reused'):
            self.check()

    def test_no_actual_change_in_v94_macros(self):
        self.new[0]['v94_logistic_pack_0.png'] = self.old[0]['v94_logistic_pack_0.png']
        with self.assertRaisesRegex(ValueError, 'V94 macro canteen'):
            self.check()

    def test_wrong_triangle_delta(self):
        self.new[1]['infantry_logistic:0:13'] = (1204,50,50,30,5,1234)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            self.check()

    def test_new_material(self):
        self.new[1]['infantry_logistic:0:13'] = (1864,50,50,31,5,1234)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            self.check()

    def test_new_texture(self):
        self.new[1]['infantry_logistic:0:13'] = (1864,50,50,30,6,1234)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            self.check()

    def test_tactical_model(self):
        self.new[1]['infantry_logistic:0:8'] = (1864,50,50,30,5,1234)
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            self.check()

    def test_tactical_frame(self):
        self.new[0]['v3_tactical_infantry_logistic_f0.png'] = 'different'
        with self.assertRaisesRegex(ValueError, 'non-target'):
            self.check()

    def test_formation_mask(self):
        self.new[2]['v15_six_official_rear.png'] = 'different'
        with self.assertRaisesRegex(ValueError, 'outside'):
            self.check()

    def test_lower_mask_scope(self):
        im = Image.new('RGB', (840,700), (32,46,56))
        def receipt():
            out = io.BytesIO()
            im.save(out, format='PNG')
            return audit.image_receipt(out.getvalue(), (840,700), True, audit.V95_MASK)
        original = receipt()
        im.putpixel((462,371), (1,2,3))
        self.assertEqual(original[1],receipt()[1])
        im.putpixel((482,285), (1,2,3))
        self.assertNotEqual(original[1],receipt()[1])


class PixelTest(unittest.TestCase):
    def receipt(self, image, level=6):
        buffer = io.BytesIO()
        image.save(buffer, format='PNG', compress_level=level)
        return audit.image_receipt(buffer.getvalue(), (840, 700), True)

    def test_mask_and_recompression(self):
        im = Image.new('RGB', (840, 700), (32, 46, 56))
        original = self.receipt(im, 0)
        self.assertEqual(original, self.receipt(im, 9))
        im.putpixel((482, 330), (1, 2, 3))
        changed = self.receipt(im)
        self.assertNotEqual(original[0], changed[0])
        self.assertEqual(original[1], changed[1])
        im.putpixel((606, 330), (1, 2, 3))
        self.assertNotEqual(original[1], self.receipt(im)[1])

    def test_pixel_metrics(self):
        a = Image.new('RGB', (2, 2), (0, 0, 0))
        b = a.copy()
        b.putpixel((0, 0), (1, 4, 9))
        b.putpixel((1, 0), (8, 0, 1))
        def encode(im):
            out = io.BytesIO()
            im.save(out, format='PNG')
            return out.getvalue()
        self.assertEqual(audit.pixel_metrics(encode(a), encode(b)), (2, 1, 17))

    def test_transparent(self):
        im = Image.new('RGBA', (840, 700), (32, 46, 56, 255))
        im.putpixel((482, 330), (1, 2, 3, 0))
        with self.assertRaisesRegex(ValueError, 'transparent'):
            self.receipt(im)


if __name__ == '__main__':
    unittest.main()
