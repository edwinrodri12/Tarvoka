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
        model = {"frames": dict.fromkeys(ANGLES, {}), "metrics": {
            "triangles": 6756, "visible_meshes": 128, "transparent_meshes": 0}}
        receipt = {"source_commit": SOURCE, "failures": 0, "final": model,
                   "approved": model, "variants": [
                       {"lod": lod, "faction": f, "production": {
                           "version": "1.11.0", "coating_active": lod == 13}}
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

    def test_reject_wrong_source(self):
        path = self.out / "receipt.json"
        r = json.loads(path.read_text())
        r["source_commit"] = "b" * 40
        path.write_text(json.dumps(r))
        self.assertNotEqual(self.run_audit().returncode, 0)
        self.assertFalse((self.out / "raster-diagnostics.json").exists())

if __name__ == "__main__":
    unittest.main(verbosity=2)
