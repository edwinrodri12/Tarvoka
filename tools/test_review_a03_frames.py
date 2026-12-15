#!/usr/bin/env python3
"""Synthetic fixture tests; these are not native renders or art approval."""
import json
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageDraw

import review_a03_frames as review


class ReviewTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.root = Path(cls.temp.name)
        cls.source = cls.root / "native"
        cls.source.mkdir()
        tags = [tag for group in review.GROUPS.values() for tag in group]
        frames, hashes = {}, {}
        for i, tag in enumerate(tags):
            if tag in ("faction_restored", "idle_d0"):
                i = tags.index("faction_0")
            image = Image.new("RGBA", (960, 720), (32, 45, 58, 255))
            ImageDraw.Draw(image).rectangle((10+i, 12, 700, 500), fill=(i+25, 120, 50, 255))
            path = cls.source / (tag + ".png")
            image.save(path)
            frames[tag] = {"width": 960, "height": 720, "png_sha256": review.digest(path.read_bytes())}
            hashes[tag] = review.digest(image.tobytes())
        cls.receipt = {"source_commit": "a"*40, "revision": "synthetic", "failures": 0, "variants": 27, "frames": frames}
        cls.audit = {"source_commit": "a"*40, "status": "native_evidence_pass", "rgba_sha256": hashes}
        (cls.source / "receipt.json").write_text(json.dumps(cls.receipt))
        (cls.source / "audit.json").write_text(json.dumps(cls.audit))

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def test_report_and_sheets(self):
        output = self.root / "review"
        result = review.review(self.source, output)
        self.assertEqual(result["frame_count"], 28)
        self.assertEqual(len(result["comparisons"]), 10)
        self.assertFalse(result["artistic_approval"])
        self.assertFalse(result["android_runtime_tested"])
        self.assertTrue(result["comparisons"]["faction_0__faction_restored"]["identical"])
        self.assertEqual({p.stem for p in output.glob("*.png")}, set(review.GROUPS))
        self.assertEqual(json.loads((output / "review.json").read_text()), result)

    def test_png_tamper_rejected(self):
        path = self.source / "top.png"
        original = path.read_bytes()
        try:
            path.write_bytes(original + b"X")
            with self.assertRaisesRegex(ValueError, "PNG digest mismatch"):
                review.load_verified(self.source)
        finally:
            path.write_bytes(original)

    def test_missing_frame_rejected(self):
        path = self.source / "top.png"
        moved = path.with_suffix(".bak")
        path.rename(moved)
        try:
            with self.assertRaisesRegex(ValueError, "Incomplete or mismatched"):
                review.load_verified(self.source)
        finally:
            moved.rename(path)

    def test_wrong_commit_rejected(self):
        path = self.source / "audit.json"
        try:
            path.write_text(json.dumps(dict(self.audit, source_commit="b"*40)))
            with self.assertRaisesRegex(ValueError, "Incomplete or mismatched"):
                review.load_verified(self.source)
        finally:
            path.write_text(json.dumps(self.audit))

    def test_decoded_pixel_hash_rejected(self):
        path = self.source / "audit.json"
        corrupt = dict(self.audit, rgba_sha256=dict(self.audit["rgba_sha256"], top="0"*64))
        try:
            path.write_text(json.dumps(corrupt))
            with self.assertRaisesRegex(ValueError, "Decoded pixel digest mismatch"):
                review.load_verified(self.source)
        finally:
            path.write_text(json.dumps(self.audit))

    def test_alpha_only_difference_detected(self):
        a = Image.new("RGBA", (2, 2), (5, 10, 15, 255))
        b = a.copy()
        b.putpixel((0, 0), (5, 10, 15, 251))
        self.assertEqual(review.compare(a, b), {"changed_fraction": 0.25, "mean_max_channel_delta": 1.0, "identical": False})


if __name__ == "__main__":
    unittest.main()
