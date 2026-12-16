"""Mocked ADB only; no device or actual install is claimed."""
import copy
import subprocess
import unittest
from unittest.mock import patch
from types import SimpleNamespace

from verify_android_release_bundle import PACKAGE
from verify_android_installed_splits import capture, expected_hashes, parse_paths, parse_hash

BASE = "/data/app/~~Ab+c=/com.example-123==/base.apk"
SPLIT = "/data/app/~~Ab+c=/com.example-123==/split_config.arm64_v8a.apk"
A, B = "a" * 64, "b" * 64
RECEIPT = {"scope": "static_arm64_split_set", "package": PACKAGE,
           "native_inventory_matches_aab": True, "version_code": 2, "target_sdk": 36,
           "aab_sha256": "c" * 64, "signer_sha256": "d" * 64,
           "apks": [{"split": "", "sha256": A}, {"split": "config.arm64_v8a", "sha256": B}]}


class InstalledTests(unittest.TestCase):
    def setUp(self):
        self.page = "16384"
        self.abi = "arm64-v8a,armeabi-v7a"
        self.sdk = "36"
        self.state = "device"
        self.paths = [BASE, SPLIT]
        self.hashes = {BASE: A, SPLIT: B}
        self.commands = []

    def adb(self, args, **kwargs):
        self.assertEqual(args[:3], ["adb", "-s", "test-serial"])
        cmd = args[3:]
        self.commands.append(cmd)
        if cmd == ["get-state"]:
            raw = self.state
        elif cmd == ["shell", "getprop", "ro.build.version.sdk"]:
            raw = self.sdk
        elif cmd == ["shell", "getprop", "ro.product.cpu.abilist"]:
            raw = self.abi
        elif cmd == ["shell", "getconf", "PAGE_SIZE"]:
            raw = self.page
        elif cmd == ["shell", "pm", "path", "--user", "0", PACKAGE]:
            raw = "\n".join("package:" + p for p in self.paths)
        elif cmd[:2] == ["shell", "sha256sum"]:
            raw = self.hashes[cmd[2]] + "  " + cmd[2]
        else:
            self.fail("Unexpected ADB command")
        return SimpleNamespace(stdout=raw + "\n")

    def run_capture(self, receipt=RECEIPT, page=16384, serial="test-serial"):
        with patch("verify_android_installed_splits.subprocess.run", side_effect=self.adb):
            return capture(receipt, "adb", serial, 0, page)

    def test_exact_bytes_and_no_identity_leak(self):
        result = self.run_capture()
        self.assertTrue(result["installed_bytes_match"])
        self.assertEqual(result["page_size"], 16384)
        self.assertEqual(result["apk_sha256"], [A, B])
        self.assertFalse(result["runtime_validation"])
        self.assertFalse(result["hardware_identity_verified"])
        self.assertFalse(result["play_approval"])
        self.assertNotIn("test-serial", str(result))
        self.assertNotIn("/data/app/", str(result))
        self.assertEqual(sum(c[:2] == ["shell", "sha256sum"] for c in self.commands), 4)

    def test_4k_profile(self):
        self.page = "4096"
        self.assertEqual(self.run_capture(page=4096)["page_size"], 4096)

    def test_page_mismatch(self):
        self.page = "4096"
        with self.assertRaisesRegex(ValueError, "profile"):
            self.run_capture()

    def test_wrong_abi(self):
        self.abi = "x86_64,x86"
        with self.assertRaisesRegex(ValueError, "profile"):
            self.run_capture()

    def test_offline_device(self):
        self.state = "offline"
        with self.assertRaisesRegex(ValueError, "authorized"):
            self.run_capture()

    def test_missing_split(self):
        self.paths = [BASE]
        with self.assertRaisesRegex(ValueError, "count"):
            self.run_capture()

    def test_mismatched_hash(self):
        self.hashes[SPLIT] = "e" * 64
        with self.assertRaisesRegex(ValueError, "bytes differ"):
            self.run_capture()

    def test_invalid_receipt(self):
        for key, value in (("scope", "other"), ("package", "other"),
                           ("native_inventory_matches_aab", False), ("target_sdk", 34),
                           ("apks", []), ("signer_sha256", "bad")):
            with self.subTest(key=key), self.assertRaises(ValueError):
                r = copy.deepcopy(RECEIPT)
                r[key] = value
                expected_hashes(r)

    def test_duplicate_receipt_hash_and_split(self):
        for field in ("sha256", "split"):
            r = copy.deepcopy(RECEIPT)
            r["apks"][1][field] = r["apks"][0][field]
            with self.subTest(field=field), self.assertRaises(ValueError):
                expected_hashes(r)

    def test_path_injection_rejected(self):
        for path in ("/data/app/a;whoami.apk", "/sdcard/base.apk", "/data/app/../base.apk",
                     "/data/app//base.apk", "/data/app/a b.apk", "/data/app/a$(id).apk"):
            with self.subTest(path=path), self.assertRaises(ValueError):
                parse_paths("package:" + path)
        with self.assertRaises(ValueError):
            self.run_capture(serial="bad;serial")

    def test_hash_path_binding(self):
        with self.assertRaisesRegex(ValueError, "requested file"):
            parse_hash(A + "  " + SPLIT, BASE)

    def test_paths_change_mid_audit(self):
        original = self.adb
        def change(args, **kwargs):
            result = original(args, **kwargs)
            if args[-1] == SPLIT and args[3:5] == ["shell", "sha256sum"]:
                self.paths = [BASE]
            return result
        with patch.object(self, "adb", side_effect=change), self.assertRaisesRegex(ValueError, "paths changed"):
            self.run_capture()

    def test_bytes_change_on_second_read(self):
        original = self.adb
        def change(args, **kwargs):
            result = original(args, **kwargs)
            if args[-1] == SPLIT and args[3:5] == ["shell", "sha256sum"]:
                self.hashes[SPLIT] = "e" * 64
            return result
        with patch.object(self, "adb", side_effect=change), self.assertRaisesRegex(ValueError, "changed during"):
            self.run_capture()

    def test_adb_failure_propagates(self):
        with patch.object(self, "adb", side_effect=subprocess.CalledProcessError(1, "adb")):
            with self.assertRaises(subprocess.CalledProcessError):
                self.run_capture()


if __name__ == "__main__":
    unittest.main()
