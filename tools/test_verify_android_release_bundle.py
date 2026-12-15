"""Synthetic AAB fixtures; no actual Android build or commercial approval."""
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
import warnings
import zipfile

from verify_android_release_bundle import (
    inspect_bundle, inspect_config, inspect_manifest, preflight,
)

ROOT = "base/lib/arm64-v8a/"
GODOT = ROOT + "libgodot_android.so"
CPP = ROOT + "libc++_shared.so"
XML = """<manifest xmlns:android="http://schemas.android.com/apk/res/android"
 package="com.edwinrodri12.tarvoka" android:versionCode="2">
 <uses-sdk android:minSdkVersion="23" android:targetSdkVersion="36"/>
 <application android:debuggable="false"/>
 </manifest>"""


def elf(align=16384):
    ident = b"\x7fELF" + bytes([2, 1, 1]) + bytes(9)
    return (ident + struct.pack("<HHIQQQIHHHHHH", 3, 183, 1, 0, 64, 0,
                               0, 64, 56, 1, 0, 0, 0)
            + struct.pack("<IIQQQQQQ", 1, 5, 0, 0, 0, 120, 120, align))


class BundleTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / "test.aab"

    def bundle(self, entries=None, core=True):
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(self.path, "w") as z:
                if core:
                    z.writestr("BundleConfig.pb", b"fixture")
                    z.writestr("base/manifest/AndroidManifest.xml", b"fixture")
                for name, data in ([(GODOT, elf()), (CPP, elf())]
                                   if entries is None else entries):
                    z.writestr(name, data)
        return self.path

    def test_good_native(self):
        self.assertEqual(set(inspect_bundle(self.bundle())), {GODOT, CPP})

    def test_missing_core(self):
        with self.assertRaisesRegex(ValueError, "Missing AAB"):
            inspect_bundle(self.bundle(core=False))

    def test_duplicate_path(self):
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            inspect_bundle(self.bundle([(GODOT, elf()), (GODOT, elf()), (CPP, elf())]))

    def test_missing_cpp(self):
        with self.assertRaisesRegex(ValueError, r"C\+\+"):
            inspect_bundle(self.bundle([(GODOT, elf())]))

    def test_wrong_abi(self):
        with self.assertRaisesRegex(ValueError, "Unexpected native"):
            inspect_bundle(self.bundle([(GODOT, elf()), (CPP, elf()),
                                       ("base/lib/x86/libx.so", elf())]))

    def test_every_module_checked(self):
        with self.assertRaisesRegex(ValueError, "ELF alignment 4096"):
            inspect_bundle(self.bundle([(GODOT, elf()), (CPP, elf()),
                                       ("feature/lib/arm64-v8a/libbad.so", elf(4096))]))

    def test_bad_elf(self):
        with self.assertRaises(ValueError):
            inspect_bundle(self.bundle([(GODOT, b"bad"), (CPP, elf())]))

    def test_manifest_accepts_api36(self):
        self.assertEqual(inspect_manifest(XML)["target_sdk"], 36)

    def test_manifest_rejects_lower_target(self):
        with self.assertRaisesRegex(ValueError, "SDK range"):
            inspect_manifest(XML.replace('targetSdkVersion="36"', 'targetSdkVersion="35"'))

    def test_manifest_rejects_debug(self):
        with self.assertRaisesRegex(ValueError, "Debuggable"):
            inspect_manifest(XML.replace('debuggable="false"', 'debuggable="true"'))

    def test_manifest_rejects_wrong_identity(self):
        with self.assertRaisesRegex(ValueError, "package"):
            inspect_manifest(XML.replace("com.edwinrodri12.tarvoka", "com.example.other"))

    def test_permissions_are_reported(self):
        xml = XML.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/><application')
        self.assertEqual(inspect_manifest(xml)["permissions"], ["android.permission.INTERNET"])

    def test_config_exact_enum(self):
        inspect_config("alignment: PAGE_ALIGNMENT_16K")
        for value in ("", "PAGE_ALIGNMENT_4K",
                      "PAGE_ALIGNMENT_16K PAGE_ALIGNMENT_4K"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                inspect_config(value)

    def test_preflight_receipt_never_claims_release(self):
        self.bundle()
        with patch("verify_android_release_bundle.bundletool",
                   side_effect=["", XML, "PAGE_ALIGNMENT_16K"]):
            result = preflight(self.path, Path("fixture.jar"))
        self.assertFalse(result["physical_validation"])
        self.assertFalse(result["commercial_signature_verified"])
        self.assertFalse(result["play_approval"])
        self.assertEqual(len(result["sha256"]), 64)

    def test_preflight_blocks_changed_artifact(self):
        self.bundle()
        def mutate(jar, *args):
            if args[0] == "validate":
                with self.path.open("ab") as stream:
                    stream.write(b"changed")
                return ""
            return XML if args[1] == "manifest" else "PAGE_ALIGNMENT_16K"
        with patch("verify_android_release_bundle.bundletool", side_effect=mutate):
            with self.assertRaisesRegex(ValueError, "changed"):
                preflight(self.path, Path("fixture.jar"))


if __name__ == "__main__":
    unittest.main()
