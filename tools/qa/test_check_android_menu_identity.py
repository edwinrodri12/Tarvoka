"""Synthetic contract checks; real artifact replay is a separate gate."""
from pathlib import Path
import tempfile
import unittest

from PIL import Image
from check_android_menu_identity import TEMPLATES, VIEWPORT, audit, check, unpack_mask


class MenuIdentityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def render(self, target):
        image = Image.new('RGB', VIEWPORT, (10, 20, 32))
        for _, box, color, size, encoded in TEMPLATES[target]:
            mask = Image.new('L', size)
            for xy in unpack_mask(encoded, size):
                mask.putpixel(xy, 255)
            mask = mask.resize((box[2] - box[0], box[3] - box[1]), Image.Resampling.NEAREST)
            image.paste((235, 235, 235) if color == 'white' else (240, 195, 40), box, mask)
        return image

    def save(self, image):
        path = self.root / 'frame.png'
        image.save(path)
        return path

    def test_each_header(self):
        for target in TEMPLATES:
            with self.subTest(target=target):
                self.assertGreaterEqual(min(check(self.save(self.render(target)), target).values()), .82)

    def test_swapped_headers(self):
        for source, target in [('home', 'settings'), ('settings', 'home')]:
            with self.subTest(source=source), self.assertRaises(ValueError):
                check(self.save(self.render(source)), target)

    def test_blank_solid_and_wrong_viewport(self):
        for image in [Image.new('RGB', VIEWPORT, 'black'), Image.new('RGB', VIEWPORT, 'white'),
                      Image.new('RGB', VIEWPORT, (240, 195, 40)), self.render('home').resize((1140, 540))]:
            with self.assertRaises(ValueError):
                check(self.save(image), 'home')

    def test_missing_second_marker(self):
        for target in TEMPLATES:
            image = self.render(target)
            image.paste((10, 20, 32), TEMPLATES[target][1][1])
            with self.subTest(target=target), self.assertRaises(ValueError):
                check(self.save(image), target)

    def test_layouts_are_not_interchangeable(self):
        for source, target in [('settings', 'settings_audio_v1'),
                               ('settings_audio_v1', 'settings'),
                               ('home', 'settings_audio_v1'),
                               ('settings_audio_v1', 'home')]:
            with self.subTest(source=source, target=target), self.assertRaises(ValueError):
                check(self.save(self.render(source)), target)

    def test_all_audio_tabs_are_required(self):
        for name, box, *_ in TEMPLATES['settings_audio_v1']:
            image = self.render('settings_audio_v1')
            image.paste((10, 20, 32), box)
            with self.subTest(marker=name), self.assertRaises(ValueError):
                check(self.save(image), 'settings_audio_v1')

    def test_explicit_layout_and_legacy_default(self):
        for name in ('launch.png', 'relaunch.png'):
            self.render('home').save(self.root / name)
        for cycle in range(1, 4):
            folder = self.root / f'cycle-{cycle:02d}'
            folder.mkdir()
            for stage in ('resume', 'return'):
                self.render('home').save(folder / f'{stage}.png')
            self.render('settings_audio_v1').save(folder / 'settings.png')
        self.assertEqual(audit(self.root, 'audio-v1')['settings_layout'], 'audio-v1')
        with self.assertRaises(ValueError):
            audit(self.root)
        with self.assertRaises(ValueError):
            audit(self.root, 'auto')
        for cycle in range(1, 4):
            self.render('settings').save(self.root / f'cycle-{cycle:02d}' / 'settings.png')
        self.assertEqual(audit(self.root)['settings_layout'], 'legacy')
        with self.assertRaises(ValueError):
            audit(self.root, 'audio-v1')


if __name__ == '__main__':
    unittest.main(verbosity=2)
