"""Adversarial tests for the A08 archive auditor; generated fixtures are not render evidence."""
import hashlib
import io
import json
import tempfile
import unittest
import warnings
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

from PIL import Image, ImageDraw, ImageChops

from review_a08_live_evidence import PAIRS, audit


def fixture(stage):
    pairs = []
    for key, extra in PAIRS.items():
        pairs.extend(extra)
        if key == stage:
            break
    names = sorted({s for pair in pairs for s in pair})
    images, files, hashes = {}, {}, {}
    for i, name in enumerate(names):
        image = Image.new("RGB", (900, 650), (12, 16, 20))
        ImageDraw.Draw(image).rectangle((20 + i * 30, 40, 35 + i * 30, 65), fill=(250, 210, 110))
        out = io.BytesIO()
        image.save(out, format="PNG")
        files[name + ".png"] = out.getvalue()
        hashes[name + ".png"] = hashlib.sha256(out.getvalue()).hexdigest()
        images[name] = image
    counts = {a + " -> " + b: sum(ImageChops.difference(images[a], images[b]).convert("L").histogram()[9:])
              for a, b in pairs}
    files["evidence.json"] = json.dumps({"hashes": hashes, "pixel_differences": counts}).encode()
    return files


class AuditTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "proof.zip"

    def write(self, files, duplicate=None):
        with ZipFile(self.path, "w", ZIP_DEFLATED) as archive:
            for name, data in files.items():
                archive.writestr(name, data)
            if duplicate:
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore")
                    archive.writestr(duplicate, files[duplicate])

    def manifest(self, files, change):
        value = json.loads(files["evidence.json"])
        change(value)
        files["evidence.json"] = json.dumps(value).encode()

    def test_all_stages(self):
        for stage, expected in zip(PAIRS, [(12, 7), (14, 8), (18, 10), (20, 14), (22, 16)]):
            with self.subTest(stage=stage):
                self.write(fixture(stage))
                digest = hashlib.sha256(self.path.read_bytes()).hexdigest()
                report = audit(self.path, stage, digest)
                self.assertEqual((report["frames"], report["pairs"]), expected)
                self.assertEqual(report["archive_sha256"], digest)

    def test_reject_tampering(self):
        for mode in ("missing", "extra", "duplicate", "hash", "count", "identical", "json"):
            with self.subTest(mode=mode):
                files = fixture("full")
                duplicate = None
                if mode == "missing":
                    del files["flight-start.png"]
                elif mode == "extra":
                    files["../extra.png"] = b"x"
                elif mode == "duplicate":
                    duplicate = "flight-start.png"
                elif mode == "hash":
                    self.manifest(files, lambda m: m["hashes"].update({"flight-start.png": "0" * 64}))
                elif mode == "count":
                    self.manifest(files, lambda m: m["pixel_differences"].update({"flight-start -> flight-mid": 12345}))
                elif mode == "identical":
                    files["flight-mid.png"] = files["flight-start.png"]
                    self.manifest(files, lambda m: m["hashes"].update({"flight-mid.png": hashlib.sha256(files["flight-mid.png"]).hexdigest()}))
                else:
                    files["evidence.json"] = b'{"hashes":{},"hashes":{},"pixel_differences":{}}'
                self.write(files, duplicate)
                with self.assertRaises(ValueError):
                    audit(self.path, "full")

    def test_wrong_archive_digest(self):
        self.write(fixture("core"))
        with self.assertRaisesRegex(ValueError, "archive SHA256 mismatch"):
            audit(self.path, "core", "0" * 64)


if __name__ == "__main__":
    unittest.main()
