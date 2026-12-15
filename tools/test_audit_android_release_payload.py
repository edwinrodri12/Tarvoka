"""Synthetic ZIPs and mocked existing resource auditors."""
import copy
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from audit_android_release_payload import audit, identify, inventory
from verify_android_release_bundle import sha256, PACKAGE


class PayloadTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.base = self.apk("base.apk", [("assets/.godot/imported/test.ogg-abc.oggvorbisstr", b"music"),
                                         ("assets/assets/generated/sfx_pcm_v32/test.res", b"sfx"),
                                         ("assets/test.ctex", b"texture"), ("classes.dex", b"dex")])
        self.abi = self.apk("abi.apk", [("lib/arm64-v8a/libgodot_android.so", b"native")])
        self.receipt = {"scope": "static_arm64_split_set", "package": PACKAGE,
                        "native_inventory_matches_aab": True, "version_code": 2, "target_sdk": 36,
                        "aab_sha256": "c" * 64, "signer_sha256": "d" * 64,
                        "apks": [{"split": "", "sha256": sha256(self.base)},
                                 {"split": "config.arm64_v8a", "sha256": sha256(self.abi)}]}
        self.out = self.root / "reports"
        self.calls = []

    def apk(self, name, entries):
        p = self.root / name
        with zipfile.ZipFile(p, "w", compression=zipfile.ZIP_DEFLATED) as z:
            z.writestr("AndroidManifest.xml", b"manifest")
            for key, value in entries:
                z.writestr(key, value)
        return p

    def fake_auditor(self, project, out, name, args):
        self.calls.append((name, args))
        if name == "a03":
            (out / "a03.json").write_text(json.dumps({"status": "a03_package_pass"}))
        if name == "music":
            (out / "music.json").write_text(json.dumps({"count": 43, "apk_resources": {str(i): {} for i in range(43)}}))
        if name == "sfx":
            (out / "sfx.json").write_text(json.dumps({"count": 67, "loops": 18, "reference_comparison": True,
                                                     "resources": {str(i): {} for i in range(67)}}))

    def run_audit(self):
        with patch("audit_android_release_payload.run_auditor", side_effect=self.fake_auditor):
            return audit(self.root, self.receipt, [self.abi, self.base], self.out)

    def test_exact_base_selected_and_all_auditors_run(self):
        report = self.run_audit()
        self.assertEqual([c[0] for c in self.calls], ["boundary", "a03", "music", "sfx"])
        self.assertTrue(all(self.base in c[1] for c in self.calls))
        self.assertEqual(report["apk_total_bytes"], self.base.stat().st_size + self.abi.stat().st_size)
        self.assertEqual(sum(r["compressed_bytes"] for r in report["categories"].values()) + report["zip_overhead_bytes"], report["apk_total_bytes"])
        self.assertEqual(report["categories"]["music"]["raw_bytes"], 5)
        self.assertEqual(report["categories"]["native"]["raw_bytes"], 6)
        self.assertFalse(report["play_download_size_measured"])
        self.assertFalse(report["runtime_validation"])

    def test_missing_split_rejected(self):
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            identify(self.receipt, [self.base])

    def test_duplicate_split_rejected(self):
        with self.assertRaisesRegex(ValueError, "duplicated"):
            identify(self.receipt, [self.base, self.abi, self.abi])

    def test_tampered_archive_rejected(self):
        with self.abi.open("ab") as f:
            f.write(b"changed")
        with self.assertRaisesRegex(ValueError, "receipt"):
            identify(self.receipt, [self.base, self.abi])

    def test_asset_pack_not_silently_ignored(self):
        self.apk("abi.apk", [("assets/hidden", b"game")])
        self.receipt["apks"][1]["sha256"] = sha256(self.abi)
        with self.assertRaisesRegex(ValueError, "asset distribution"):
            identify(self.receipt, [self.base, self.abi])

    def test_empty_base_rejected(self):
        with self.assertRaisesRegex(ValueError, "asset distribution"):
            inventory(self.abi, True)

    def test_wrong_scope_rejected(self):
        receipt = copy.deepcopy(self.receipt)
        receipt["scope"] = "other"
        with self.assertRaises(ValueError):
            identify(receipt, [self.base, self.abi])

    def test_auditor_failure_propagates(self):
        with patch("audit_android_release_payload.run_auditor", side_effect=subprocess.CalledProcessError(1, "fixture")):
            with self.assertRaises(subprocess.CalledProcessError):
                audit(self.root, self.receipt, [self.base, self.abi], self.out)
        self.assertFalse((self.out / "payload.json").exists())

    def test_missing_a03_not_approved(self):
        original = self.fake_auditor
        def skip(project, out, name, args):
            original(project, out, name, args)
            if name == "a03":
                (out / "a03.json").write_text('{"status":"a03_not_present"}')
        with patch.object(self, "fake_auditor", side_effect=skip), self.assertRaisesRegex(ValueError, "A03"):
            self.run_audit()

    def test_resource_count_not_approved(self):
        original = self.fake_auditor
        def skip(project, out, name, args):
            original(project, out, name, args)
            if name == "music":
                (out / "music.json").write_text('{"count":43,"apk_resources":{}}')
        with patch.object(self, "fake_auditor", side_effect=skip), self.assertRaisesRegex(ValueError, "OST"):
            self.run_audit()

    def test_existing_report_directory_protected(self):
        self.out.mkdir()
        with self.assertRaises(FileExistsError):
            self.run_audit()


if __name__ == "__main__":
    unittest.main()
