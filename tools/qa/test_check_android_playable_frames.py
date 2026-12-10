"""Synthetic image checks, not Android renderer evidence."""
from pathlib import Path
import tempfile
import unittest

from PIL import Image, ImageDraw
from check_android_playable_frames import STAGES, check_frames, inspect


class FrameFixtures(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def patterned(self, size=(960, 540)):
        image = Image.new("RGB", size, (12, 20, 28))
        draw = ImageDraw.Draw(image)
        for y in range(0, size[1], 16):
            for x in range(0, size[0], 24):
                shade = 25 + ((x * 7 + y * 3) % 160)
                draw.rectangle((x, y, x + 14, y + 11), fill=(shade, shade // 2, 180 - shade // 2))
        return image

    def test_three_valid_frames(self):
        for stage in STAGES:
            self.patterned().save(self.root / (stage + ".png"))
        report = check_frames(self.root)
        self.assertEqual(report["status"], "PASS")
        self.assertEqual(set(report["frames"]), set(STAGES))
        self.assertFalse(report["physical_phone"])

    def test_blank_and_sparse(self):
        path = self.root / "blank.png"
        for image in (Image.new("RGB", (960, 540), "black"), Image.new("RGB", (960, 540), "white")):
            image.save(path)
            with self.assertRaises(ValueError):
                inspect(path)
        image = Image.new("RGB", (960, 540), "black")
        ImageDraw.Draw(image).rectangle((470, 260, 490, 280), fill="white")
        image.save(path)
        with self.assertRaises(ValueError):
            inspect(path)

    def test_centered_system_dialog_over_black(self):
        path = self.root / "system-dialog.png"
        image = Image.new("RGB", (960, 540), "black")
        # Center has enough detail to fool the old nonblank heuristic.
        image.paste(self.patterned().crop((260, 0, 700, 340)), (260, 0))
        image.save(path)
        with self.assertRaisesRegex(ValueError, "edges or mostly black"):
            inspect(path)

    def test_dark_edge_loss_despite_center_content(self):
        path = self.root / "missing-edges.png"
        image = self.patterned()
        draw = ImageDraw.Draw(image)
        draw.rectangle((0, 0, 239, 540), fill=(15, 20, 24))
        draw.rectangle((720, 0, 960, 540), fill=(15, 20, 24))
        image.save(path)
        with self.assertRaisesRegex(ValueError, "edges or mostly black"):
            inspect(path)

    def test_portrait_and_small(self):
        for size in ((540, 960), (320, 180)):
            path = self.root / "wrong.png"
            self.patterned(size).save(path)
            with self.assertRaisesRegex(ValueError, "landscape"):
                inspect(path)

    def test_missing_and_inconsistent_frames(self):
        self.patterned().save(self.root / "launch.png")
        with self.assertRaises(OSError):
            check_frames(self.root)
        self.patterned().save(self.root / "resume.png")
        self.patterned((1280, 720)).save(self.root / "relaunch.png")
        with self.assertRaisesRegex(ValueError, "viewport change"):
            check_frames(self.root)

    def test_wrong_format(self):
        path = self.root / "wrong.png"
        self.patterned().save(path, format="JPEG")
        with self.assertRaisesRegex(ValueError, "Expected PNG"):
            inspect(path)


if __name__ == "__main__":
    unittest.main(verbosity=2)
