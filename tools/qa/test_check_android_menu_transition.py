from pathlib import Path
import tempfile
import unittest

from PIL import Image, ImageDraw
from check_android_menu_transition import difference_fraction, wait_view
from check_android_playable_frames import QA_VIEWPORT


class TransitionFixtures(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.home = self.pattern(False)
        self.settings = self.pattern(True)
        self.reference = self.root / "home.png"
        self.home.save(self.reference)

    def pattern(self, variant):
        im = Image.new("RGB", (960, 540), (12, 24, 38))
        draw = ImageDraw.Draw(im)
        for y in range(0, 540, 16):
            for x in range(0, 960, 24):
                shade = 50 + (x * 7 + y * 3) % 140
                color = (shade, 25, 200) if variant else (25, shade, 45)
                draw.rectangle((x, y, x + 19, y + 13), fill=color)
        return im

    def run_view(self, target, frames, pids=None, expected_size=None):
        seq = iter(frames)
        clock = [0.0]
        pid_seq = iter(pids) if pids else None
        def capture(path):
            next(seq).save(path)
        def sleep(seconds):
            clock[0] += seconds
        wait_view(self.root, target, self.reference, "42", capture,
                  lambda: next(pid_seq) if pid_seq else "42", sleep=sleep,
                  monotonic=lambda: clock[0], timeout=12, expected_size=expected_size)

    def test_changed_screen_requires_two_frames(self):
        self.run_view("settings", [self.home, self.settings, self.home, self.settings, self.settings])
        self.assertTrue((self.root / "settings.png").exists())

    def test_return_to_initial_menu(self):
        self.run_view("return", [self.settings, self.home, self.home])
        self.assertEqual(difference_fraction(self.reference, self.root / "return.png"), 0)

    def test_unresponsive_menu_fails(self):
        with self.assertRaisesRegex(ValueError, "did not render"):
            self.run_view("settings", [self.home] * 5)
        self.assertFalse((self.root / "settings.png").exists())

    def test_blank_frame_not_navigation(self):
        with self.assertRaisesRegex(ValueError, "did not render"):
            self.run_view("settings", [Image.new("RGB", (960, 540), "black")] * 5)

    def test_process_restart_rejected(self):
        with self.assertRaisesRegex(ValueError, "Process changed"):
            self.run_view("settings", [self.settings], ["42", "43"])

    def test_wrong_size_rejected(self):
        with self.assertRaisesRegex(ValueError, "did not render"):
            self.run_view("return", [self.home.resize((1280, 720))] * 5)

    def test_pinned_reference_is_required(self):
        with self.assertRaisesRegex(ValueError, "pinned QA viewport"):
            self.run_view("settings", [], expected_size=QA_VIEWPORT)
        self.assertFalse((self.root / "settings.png").exists())

    def test_pinned_navigation_rejects_wrong_capture_and_recovers(self):
        import json
        self.home.resize(QA_VIEWPORT).save(self.reference)
        good = self.settings.resize(QA_VIEWPORT)
        self.run_view("settings", [self.settings, good, good], expected_size=QA_VIEWPORT)
        rows = json.loads((self.root / "settings-trace.json").read_text())["samples"]
        self.assertEqual([r["status"] for r in rows], ["REJECT", "MATCH", "MATCH"])
        self.assertIn("pinned QA viewport", rows[0]["reason"])

    def test_return_cannot_remain_in_settings(self):
        with self.assertRaisesRegex(ValueError, "did not render"):
            self.run_view("return", [self.settings] * 5)


if __name__ == "__main__":
    unittest.main(verbosity=2)
