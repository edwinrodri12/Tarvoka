"""Synthetic archive controls, not emulator runs."""
import io
import json
import tempfile
import unittest
import zipfile
from pathlib import Path
from PIL import Image
from analyze_android_resume_archive import classify, log_order, sha


class ResumeArchiveTests(unittest.TestCase):
    def png(self, black):
        image = Image.new("RGB", (2280, 1080), (0, 0, 0))
        if not black:
            image.putpixel((100, 100), (230, 155, 90))
        out = io.BytesIO(); image.save(out, format="PNG"); return out.getvalue()

    def log(self, late=False):
        first = b"V/Godot ( 123): OnResume: start\nV/Godot ( 123): OnPause: pause\n"
        error = b"W/GLThread( 123): eglSwapBuffers failed: EGL_BAD_SURFACE\n"
        resume = b"V/Godot ( 123): OnResume: return\n"
        return first + (resume + error if late else error + resume) + b"W/GLThread( 456): eglSwapBuffers failed: EGL_BAD_SURFACE\n"

    def fixture(self, path, black, mutate=None):
        stage = "battle-resumed"; raw = self.png(black)
        entries = {"launch-trace.json": json.dumps([{"pid": "123"}] * 2), "final-logcat.txt": self.log(black)}
        rows = []
        for i in (1, 2):
            name = f"{stage}-attempt-{i:02d}.png"; entries[name] = raw
            rows.append(dict(file=name, pid="123", status="REJECT" if black else "READY", evidence={"sha256": sha(raw)}))
        if not black: entries[stage + ".png"] = raw
        entries[stage + "-trace.json"] = json.dumps(rows)
        if mutate: mutate(entries)
        with zipfile.ZipFile(path, "w") as z:
            for n, data in entries.items(): z.writestr("android/" + n, data)

    def case(self, black, mutate=None, error=None):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "test.zip"; self.fixture(path, black, mutate)
            if error:
                with self.assertRaisesRegex(ValueError, error): classify(path)
            else: return classify(path)

    def test_black_after_resume(self):
        result = self.case(True)
        self.assertEqual(result["visual_outcome"], "all_black_rejected")
        self.assertEqual(result["black_samples"], 2)
        self.assertEqual(result["error_counts"], dict(before_pause=0, paused=0, after_resume=1))

    def test_accepted_before_resume(self):
        result = self.case(False)
        self.assertEqual(result["visual_outcome"], "accepted_resume")
        self.assertEqual(result["error_counts"], dict(before_pause=0, paused=1, after_resume=0))

    def test_wrong_pid(self):
        self.case(False, lambda e: e.update({"launch-trace.json": json.dumps([{"pid":"999"}] * 2)}), "PID differs")

    def test_wrong_hash(self):
        self.case(False, lambda e: e.update({"battle-resumed-attempt-02.png": self.png(True)}), "Accepted frame")

    def test_wrong_final(self):
        self.case(False, lambda e: e.update({"battle-resumed.png": self.png(True)}), "Final PNG")

    def test_extra_lifecycle_not_assumed(self):
        with self.assertRaisesRegex(ValueError, "exactly one"):
            log_order(self.log() + b"V/Godot ( 123): OnResume: extra\n", "123")


if __name__ == "__main__": unittest.main()
