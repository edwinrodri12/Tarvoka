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
        if variant in ("finish", "detail", "trim", "armor", "pack", "face", "jaw", "mask"):
            adapter += b"const GuardShoulderReview = preload('shoulder.gd')\n"
        if variant in ("detail", "trim", "armor", "pack", "face", "jaw", "mask"):
            adapter += b"const GuardBootFinish = preload('boot.gd')\n"
        if variant in ("trim", "armor", "pack", "face", "jaw", "mask"):
            adapter += b"const GuardHelmetTrim = preload('trim.gd')\n"
        if variant in ("armor", "pack", "face", "jaw", "mask"):
            adapter += b"const GuardArmorFinish = preload('armor.gd')\n"
        if variant in ("pack", "face", "jaw", "mask"):
            adapter += b"const GuardPackFinish = preload('pack.gd')\n"
        if variant in ("face", "jaw", "mask"):
            adapter += b"const GuardFaceFinish = preload('face.gd')\n"
        if variant in ("jaw", "mask"):
            adapter += b"const GuardJawReview = preload('jaw.gd')\n"
        if variant == "mask":
            adapter += b"const GuardMaskReview = preload('mask.gd')\n"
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
        for variant in ("legacy", "grip", "finish", "detail", "trim", "armor", "pack", "face", "jaw", "mask"):
            with self.subTest(variant=variant):
                receipt = self.fixture(variant)
                proof = audit.verify(self.target, receipt, COMMIT)
                self.assertEqual(len(proof), {"legacy": 0, "grip": 3, "finish": 4, "detail": 5, "trim": 6, "armor": 7, "pack": 8, "face": 9, "jaw": 10, "mask": 11}[variant])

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

    def test_optional_lower_face_required_and_exact(self):
        for variant, path, key in (("jaw", audit.JAW, "guard_jaw_sha256"),
                                   ("mask", audit.JAW, "guard_jaw_sha256"),
                                   ("mask", audit.MASK, "guard_lower_mask_sha256")):
            with self.subTest(variant=variant, path=path):
                receipt = self.fixture(variant)
                self.assertEqual(receipt[key], audit.digest((self.source / path).read_bytes()))
                broken = copy.copy(receipt)
                del broken[key]
                with self.assertRaises(ValueError):
                    audit.verify(self.target, broken, COMMIT)
                self.write(self.target, path, b"tampered")
                with self.assertRaises(ValueError):
                    audit.verify(self.target, receipt, COMMIT)
                (self.target / path).unlink()
                with self.assertRaises(ValueError):
                    audit.verify(self.target, receipt, COMMIT)

    def test_lower_face_capture_rejects_missing_or_stale_helper(self):
        for path in (audit.JAW, audit.MASK):
            with self.subTest(path=path):
                self.fixture("mask")
                self.write(self.target, audit.ADAPTER, (self.source / audit.ADAPTER).read_bytes())
                self.write(self.target, path, b"stale helper")
                with self.assertRaises(ValueError):
                    audit.capture(self.source, self.target, COMMIT)
                (self.target / path).unlink()
                with self.assertRaises(ValueError):
                    audit.capture(self.source, self.target, COMMIT)

    def test_lower_face_requires_dependency_chain(self):
        for variant, marker in (("jaw", b"const GuardFaceFinish = preload('face.gd')\n"),
                                ("jaw", b"const GuardArmorFinish = preload('armor.gd')\n"),
                                ("mask", b"const GuardJawReview = preload('jaw.gd')\n")):
            with self.subTest(variant=variant, marker=marker):
                self.fixture(variant)
                adapter = (self.source / audit.ADAPTER).read_bytes().replace(marker, b"")
                self.write(self.source, audit.ADAPTER, adapter)
                self.write(self.target, audit.ADAPTER, adapter)
                with self.assertRaises(ValueError):
                    audit.capture(self.source, self.target, COMMIT)

    def test_unexpected_lower_face_hash_in_certified_only_receipt(self):
        receipt = self.fixture("face")
        for key in ("guard_jaw_sha256", "guard_lower_mask_sha256"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                audit.verify(self.target, {**receipt, key: "0" * 64}, COMMIT)

    def test_shell_comparison_provenance(self):
        self.fixture("mask")
        adapter=(self.source/audit.ADAPTER).read_bytes()+b"const GuardHeadComparison = preload('head.gd')\nconst GuardShellComparison = preload('shell.gd')\n"
        helpers=((audit.HEAD,"guard_head_comparison_sha256"),(audit.CURVED,"guard_curved_visor_sha256"),(audit.EAR,"guard_ear_surface_sha256"),
                 (audit.SHELL_COMPARISON,"guard_shell_comparison_sha256"),(audit.SHELL,"guard_helmet_shell_sha256"),(audit.COLLAR,"guard_neck_collar_sha256"))
        for root in (self.source,self.target):
            self.write(root,audit.ADAPTER,adapter)
            for path,key in helpers: self.write(root,path,key.encode())
        receipt=audit.capture(self.source,self.target,COMMIT)
        self.write(self.target,audit.ADAPTER,adapter.replace(audit.ANCHOR,audit.ANCHOR+audit.G09,1))
        for path,key in helpers:
            with self.subTest(path=path):
                self.assertEqual(audit.verify(self.target,receipt,COMMIT)[key],audit.digest(key.encode()))
                broken=copy.copy(receipt); del broken[key]
                with self.assertRaises(ValueError): audit.verify(self.target,broken,COMMIT)
                self.write(self.target,path,b"tampered")
                with self.assertRaises(ValueError): audit.verify(self.target,receipt,COMMIT)
                (self.target/path).unlink()
                with self.assertRaises(ValueError): audit.verify(self.target,receipt,COMMIT)
                self.write(self.target,path,key.encode())

    def test_head_comparison_provenance(self):
        self.fixture("mask")
        adapter = (self.source / audit.ADAPTER).read_bytes() + b"const GuardHeadComparison = preload('head.gd')\n"
        helpers = ((audit.HEAD,"guard_head_comparison_sha256"),(audit.CURVED,"guard_curved_visor_sha256"),(audit.EAR,"guard_ear_surface_sha256"))
        for root in (self.source,self.target):
            self.write(root,audit.ADAPTER,adapter)
            for path,key in helpers: self.write(root,path,key.encode())
        receipt=audit.capture(self.source,self.target,COMMIT)
        self.write(self.target,audit.ADAPTER,adapter.replace(audit.ANCHOR,audit.ANCHOR+audit.G09,1))
        for path,key in helpers:
            with self.subTest(path=path):
                self.assertEqual(audit.verify(self.target,receipt,COMMIT)[key],audit.digest(key.encode()))
                broken=copy.copy(receipt); del broken[key]
                with self.assertRaises(ValueError): audit.verify(self.target,broken,COMMIT)
                self.write(self.target,path,b"tampered")
                with self.assertRaises(ValueError): audit.verify(self.target,receipt,COMMIT)
                (self.target/path).unlink()
                with self.assertRaises(ValueError): audit.verify(self.target,receipt,COMMIT)
                self.write(self.target,path,key.encode())

    def test_lower_body_provenance(self):
        self.fixture("mask")
        adapter = (self.source / audit.ADAPTER).read_bytes() + b"const GuardLowerBodyReview = preload('body.gd')\n"
        for root in (self.source, self.target):
            self.write(root, audit.ADAPTER, adapter)
            self.write(root, audit.BODY, b"body geometry")
        receipt = audit.capture(self.source, self.target, COMMIT)
        self.assertEqual(receipt["guard_lower_body_sha256"], audit.digest(b"body geometry"))
        self.write(self.target, audit.ADAPTER, adapter.replace(audit.ANCHOR, audit.ANCHOR + audit.G09, 1))
        self.assertIn("guard_lower_body_sha256", audit.verify(self.target, receipt, COMMIT))
        broken = copy.copy(receipt)
        del broken["guard_lower_body_sha256"]
        with self.assertRaises(ValueError):
            audit.verify(self.target, broken, COMMIT)
        self.write(self.target, audit.BODY, b"tampered")
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)
        (self.target / audit.BODY).unlink()
        with self.assertRaises(ValueError):
            audit.verify(self.target, receipt, COMMIT)

    def test_mask_surface_requires_exact_helper(self):
        adapter = b"GuardMaskSurfaceReview GuardMaskReview GuardJawReview GuardFaceFinish GuardArmorFinish GuardHeadComparison"
        self.assertIn((audit.MASK_SURFACE, "guard_mask_surface_sha256"), audit.lower_face_files(adapter))
        for dependency in (b"GuardMaskReview", b"GuardJawReview", b"GuardHeadComparison"):
            with self.subTest(dependency=dependency):
                with self.assertRaises(ValueError):
                    audit.lower_face_files(adapter.replace(dependency,b""))
        # The original mask by itself never silently enables a new helper.
        self.assertNotIn((audit.MASK_SURFACE, "guard_mask_surface_sha256"),
                         audit.lower_face_files(adapter.replace(b"GuardMaskSurfaceReview",b"")))

    def mask_modes_fixture(self):
        self.fixture("mask")
        adapter = (self.source / audit.ADAPTER).read_bytes()
        adapter += b"const GuardHeadComparison = preload('head.gd')\n"
        adapter += b"const GuardMaskSurfaceReview = preload('surface.gd')\n"
        adapter += b"const GuardMaskStudioModes = preload('modes.gd')\n"
        selector = b"\n".join(
            ('const Part%d = preload("res://%s")' % (i, path)).encode()
            for i, path in enumerate(audit.MODE_PRELOADS))
        for root in (self.source, self.target):
            self.write(root, audit.ADAPTER, adapter)
            for path in (audit.HEAD, audit.CURVED, audit.EAR, audit.MASK_SURFACE,
                         audit.ROUNDED_MASK, audit.CONTINUOUS_MASK, audit.RELIEF_MASK):
                self.write(root, path, path.encode())
            self.write(root, audit.MODES, selector)
        receipt = audit.capture(self.source, self.target, COMMIT)
        self.write(self.target, audit.ADAPTER,
                   adapter.replace(audit.ANCHOR, audit.ANCHOR + audit.G09, 1))
        return receipt

    def test_mask_modes_exact_transitive_files(self):
        for path, key in audit.MODE_FILES:
            with self.subTest(path=path):
                receipt = self.mask_modes_fixture()
                original = (self.source / path).read_bytes()
                self.assertEqual(audit.verify(self.target, receipt, COMMIT)[key],
                                 audit.digest(original))
                broken = dict(receipt)
                del broken[key]
                with self.assertRaises(ValueError):
                    audit.verify(self.target, broken, COMMIT)
                self.write(self.target, path, original + b"\n# stale")
                with self.assertRaises(ValueError):
                    audit.verify(self.target, receipt, COMMIT)
                (self.target / path).unlink()
                with self.assertRaises(ValueError):
                    audit.verify(self.target, receipt, COMMIT)

    def test_mask_modes_reject_missing_or_duplicate_preloads(self):
        for helper in audit.MODE_PRELOADS:
            for duplicate in (False, True):
                with self.subTest(helper=helper, duplicate=duplicate):
                    self.mask_modes_fixture()
                    adapter = (self.source / audit.ADAPTER).read_bytes()
                    selector = (self.source / audit.MODES).read_bytes()
                    token = ('preload("res://' + helper + '")').encode()
                    broken = selector + b"\n" + token if duplicate else selector.replace(token, b"null")
                    for root in (self.source, self.target):
                        self.write(root, audit.ADAPTER, adapter)
                        self.write(root, audit.MODES, broken)
                    with self.assertRaisesRegex(ValueError, "four-mode preload"):
                        audit.capture(self.source, self.target, COMMIT)

    def test_mask_modes_require_existing_mask_surface_and_head(self):
        adapter = (b"GuardMaskStudioModes GuardMaskSurfaceReview GuardHeadComparison "
                   b"GuardMaskReview GuardJawReview GuardFaceFinish GuardArmorFinish")
        self.assertTrue(all(item in audit.lower_face_files(adapter) for item in audit.MODE_FILES))
        for marker in (b"GuardMaskSurfaceReview", b"GuardHeadComparison",
                       b"GuardMaskReview", b"GuardJawReview"):
            with self.subTest(marker=marker), self.assertRaises(ValueError):
                audit.lower_face_files(adapter.replace(marker, b""))

    def panel_fixture(self):
        self.mask_modes_fixture()
        adapter=(self.source/audit.ADAPTER).read_bytes()+b"const GuardShellComparison = preload('shell.gd')\nconst GuardGripReview = preload('grip.gd')\n"
        for marker,path in (("GuardHelmetPanelReview",audit.HELMET_PANEL),("GuardEarPanelReview",audit.EAR_PANEL),("GuardVisorLaminateReview",audit.VISOR_LAMINATE),("GuardChestPanelReview",audit.CHEST_PANEL),("GuardPackTextileReview",audit.PACK_TEXTILE),("GuardShoulderPanelReview",audit.SHOULDER_PANEL),("GuardSoleSurfaceReview",audit.SOLE_SURFACE),("GuardEquipmentShellReview",audit.EQUIPMENT_SHELL)):
            adapter+=('const %s = preload("res://%s")\n'%(marker,path)).encode()
        for root in (self.source,self.target):
            self.write(root,audit.ADAPTER,adapter)
            for path in (audit.SHELL_COMPARISON,audit.SHELL,audit.COLLAR):
                self.write(root,path,path.encode())
            for path,_ in audit.PANEL_FILES:
                self.write(root,path,b"\n".join(('const D%d = preload("res://%s")'%(i,dep)).encode()
                                                 for i,dep in enumerate(audit.PANEL_PRELOADS[path])))
        receipt=audit.capture(self.source,self.target,COMMIT)
        self.write(self.target,audit.ADAPTER,adapter.replace(audit.ANCHOR,audit.ANCHOR+audit.G09,1))
        return receipt

    def test_panel_exact_source_receipts(self):
        for path,key in audit.PANEL_FILES:
            with self.subTest(path=path):
                receipt=self.panel_fixture()
                original=(self.source/path).read_bytes()
                self.assertEqual(audit.verify(self.target,receipt,COMMIT)[key],audit.digest(original))
                broken=dict(receipt);del broken[key]
                with self.assertRaises(ValueError):audit.verify(self.target,broken,COMMIT)
                self.write(self.target,path,original+b"\n# stale")
                with self.assertRaises(ValueError):audit.verify(self.target,receipt,COMMIT)
                (self.target/path).unlink()
                with self.assertRaises(ValueError):audit.verify(self.target,receipt,COMMIT)

    def test_panel_missing_duplicate_dependency_and_adapter_tokens(self):
        for path,_ in audit.PANEL_FILES:
            for dep in audit.PANEL_PRELOADS[path]:
                for duplicate in (False,True):
                    with self.subTest(path=path,dep=dep,duplicate=duplicate):
                        self.panel_fixture()
                        adapter=(self.source/audit.ADAPTER).read_bytes()
                        data=(self.source/path).read_bytes()
                        token=('preload("res://'+dep+'")').encode()
                        broken=data+b"\n"+token if duplicate else data.replace(token,b"null")
                        for root in (self.source,self.target):
                            self.write(root,audit.ADAPTER,adapter);self.write(root,path,broken)
                        with self.assertRaisesRegex(ValueError,"panel preload"):audit.capture(self.source,self.target,COMMIT)
            self.panel_fixture()
            adapter=(self.source/audit.ADAPTER).read_bytes()
            token=('preload("res://'+path+'")').encode()
            for broken in (adapter+token,adapter.replace(token,b"null")):
                for root in (self.source,self.target):self.write(root,audit.ADAPTER,broken)
                with self.assertRaisesRegex(ValueError,"panel adapter preload"):audit.capture(self.source,self.target,COMMIT)

    def test_shoulder_requires_predecessor(self):
        self.panel_fixture()
        adapter=(self.source/audit.ADAPTER).read_bytes()
        for marker in (b"GuardShoulderReview",b"GuardPackTextileReview"):
            with self.subTest(marker=marker),self.assertRaises(ValueError):
                audit.lower_face_files(adapter.replace(marker,b""))

    def test_combined_body_requires_both_preloads(self):
        self.panel_fixture()
        adapter=(self.source/audit.ADAPTER).read_bytes()
        for marker in (b"GuardSoleSurfaceReview",b"GuardEquipmentShellReview",b"GuardShoulderPanelReview",b"GuardBootFinish"):
            with self.subTest(marker=marker),self.assertRaises(ValueError):
                audit.lower_face_files(adapter.replace(marker,b""))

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
