import io
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from PIL import Image
from audit_guard_tactical_raster import audit, main, measure, BASE, EXTRA, REPLAY, FIRST, SIZE

SHA = "a" * 40
BOX = [10, 10, 50, 50]


class AuditTests(unittest.TestCase):
    def make(self, *, restore=False, outside=False, extra=False, replay=False, mutation=None, duplicate=False, missing=None, failures=0, no_change=False, peer_receipt=False, diagnostics=False, public_change=False, first=False, first_restore=False, first_outside=False, peer_change=False, depth=False):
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
        if depth:
            proof["depth_clip"] = {"near": .05, "far": 72.0, "default_far": 4000.0, "board_dims": [10, 12]}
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
        if first:
            active, returned, peer = b.copy(), a.copy(), a.copy()
            if first_restore:
                returned.putpixel((15, 15), (5, 7, 9, 254))
            if first_outside:
                active.putpixel((0, 0), (5, 7, 9, 254))
            if peer_change:
                peer.putpixel((15, 15), (5, 7, 9, 254))
            images.update(zip(FIRST, (active, returned, peer)))
            proof["initial_transaction"] = {"activation": measure(a, active, BOX), "restoration": measure(a, returned, BOX), "unmodified_peer": measure(a, peer, BOX), "same_resources": True, "root_equal": True, "banks_released": True, "exact_restore": not first_restore}
            proof["ray_samples"] = []
            if restore:
                proof["ray_samples"].append({"pixel": [15, 15], "baseline_rgba": list(a.getpixel((15, 15))), "restored_rgba": list(c.getpixel((15, 15))), "baseline_hits": [], "restored_hits": []})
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

    def test_initial_transaction_exact(self):
        r = audit(self.make(first=True), SHA)
        self.assertTrue(r["passed"])
        self.assertTrue(r["initial_transaction_passed"])
        self.assertEqual(len(r["frame_sha256"]), 6)

    def test_initial_transaction_does_not_waive_cross_build(self):
        r = audit(self.make(first=True, restore=True), SHA)
        self.assertFalse(r["passed"])
        self.assertTrue(r["initial_transaction_passed"])
        self.assertEqual(r["ray_samples"][0]["pixel"], [15, 15])

    def test_initial_restore_failure(self):
        r = audit(self.make(first=True, first_restore=True), SHA)
        self.assertFalse(r["passed"])
        self.assertFalse(r["initial_transaction_passed"])

    def test_initial_outside_failure(self):
        r = audit(self.make(first=True, first_outside=True), SHA)
        self.assertFalse(r["passed"])
        self.assertEqual(r["initial_transaction"]["activation"]["outside_actor"], 1)

    def test_initial_missing_frame(self):
        with self.assertRaises(ValueError):
            audit(self.make(first=True, missing=FIRST[2]), SHA)

    def test_initial_ray_lie(self):
        with self.assertRaisesRegex(ValueError, "ray pixel receipt mismatch"):
            audit(self.make(first=True, restore=True, mutation=lambda r: r["map"]["ray_samples"][0].update(pixel=[16, 16])), SHA)

    def test_depth_clip_exact(self):
        r = audit(self.make(first=True, depth=True), SHA, require_depth_clip=True)
        self.assertTrue(r["passed"])
        self.assertTrue(r["depth_peer_exact"])
        self.assertEqual(r["depth_clip"]["far"], 72.0)

    def test_depth_peer_drift_blocks_candidate(self):
        r = audit(self.make(first=True, depth=True, peer_change=True), SHA)
        self.assertTrue(r["initial_transaction_passed"])
        self.assertFalse(r["depth_peer_exact"])
        self.assertFalse(r["passed"])

    def test_historical_peer_drift_remains_diagnostic(self):
        r = audit(self.make(first=True, peer_change=True), SHA)
        self.assertTrue(r["passed"])
        self.assertIsNone(r["depth_peer_exact"])
        self.assertEqual(r["initial_transaction"]["unmodified_peer"]["changed_pixels"], 1)

    def test_depth_clip_required(self):
        with self.assertRaisesRegex(ValueError, "missing depth clip"):
            audit(self.make(first=True), SHA, require_depth_clip=True)

    def test_depth_clip_requires_peer(self):
        with self.assertRaisesRegex(ValueError, "requires independent peer"):
            audit(self.make(depth=True), SHA)

    def test_invalid_depth_values(self):
        for field, value in [("near", True), ("far", float("nan")), ("far", 4000.0), ("far", 31.0), ("near", 80.0), ("board_dims", [0, 12]), ("board_dims", [True, 12])]:
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                audit(self.make(first=True, depth=True, mutation=lambda r: r["map"]["depth_clip"].update({field: value})), SHA)

    def test_null_depth_clip_rejected(self):
        with self.assertRaisesRegex(ValueError, "invalid depth clip receipt"):
            audit(self.make(first=True, mutation=lambda r: r["map"].update(depth_clip=None)), SHA)

    def test_missing_replay(self):
        with self.assertRaises(ValueError): audit(self.make(extra=True, missing=EXTRA[0]), SHA)


if __name__ == "__main__":
    unittest.main()
