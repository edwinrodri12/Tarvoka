"""Synthetic split archives and mocked SDK output; not signed APK evidence."""
import copy
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import warnings
import zipfile

from test_verify_android_release_bundle import elf
from verify_android_release_bundle import inspect_bundle, sha256, PACKAGE
from verify_android_release_splits import audit, inspect_split, parse_badging, parse_signer

GODOT = "lib/arm64-v8a/libgodot_android.so"
CPP = "lib/arm64-v8a/libc++_shared.so"
SIGNER = "ab" * 32


def badging(split="", version=2, target=36, package=PACKAGE):
    line = f"package: name='{package}' versionCode='{version}' versionName='0.1.0'"
    if split:
        line += f" split='{split}'"
    return line + (f"\ntargetSdkVersion:'{target}'" if target is not None else "") + "\n"


class SplitTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.aab = self.root / "fixture.aab"
        self.archive(self.aab, [("BundleConfig.pb", b"fixture"),
                               ("base/manifest/AndroidManifest.xml", b"fixture"),
                               ("base/" + GODOT, elf()), ("base/" + CPP, elf())])
        self.receipt = {"scope": "static_aab_preflight", "sha256": sha256(self.aab),
                        "bundle_alignment": 16384, "native": inspect_bundle(self.aab),
                        "manifest": {"package": PACKAGE, "version_code": 2, "target_sdk": 36}}
        self.base = self.apk("base.apk", [])
        self.abi = self.apk("abi.apk", [(GODOT, elf()), (CPP, elf())])
        self.config = self.apk("config.apk", [("resources.arsc", b"fixture")])
        self.badges = {self.base: badging(), self.abi: badging("config.arm64_v8a", target=None),
                       self.config: badging("config.en", target=None)}
        self.signers = {}
        self.alignment_failure = None
        self.calls = []

    def archive(self, path, entries, compression=zipfile.ZIP_DEFLATED):
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(path, "w", compression=compression) as z:
                for name, data in entries:
                    z.writestr(name, data)
        return path

    def apk(self, name, entries, compression=zipfile.ZIP_DEFLATED):
        return self.archive(self.root / name, [("AndroidManifest.xml", b"fixture"), *entries], compression)

    def sdk(self, *args):
        self.calls.append(args)
        path = args[-1]
        if args[0] == "aapt":
            return self.badges[path]
        if args[0] == "apksigner":
            return "Signer #1 certificate SHA-256 digest: " + self.signers.get(path, SIGNER)
        if path == self.alignment_failure:
            raise subprocess.CalledProcessError(1, args)
        return ""

    def run_audit(self, paths=None, receipt=None):
        with patch("verify_android_release_splits.command", side_effect=self.sdk):
            return audit(self.aab, self.receipt if receipt is None else receipt,
                         [self.base, self.abi, self.config] if paths is None else paths,
                         SIGNER, "aapt", "apksigner", "zipalign")

    def test_good_set_and_honest_receipt(self):
        result = self.run_audit()
        self.assertEqual(len(result["apks"]), 3)
        self.assertTrue(result["native_inventory_matches_aab"])
        for key in ("selection_complete_verified", "physical_validation", "play_approval"):
            self.assertFalse(result[key])
        self.assertEqual(len(self.calls), 9)

    def test_base_without_native_is_legal(self):
        self.assertEqual(inspect_split(self.base), {})

    def test_missing_base(self):
        with self.assertRaisesRegex(ValueError, "Missing base"):
            self.run_audit([self.abi, self.config])

    def test_missing_abi(self):
        with self.assertRaisesRegex(ValueError, "native bytes"):
            self.run_audit([self.base, self.config])

    def test_duplicate_split_identifier(self):
        self.badges[self.config] = self.badges[self.abi]
        with self.assertRaisesRegex(ValueError, "Duplicate split"):
            self.run_audit()

    def test_duplicate_apk_bytes(self):
        with self.assertRaisesRegex(ValueError, "Duplicate APK bytes"):
            self.run_audit([self.base, self.abi, self.abi])

    def test_duplicate_library_across_splits(self):
        self.apk("config.apk", [(GODOT, elf())])
        with self.assertRaisesRegex(ValueError, "Duplicate native library"):
            self.run_audit()

    def test_library_tampered_but_valid_elf(self):
        self.apk("abi.apk", [(GODOT, elf() + b"changed"), (CPP, elf())])
        with self.assertRaisesRegex(ValueError, "native bytes"):
            self.run_audit()

    def test_library_4k(self):
        self.apk("abi.apk", [(GODOT, elf(4096)), (CPP, elf())])
        with self.assertRaisesRegex(ValueError, "below 16 KiB"):
            self.run_audit()

    def test_unaligned_stored_library(self):
        self.apk("abi.apk", [(GODOT, elf()), (CPP, elf())], zipfile.ZIP_STORED)
        with self.assertRaisesRegex(ValueError, "Unaligned ZIP"):
            self.run_audit()

    def test_wrong_native_path(self):
        self.apk("abi.apk", [(GODOT, elf()), ("lib/x86/libbad.so", elf())])
        with self.assertRaisesRegex(ValueError, "Unexpected native path"):
            self.run_audit()

    def test_duplicate_zip_entry(self):
        self.apk("abi.apk", [(GODOT, elf()), (GODOT, elf())])
        with self.assertRaisesRegex(ValueError, "Duplicate APK ZIP"):
            self.run_audit()

    def test_manifest_required(self):
        self.archive(self.abi, [(GODOT, elf())])
        with self.assertRaisesRegex(ValueError, "Missing APK manifest"):
            self.run_audit()

    def test_wrong_receipt(self):
        for key, value in (("scope", "other"), ("sha256", "00" * 32),
                           ("bundle_alignment", 4096), ("native", {})):
            with self.subTest(key=key), self.assertRaises(ValueError):
                receipt = copy.deepcopy(self.receipt)
                receipt[key] = value
                self.run_audit(receipt=receipt)

    def test_wrong_version_or_target(self):
        for badge in (badging(version=3), badging(target=34), badging(target=None)):
            with self.subTest(badge=badge), self.assertRaises(ValueError):
                self.badges[self.base] = badge
                self.run_audit()

    def test_wrong_package_and_debuggable(self):
        for badge in (badging(package="example.invalid"), badging() + "application-debuggable\n"):
            with self.subTest(badge=badge), self.assertRaises(ValueError):
                parse_badging(badge)

    def test_duplicate_badging_fields(self):
        with self.assertRaises(ValueError):
            parse_badging(badging().replace("versionCode='2'", "versionCode='2' versionCode='3'"))

    def test_signer_mismatch(self):
        self.signers[self.abi] = "cd" * 32
        with self.assertRaisesRegex(ValueError, "Unexpected APK signer"):
            self.run_audit()

    def test_signer_parser_rejects_missing_multiple_or_malformed(self):
        row = "Signer #1 certificate SHA-256 digest: " + SIGNER
        for raw in ("", row + "\n" + row.replace("#1", "#2"), row[:-1]):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                parse_signer(raw)

    def test_zipalign_failure_is_fatal(self):
        self.alignment_failure = self.abi
        with self.assertRaises(subprocess.CalledProcessError):
            self.run_audit()

    def test_mutation_during_external_check(self):
        original = self.sdk
        def mutate(*args):
            if args[0] == "zipalign" and args[-1] == self.abi:
                with self.abi.open("ab") as f:
                    f.write(b"changed")
            return original(*args)
        with patch.object(self, "sdk", side_effect=mutate):
            with self.assertRaisesRegex(ValueError, "APK changed"):
                self.run_audit()


if __name__ == "__main__":
    unittest.main()
