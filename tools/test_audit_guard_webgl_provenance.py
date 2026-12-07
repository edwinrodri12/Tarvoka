"""Offline fail-closed regression for Guard WebGL source receipts."""
import copy
import tempfile
import unittest
from pathlib import Path

import audit_guard_webgl_provenance as audit

COMMIT = "a" * 40


class GuardReceiptTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.source = Path(self.tmp.name) / "source"
        self.target = Path(self.tmp.name) / "target"

    def write(self, root, path, data):
        file = root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(data)

    def fixture(self, variant):
        adapter = audit.ANCHOR
        if variant != "legacy":
            adapter += audit.MARKER + b":\n    pass\n"
        if variant in ("finish", "detail", "trim", "armor", "pack", "face", "lower"):
            adapter += b"const GuardShoulderReview = preload('shoulder.gd')\n"
        if variant in ("detail", "trim", "armor", "pack", "face", "lower"):
            adapter += b"const GuardBootFinish = preload('boot.gd')\n"
        if variant in ("trim", "armor", "pack", "face", "lower"):
            adapter += b"const GuardHelmetTrim = preload('trim.gd')\n"
        if variant in ("armor", "pack", "face", "lower"):
            adapter += b"const GuardArmorFinish = preload('armor.gd')\n"
        if variant in ("pack", "face", "lower"):
            adapter += b"const GuardPackFinish = preload('pack.gd')\n"
        if variant in ("face", "lower"):
            adapter += b"const GuardFaceFinish = preload('face.gd')\n"
        if variant == "lower":
            adapter += b"const GuardJawReview = preload('jaw.gd')\nconst GuardMaskReview = preload('mask.gd')\n" + audit.POINTER_MARKER + b"():\n    pass\n"
        for root in (self.source, self.target):
            self.write(root, audit.ADAPTER, adapter)
            self.write(root, audit.HELPER, b"grip data")
            self.write(root, audit.SHOULDER, b"shoulder data")
            self.write(root, audit.BOOT, b"boot data")
            self.write(root, audit.TRIM, b"trim data")
            self.write(root, audit.ARMOR, b"armor data")
            self.write(root, audit.PACK, b"pack data")
            self.write(root, audit.FACE, b"face data")
            self.write(root, audit.JAW, b"jaw data")
            self.write(root, audit.MASK, b"mask data")
        receipt = audit.capture(self.source, self.target, COMMIT)
        self.write(self.target, audit.ADAPTER, adapter.replace(audit.ANCHOR, audit.ANCHOR + audit.G09, 1))
        return receipt

    def test_valid_variants(self):
        for variant in ("legacy", "grip", "finish", "detail", "trim", "armor", "pack", "face", "lower"):
            with self.subTest(variant=variant):
                receipt = self.fixture(variant)
                proof = audit.verify(self.target, receipt, COMMIT)
                self.assertEqual(len(proof), {"legacy": 0, "grip": 3, "finish": 4, "detail": 5, "trim": 6, "armor": 7, "pack": 8, "face": 9, "lower": 11}[variant])

    def test_each_required_field(self):
        receipt = self.fixture("finish")
        for key in receipt:
            with self.subTest(key=key):
                broken = copy.copy(receipt)
                del broken[key]
                with self.assertRaises(ValueError):
                    audit.verify(self.target, broken, COMMIT)

    def test_boot_required_and_exact(self):
        receipt = self.fixture("detail")
        for key in ("guard_boot_sha256", "guard_shoulder_sha256"):
            broken = copy.copy(receipt)
            del broken[key]
            with self.assertRaises(ValueError):
                audit.verify(self.target, broken, COMMIT)
        self.write(self.target, audit.BOOT, b"tampered")
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)

    def test_trim_required_and_exact(self):
        receipt = self.fixture("trim")
        for key in ("guard_trim_sha256", "guard_boot_sha256", "guard_shoulder_sha256"):
            broken = copy.copy(receipt)
            del broken[key]
            with self.assertRaises(ValueError):
                audit.verify(self.target, broken, COMMIT)
        self.write(self.target, audit.TRIM, b"tampered")
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)

    def test_armor_required_and_exact(self):
        receipt = self.fixture("armor")
        for key in ("guard_armor_sha256", "guard_trim_sha256"):
            broken = copy.copy(receipt)
            del broken[key]
            with self.assertRaises(ValueError):
                audit.verify(self.target, broken, COMMIT)
        self.write(self.target, audit.ARMOR, b"tampered")
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)

    def test_pack_required_and_exact(self):
        receipt = self.fixture("pack")
        for key in ("guard_pack_sha256", "guard_armor_sha256"):
            broken = copy.copy(receipt)
            del broken[key]
            with self.assertRaises(ValueError):
                audit.verify(self.target, broken, COMMIT)
        self.write(self.target, audit.PACK, b"tampered")
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)

    def test_face_required_and_exact(self):
        receipt = self.fixture("face")
        for key in ("guard_face_sha256", "guard_pack_sha256"):
            broken = copy.copy(receipt)
            del broken[key]
            with self.assertRaises(ValueError):
                audit.verify(self.target, broken, COMMIT)
        self.write(self.target, audit.FACE, b"tampered")
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)

    def test_lower_face_required_and_exact(self):
        for path, key in ((audit.JAW, "guard_jaw_sha256"), (audit.MASK, "guard_mask_sha256")):
            with self.subTest(path=path):
                receipt = self.fixture("lower")
                self.assertEqual(receipt[key], audit.digest((self.source / path).read_bytes()))
                missing = copy.copy(receipt)
                del missing[key]
                with self.assertRaises(ValueError):
                    audit.verify(self.target, missing, COMMIT)
                self.write(self.target, path, b"tampered")
                with self.assertRaises(ValueError):
                    audit.verify(self.target, receipt, COMMIT)
                with self.assertRaises(ValueError):
                    audit.capture(self.source, self.target, COMMIT)

    def test_partial_experimental_capability_rejected(self):
        self.fixture("lower")
        original = (self.source / audit.ADAPTER).read_bytes()
        for marker in (b"GuardJawReview", b"GuardMaskReview", b"GuardFaceFinish"):
            with self.subTest(marker=marker):
                changed = original.replace(marker, b"MissingHelper")
                self.write(self.source, audit.ADAPTER, changed)
                self.write(self.target, audit.ADAPTER, changed)
                with self.assertRaises(ValueError):
                    audit.capture(self.source, self.target, COMMIT)
        self.fixture("face")
        original = (self.source / audit.ADAPTER).read_bytes()
        changed = original + audit.POINTER_MARKER
        self.write(self.source, audit.ADAPTER, changed)
        self.write(self.target, audit.ADAPTER, changed)
        with self.assertRaises(ValueError):
            audit.capture(self.source, self.target, COMMIT)

    def test_legacy_face_cannot_claim_experimental_digests(self):
        receipt = self.fixture("face")
        receipt["guard_jaw_sha256"] = audit.digest(b"jaw data")
        receipt["guard_mask_sha256"] = audit.digest(b"mask data")
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)

    def test_invalid_fields(self):
        receipt = self.fixture("finish")
        for key, value in (("active", 1), ("active", "true"), ("source_commit", "b" * 40),
                           ("guard_studio_source_sha256", "0" * 64), ("guard_grip_sha256", "x" * 64),
                           ("guard_shoulder_sha256", None), ("guard_unknown", "0" * 64)):
            with self.subTest(key=key, value=value):
                with self.assertRaises(ValueError):
                    audit.verify(self.target, {**receipt, key: value}, COMMIT)
        for broken in ([], None, "receipt"):
            with self.subTest(broken=broken):
                with self.assertRaises(ValueError):
                    audit.verify(self.target, broken, COMMIT)

    def test_missing_shoulder_hash_even_when_asset_changed(self):
        receipt = self.fixture("finish")
        del receipt["guard_shoulder_sha256"]
        self.write(self.target, audit.SHOULDER, b"unverified change")
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)

    def test_reject_unexpected_legacy_and_grip_fields(self):
        for variant in ("legacy", "grip"):
            with self.subTest(variant=variant):
                receipt = self.fixture(variant)
                receipt["guard_shoulder_sha256"] = audit.digest(b"shoulder data")
                with self.assertRaises(ValueError):
                    audit.verify(self.target, receipt, COMMIT)

    def test_exact_transform_even_with_updated_export_digest(self):
        receipt = self.fixture("finish")
        original = (self.source / audit.ADAPTER).read_bytes()
        for variant in (original, original.replace(audit.ANCHOR, audit.ANCHOR + audit.G09 * 2, 1),
                        original + audit.ANCHOR + audit.G09):
            with self.subTest(variant=variant):
                self.write(self.target, audit.ADAPTER, variant)
                with self.assertRaises(ValueError):
                    audit.verify(self.target, {**receipt, "guard_studio_sha256": audit.digest(variant)}, COMMIT)

    def test_helper_tampering(self):
        for path in (audit.HELPER, audit.SHOULDER):
            with self.subTest(path=path):
                receipt = self.fixture("finish")
                self.write(self.target, path, b"tampered")
                with self.assertRaises(ValueError):
                    audit.verify(self.target, receipt, COMMIT)

    def test_invalid_commit_argument(self):
        receipt = self.fixture("finish")
        for commit in ("short", None, "A" * 40):
            with self.subTest(commit=commit):
                with self.assertRaises(ValueError):
                    audit.verify(self.target, {**receipt, "source_commit": commit}, commit)


if __name__ == "__main__":
    unittest.main()
