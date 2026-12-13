"""Synthetic contract checks; real artifact replay is a separate gate."""
from pathlib import Path
import tempfile
import unittest

from PIL import Image
from check_android_menu_identity import TEMPLATES, VIEWPORT, check, unpack_mask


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

    def test_missing_each_marker(self):
        for target, markers in TEMPLATES.items():
            for name, box, *_ in markers:
                image = self.render(target)
                image.paste((10, 20, 32), box)
                with self.subTest(target=target, missing=name), self.assertRaises(ValueError):
                    check(self.save(image), target)

    def test_old_four_tab_settings_is_rejected(self):
        image = self.render('settings')
        _, current, *_ = TEMPLATES['settings'][1]
        old_label = image.crop(current)
        image.paste((10, 20, 32), current)
        image.paste(old_label, (229, 128, 354, 153))
        image.paste((10, 20, 32), TEMPLATES['settings'][2][1])
        with self.assertRaises(ValueError):
            check(self.save(image), 'settings')


if __name__ == '__main__':
    unittest.main(verbosity=2)
