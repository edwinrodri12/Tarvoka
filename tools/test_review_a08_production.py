"""Exercise the real A08 release raster auditor with deterministic PNG fixtures."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from PIL import Image

AUDITOR = Path(__file__).with_name("review_a08_production.py").resolve()
ANGLES = ("front", "rear", "left", "right", "top", "bottom", "three_quarter")
SOURCE = "a" * 40

class RasterContract(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.out = self.root / "build/qa/a08-production"
        self.out.mkdir(parents=True)
        model = {"frames": {a: {"near": 0.5, "far": 24.0} for a in ANGLES}, "metrics": {
            "triangles": 6756, "visible_meshes": 128, "transparent_meshes": 0}}
        receipt = {"source_commit": SOURCE, "failures": 0, "final": model,
                   "approved": model, "bastion": model, "variants": [
                       {"lod": lod, "faction": f, "production": {
                           "version": "1.11.0", "coating_active": lod == 13,
                           "proof": {"bay_end_clearance": {"scale_z": 0.995, "paths": ["Airframe/Bay/Door_-1/DoorShell", "Airframe/Bay/Door_1/DoorShell"]}} if lod == 13 else {}}}
                       for lod in (6, 8, 13) for f in range(-1, 8)]}
        (self.out / "receipt.json").write_text(json.dumps(receipt))
        image = Image.new("RGBA", (16, 16))
        image.putdata([(i, 255-i, i//2, 255) for i in range(256)])
        for angle in ANGLES:
            for tag in ("final", "approved", "bastion"):
                image.save(self.out / f"{tag}_{angle}.png")

    def run_audit(self):
        return subprocess.run([sys.executable, str(AUDITOR)], cwd=self.root,
                              env={**os.environ, "TARVOKA_QA_SOURCE": SOURCE},
                              capture_output=True, text=True, check=False)

    def change(self, angle, xy, rgba):
        path = self.out / f"approved_{angle}.png"
        with Image.open(path) as im:
            image = im.copy()
        image.putpixel(xy, rgba)
        image.save(path)

    def diagnostics(self):
        return json.loads((self.out / "raster-diagnostics.json").read_text())

    def test_exact(self):
        result = self.run_audit()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.diagnostics()["total_different_pixels"], 0)
        self.assertEqual(len(json.loads((self.out / "raster.json").read_text())), 7)

    def test_rgb_and_alpha_failure_reports_all_angles(self):
        self.change("front", (0, 0), (1, 255, 0, 255))
        self.change("rear", (0, 0), (0, 255, 0, 254))
        self.change("rear", (1, 1), (17, 238, 9, 255))
        result = self.run_audit()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Strict RGBA gate", result.stderr)
        self.assertFalse((self.out / "raster.json").exists())
        d = self.diagnostics()
        self.assertEqual(d["total_different_pixels"], 3)
        self.assertEqual(len(d["exact_frames"]), 5)
        self.assertEqual(d["different_frames"]["front"]["max_rgba_delta"], [1,0,0,0])
        rear = d["different_frames"]["rear"]
        self.assertEqual(rear["alpha_pixels"], 1)
        self.assertEqual(rear["bbox_inclusive"], [0,0,1,1])
        self.assertEqual(rear["samples"][0]["xy"], [0,0])
        self.assertEqual(rear["samples"][1]["approved"], [17,238,9,255])
        self.assertNotEqual(rear["final_sha256"], rear["approved_sha256"])

    def known_sample(self):
        image = Image.new("RGBA", (966, 720), (40, 80, 120, 255))
        for x in range(40):
            image.putpixel((x, 0), (x, 80, 120, 255))
        image.putpixel((506, 362), (107, 124, 139, 255))
        for tag in ("final", "approved", "bastion"):
            image.save(self.out / f"{tag}_right.png")
        self.change("right", (506, 362), (75, 88, 99, 255))

    def test_only_documented_opaque_sample_accepted(self):
        self.known_sample()
        result = self.run_audit()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("one documented opaque pixel exception", result.stdout)
        self.assertEqual(self.diagnostics()["total_different_pixels"], 1)
        r = json.loads((self.out / "raster.json").read_text())
        self.assertEqual(len(r), 7)
        self.assertIn("accepted_known_raster_sample", r["right"])
        self.assertNotIn("exact_rgba", r["right"])

    def test_known_sample_does_not_allow_other_changes(self):
        for angle, xy, rgba in [("right", (506,362), (75,88,99,254)),
                                ("right", (506,362), (76,88,99,255)),
                                ("right", (505,362), (1,2,3,255)),
                                ("front", (0,0), (1,2,3,255))]:
            with self.subTest(angle=angle, xy=xy, rgba=rgba):
                self.known_sample()
                self.change(angle, xy, rgba)
                result = self.run_audit()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Strict RGBA gate", result.stderr)
                self.assertFalse((self.out / "raster.json").exists())

    def test_reject_wrong_clip_and_missing_clearance(self):
        path = self.out / "receipt.json"
        r = json.loads(path.read_text())
        r["bastion"]["frames"]["front"]["far"] = 100.0
        path.write_text(json.dumps(r))
        self.assertNotEqual(self.run_audit().returncode, 0)
        r["bastion"]["frames"]["front"]["far"] = 24.0
        r["variants"][-1]["production"]["proof"] = {}
        path.write_text(json.dumps(r))
        self.assertNotEqual(self.run_audit().returncode, 0)

    def test_reject_wrong_source(self):
        path = self.out / "receipt.json"
        r = json.loads(path.read_text())
        r["source_commit"] = "b" * 40
        path.write_text(json.dumps(r))
        self.assertNotEqual(self.run_audit().returncode, 0)
        self.assertFalse((self.out / "raster-diagnostics.json").exists())

if __name__ == "__main__":
    unittest.main(verbosity=2)
