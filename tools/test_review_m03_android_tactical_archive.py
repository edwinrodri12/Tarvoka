"""Negative controls for exact tactical archive provenance."""
import copy
import json
import unittest
from review_m03_android_tactical_archive import manifest, verify_device, verify_report, sampled_colors, PKG, APK, PASS

H = "a"*64
class ArchiveContract(unittest.TestCase):
    def setUp(self):
        self.a = {
            "device_sdk.txt": b"33\n",
            "device_abis.txt": b"x86_64\r\n",
            "initial-packages.txt": b"",
            "install.txt": b"Performing Streamed Install\nSuccess\n",
            "badging.txt": ("package: name='"+PKG+"' versionCode='1' versionName='1.0'\n").encode(),
            "entries.txt": b"lib/x86_64/libgodot_android.so\nassets/project.binary\n",
            "signing.txt": b"Signer #1 certificate SHA-256 digest: "+H.encode()+b"\n",
            "runtime-logcat.txt": b"I/godot: M03_ANDROID_TACTICAL_PASS\n",
            "apk.sha256": (H+"  "+APK+"\n").encode(),
        }
    def test_valid(self):
        self.assertEqual(verify_device(self.a), H)
    def test_manifest_duplicate(self):
        with self.assertRaisesRegex(ValueError, "duplicate"):
            manifest((H+"  x\n"+H+"  x\n").encode(), {"x"})
    def test_manifest_missing(self):
        with self.assertRaisesRegex(ValueError, "incomplete"):
            manifest((H+"  x\n").encode(), {"x","y"})
    def test_manifest_wrong_path(self):
        with self.assertRaisesRegex(ValueError, "unexpected"):
            manifest((H+"  ../x\n").encode(), {"x"})
    def test_manifest_invalid_digest(self):
        with self.assertRaisesRegex(ValueError, "invalid"):
            manifest(b"not-a-sha  x\n", {"x"})
    def test_device_mutations(self):
        for name, data in [
            ("device_sdk.txt", b"34\n"),
            ("device_abis.txt", b"arm64-v8a\n"),
            ("initial-packages.txt", ("package:"+PKG+"\n").encode()),
            ("install.txt", b"Failure\n"),
            ("badging.txt", b"package: name='other' versionCode='1'\n"),
            ("entries.txt", b"lib/x86_64/libgodot_android.so\nlib/arm64-v8a/libgodot_android.so\n"),
            ("signing.txt", b"missing\n"),
            ("runtime-logcat.txt", b"M03_ANDROID_TACTICAL_PASS\nM03_ANDROID_TACTICAL_FAIL\n"),
        ]:
            with self.subTest(name=name):
                bad=copy.deepcopy(self.a)
                bad[name]=data
                with self.assertRaises(ValueError):
                    verify_device(bad)
    def test_sample_bytearray_exact(self):
        rgb=bytearray([0,1,2, 0,1,2, 9,8,7, 0,1,2])
        self.assertEqual(sampled_colors(rgb,2,2,1),2)
        self.assertEqual(sampled_colors(rgb,2,2,2),1)
        with self.assertRaisesRegex(ValueError,"dimensions"):
            sampled_colors(rgb,3,2,1)
    def test_report_exact(self):
        raw=(json.dumps({"frames":2})+"\n"+PASS+"\n").encode()
        verify_report(raw, {"frames":2})
        with self.assertRaisesRegex(ValueError, "differs"):
            verify_report(raw, {"frames":1})
    def test_report_reject_missing_pass(self):
        with self.assertRaisesRegex(ValueError, "inventory"):
            verify_report(b'{"frames":2}\n', {"frames":2})

if __name__ == "__main__":
    unittest.main()
