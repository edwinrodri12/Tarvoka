import io
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from PIL import Image
from audit_guard_tactical_raster import audit, main, measure, BASE, EXTRA, REPLAY, SIZE

SHA = "a" * 40
BOX = [10, 10, 50, 50]


class AuditTests(unittest.TestCase):
    def make(self, *, restore=False, outside=False, extra=False, replay=False, mutation=None, duplicate=False, missing=None, failures=0, no_change=False, peer_receipt=False, diagnostics=False, public_change=False):
        a = Image.new("RGBA", SIZE, (5, 7, 9, 255))
        b = a.copy()
        if not no_change:
            b.paste((9, 7, 9, 255), (11, 11, 21, 21))
        if outside:
            b.putpixel((0, 0), (5, 7, 9, 254))
        c = a.copy()
        if restore:
            c.putpixel((15, 15), (5, 7, 9, 254))
        proof = {**measure(a, b, BOX), "actor_bbox": BOX, "width": 640, "height": 400, "exact_restore": not restore}
        r = {"source_commit": SHA, "failures": failures, "map": proof}
        images = dict(zip(BASE, (a, b, c)))
        if extra:
            d, e = b.copy(), c.copy()
            if replay:
                e.putpixel((16, 16), (5, 7, 9, 254))
            images.update(zip(EXTRA, (d, e)))
            proof.update(same_scene_exact=not replay, same_scene_body_exact=True, cross_build_restore_delta=measure(a, c, BOX))
        if diagnostics:
            proof["diagnostic_replay"] = {}
            proof["restored_structure"] = {"root_equal": True, "ground_equal": True, "node_differences": []}
            for key, (name, index) in REPLAY.items():
                reference = (a, b, c)[index]
                im = reference.copy()
                if public_change and key == "public_clear":
                    im.putpixel((0, 0), (5, 7, 9, 254))
                images[name] = im
                proof["diagnostic_replay"][key] = measure(reference, im, BOX)
        if mutation:
            mutation(r)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        path = Path(tmp.name) / "proof.zip"
        with ZipFile(path, "w") as z:
            z.writestr("qa/receipt.json", json.dumps(r))
            if peer_receipt:
                z.writestr("body/receipt.json", "{}")
            for name, im in images.items():
                if name == missing:
                    continue
                buf = io.BytesIO(); im.save(buf, format="PNG")
                z.writestr("qa/" + name, buf.getvalue())
                if duplicate and name == BASE[0]:
                    z.writestr("other/" + name, buf.getvalue())
        return path

    def test_exact(self):
        self.assertTrue(audit(self.make(), SHA)["passed"])

    def test_restore_pixel_alpha(self):
        r = audit(self.make(restore=True, failures=1), SHA)
        self.assertFalse(r["passed"])
        self.assertEqual(r["cross_build_restore"]["changed_pixels"], 1)

    def test_outside_alpha(self):
        r = audit(self.make(outside=True), SHA)
        self.assertFalse(r["passed"])
        self.assertEqual(r["activation"]["outside_actor"], 1)

    def test_same_scene_pass(self):
        self.assertTrue(audit(self.make(extra=True), SHA)["passed"])

    def test_same_scene_failure(self):
        self.assertFalse(audit(self.make(extra=True, replay=True), SHA)["passed"])

    def test_cross_build_failure_same_scene_success(self):
        r = audit(self.make(extra=True, restore=True), SHA)
        self.assertFalse(r["passed"])
        self.assertEqual(r["same_scene_replay"]["restored"]["changed_pixels"], 0)

    def test_native_failures(self):
        self.assertFalse(audit(self.make(failures=1), SHA)["passed"])

    def test_wrong_source(self):
        with self.assertRaises(ValueError): audit(self.make(), "b" * 40)

    def test_receipt_lie(self):
        with self.assertRaises(ValueError): audit(self.make(restore=True, mutation=lambda r: r["map"].update(exact_restore=True)), SHA)

    def test_bad_bbox(self):
        with self.assertRaises(ValueError): audit(self.make(mutation=lambda r: r["map"].update(actor_bbox=[-1,0,30,30])), SHA)

    def test_duplicate_frame(self):
        with self.assertRaises(ValueError): audit(self.make(duplicate=True), SHA)

    def test_empty_activation(self):
        r = audit(self.make(no_change=True, mutation=lambda r: r["map"].update(changed_bbox=[640,400,0,0])), SHA)
        self.assertFalse(r["passed"])
        self.assertEqual(r["activation"]["changed_pixels"], 0)

    def test_peer_receipt(self):
        self.assertTrue(audit(self.make(peer_receipt=True), SHA)["passed"])

    def test_bad_zip(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "bad.zip"
            path.write_bytes(b"not a zip")
            self.assertEqual(main([str(path), "--source", SHA]), 2)

    def test_public_and_baseline_replays(self):
        r = audit(self.make(extra=True, diagnostics=True), SHA)
        self.assertTrue(r["passed"])
        self.assertEqual(len(r["frame_sha256"]), 9)

    def test_public_cold_replay_failure(self):
        r = audit(self.make(diagnostics=True, public_change=True), SHA)
        self.assertFalse(r["passed"])
        self.assertEqual(r["diagnostic_replay"]["public_clear"]["outside_actor"], 1)

    def test_diagnostic_claim_lie(self):
        with self.assertRaisesRegex(ValueError, "diagnostic public_clear"):
            audit(self.make(diagnostics=True, public_change=True, mutation=lambda r: r["map"]["diagnostic_replay"]["public_clear"].update(changed_pixels=0)), SHA)

    def test_missing_diagnostic_frame(self):
        with self.assertRaises(ValueError):
            audit(self.make(diagnostics=True, missing=REPLAY["baseline_return"][0]), SHA)

    def test_structural_mismatch_fails(self):
        r = audit(self.make(diagnostics=True, mutation=lambda r: r["map"]["restored_structure"].update(root_equal=False)), SHA)
        self.assertFalse(r["passed"])

    def test_missing_replay(self):
        with self.assertRaises(ValueError): audit(self.make(extra=True, missing=EXTRA[0]), SHA)


if __name__ == "__main__":
    unittest.main()
