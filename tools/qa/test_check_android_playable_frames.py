"""Synthetic image checks, not Android renderer evidence."""
import base64
import hashlib
import io
from pathlib import Path
import tempfile
import unittest

from PIL import Image, ImageDraw
from check_android_playable_frames import QA_VIEWPORT, STAGES, await_surface, check_frames, inspect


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

    def test_actual_historical_resume_false_positive(self):
        # Lossless 80x45 sample of artifact 16451512128 resume.png, original
        # SHA-256 0916c28bfa887d6cc3900e096541d795068102391a3f3288dd326c0705b80105.
        # Only the sampled pixels used by the verifier, no player data.
        encoded = (
            "iVBORw0KGgoAAAANSUhEUgAAAFAAAAAtCAIAAAC2z3vlAAACnklEQVR42u2ZS2sTURSAz51HpjN5J2aKbUh8hCoU"
            "LJYuVOymK3ErBNz5P1z5T4Qu/AEihS6KD6haKBZaIdbW2EzSZpJJJzOTzCTzui4qoavSkhib9H6r4dwDcz4O98zl"
            "DoI+yc3D0vNz5j6Zvfny6YPHuele5OPP8qu362s/Sud93epr+P29n3oZGCJRnhPDguW4n/cPMeDFXDoV4qMCN8wa"
            "hipsOo7RsXmWKakGg1CAoY2ubdrO2Arv1Zqbper9jPji4SwA+Bh/K9V2ZXVshQvVxvr+YZALLOamMYZPe+X3u1JR"
            "0cZWGGN4s1GoGeaWVMMYb1eUC4yrURQGANvzVnaKKztF+E9QcMUgwkSYCJ9FJhG5nYoFObZ3tEIIIYQAYC4tAsDS"
            "3QwCQH+B3ipCozmlr0eDqbDwbH7G8TzH8yXVWMhObhSr9ZY1MxmfS6eiArd5IOcX7li227adR7emDo51ANiuKB92"
            "pdET3qs3K81WVWtrVjcucJJqSMd6Tow7nrdWKM1OJXcOFc/3tyv1AE3vK5qsm+2ubTmu0bFHssONlgUAZdXoRY60"
            "9pZU9zE+Hf/y6+jkoXIqc3yG1ontJWHAHb6XTtmup1ldIcDGeK7Y0MSw4Hg+zzJKy8omI62ubdouApiOh2u6OcHS"
            "esfOJCIHDZ1jaRqhmmEqLWtkhGXdvJGM8CwzwTIsTcV47lqI9zFkE+Gtcj3EBWgKJYN83bDUdicmcKbtMhTl+X4m"
            "EW6a3Uwy4vr+PxXu+2twkRuPAdD3jQc5eBDhMYO5bAVNRgSeZQFggqUL1eMr0eF0PMQHGJqirkSHZd2UdZPsYSJM"
            "hIe1hxsV+PpuePWqMhAIBAKBQCAQCAQCYfAM6besKIr5fP6MhOXlZU3TSD8Gzx9QQSAoMcHhLwAAAABJRU5ErkJg"
            "gg=="
        )
        raw = base64.b64decode(encoded, validate=True)
        self.assertEqual(hashlib.sha256(raw).hexdigest(),
                         "a19bfad2cef90ef1cb3e8ece57314be9133055f7f21efdc3acf867ccbba43d0e")
        with Image.open(io.BytesIO(raw)) as image:
            sample = image.convert("RGB")
        self.assertEqual(sample.size, (80, 45))
        self.assertEqual(len(sample.getcolors(3600)), 115)
        path = self.root / "actual-resume-sample.png"
        sample.resize((960, 540), Image.Resampling.NEAREST).save(path)
        with self.assertRaisesRegex(ValueError, "edges or mostly black"):
            inspect(path)

    def readiness(self, images, pids=None, timeout=20, expected_size=None):
        clock = [0.0]
        frames = iter(images)
        calls = iter(pids) if pids is not None else None

        def capture(path):
            next(frames).save(path)

        def pid():
            return next(calls) if calls is not None else "42"

        def sleep(seconds):
            clock[0] += seconds

        await_surface(self.root, "resume", "42", capture, pid,
                      sleep=sleep, monotonic=lambda: clock[0], timeout=timeout,
                      expected_size=expected_size)

    def test_waits_for_two_consecutive_full_frames(self):
        black = Image.new("RGB", (960, 540), "black")
        good = self.patterned()
        self.readiness([black, good, black, good, good])
        import json
        trace = json.loads((self.root / "resume-readiness.json").read_text())
        self.assertEqual(trace["status"], "PASS")
        self.assertEqual([r["status"] for r in trace["samples"]],
                         ["REJECT", "READY", "REJECT", "READY", "READY"])
        self.assertEqual(trace["samples"][-1]["elapsed_seconds"], 20)

    def test_permanent_black_times_out_without_accepted_frame(self):
        black = Image.new("RGB", (960, 540), "black")
        self.patterned().save(self.root / "resume.png")
        with self.assertRaisesRegex(ValueError, "within bound"):
            self.readiness([black] * 5)
        self.assertFalse((self.root / "resume.png").exists())
        self.assertTrue((self.root / "resume-attempt-05.png").exists())

    def test_pid_change_is_never_readiness(self):
        with self.assertRaisesRegex(ValueError, "Process changed during capture"):
            self.readiness([self.patterned()], ["42", "43"])
        self.assertFalse((self.root / "resume.png").exists())

    def test_size_change_resets_consecutive_count(self):
        self.readiness([self.patterned(), self.patterned((1280, 720)),
                        self.patterned((1280, 720))])
        import json
        trace = json.loads((self.root / "resume-readiness.json").read_text())
        self.assertEqual([r["consecutive"] for r in trace["samples"]], [1, 1, 2])

    def test_pinned_viewport_rejects_otherwise_ready_wrong_size(self):
        import json
        wrong = self.patterned()
        good = self.patterned(QA_VIEWPORT)
        self.readiness([wrong, good, wrong, good, good], expected_size=QA_VIEWPORT)
        rows = json.loads((self.root / "resume-readiness.json").read_text())["samples"]
        self.assertEqual([r["status"] for r in rows], ["REJECT", "READY", "REJECT", "READY", "READY"])
        self.assertIn("pinned QA viewport", rows[0]["reason"])
        self.assertEqual(rows[-1]["evidence"]["width"], QA_VIEWPORT[0])
        self.assertEqual(rows[-1]["evidence"]["height"], QA_VIEWPORT[1])

    def test_pinned_viewport_never_accepts_stable_wrong_size(self):
        with self.assertRaisesRegex(ValueError, "within bound"):
            self.readiness([self.patterned()] * 5, expected_size=QA_VIEWPORT)
        self.assertFalse((self.root / "resume.png").exists())
        for stage in STAGES:
            self.patterned().save(self.root / (stage + ".png"))
        with self.assertRaisesRegex(ValueError, "pinned QA viewport"):
            check_frames(self.root, QA_VIEWPORT)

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
