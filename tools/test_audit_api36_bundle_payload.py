import base64
import hashlib
from pathlib import Path
import tempfile
import unittest
import zipfile

from audit_api36_bundle_payload import audit, manifest_digests, SIGNATURE


class BundlePayloadTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.unsigned, self.signed, self.apk = (self.root / n for n in ("unsigned.aab", "signed.aab", "universal.apk"))
        self.native = {"libgodot_android.so": hashlib.sha256(b"godot").hexdigest(),
                       "libc++_shared.so": hashlib.sha256(b"cpp").hexdigest()}
        self.payload = {"BundleConfig.pb": b"config", "base/manifest/AndroidManifest.xml": b"base",
                        "installTime/manifest/AndroidManifest.xml": b"install",
                        "installTime/assets/long/" + "a"*75 + ".gdc": b"game",
                        "installTime/assets/other.dat": b"data",
                        "base/lib/arm64-v8a/libgodot_android.so": b"godot",
                        "base/lib/arm64-v8a/libc++_shared.so": b"cpp"}
        self.sign()

    def zip(self, path, files):
        with zipfile.ZipFile(path, "w") as z:
            for n, data in files.items():
                z.writestr(n, data)

    def manifest(self, files):
        result = b"Manifest-Version: 1.0\r\n\r\n"
        for name, data in files.items():
            line = b"Name: " + name.encode()
            result += line[:65] + (b"\r\n " + line[65:] if len(line)>65 else b"") + b"\r\n"
            result += b"SHA-256-Digest: " + base64.b64encode(hashlib.sha256(data).digest()) + b"\r\n\r\n"
        return result

    def sign(self, overrides=None, manifest=None):
        self.zip(self.unsigned, self.payload)
        files = dict(self.payload)
        files.update({"META-INF/MANIFEST.MF": self.manifest(self.payload) if manifest is None else manifest,
                      "META-INF/TARVOKA.SF": b"fixture", "META-INF/TARVOKA.RSA": b"fixture"})
        files.update(overrides or {})
        self.zip(self.signed, files)
        self.zip(self.apk, {n.removeprefix("installTime/").removeprefix("base/"): d
                           for n,d in self.payload.items() if n.startswith(("installTime/assets/","base/lib/"))})

    def test_valid_exact_bundle_and_universal(self):
        r = audit(self.unsigned, self.signed, self.apk, self.native)
        self.assertTrue(r["universal_verified"])
        self.assertEqual(r["manifest_entries"], len(self.payload))
        self.assertEqual(r["install_time_assets_verified"], 2)

    def test_payload_change_even_with_same_names(self):
        self.sign({"BundleConfig.pb": b"tampered"})
        with self.assertRaisesRegex(ValueError, "Signing changed"):
            audit(self.unsigned, self.signed, native=self.native)

    def test_extra_signature_or_foreign_entry(self):
        self.sign({"META-INF/OTHER.SF": b"x"})
        with self.assertRaisesRegex(ValueError, "Unexpected signed"):
            audit(self.unsigned, self.signed, native=self.native)

    def test_missing_manifest_coverage(self):
        files = {n:d for n,d in self.payload.items() if n != "BundleConfig.pb"}
        self.sign(manifest=self.manifest(files))
        with self.assertRaisesRegex(ValueError, "does not cover"):
            audit(self.unsigned, self.signed, native=self.native)

    def test_duplicate_manifest_name_or_header(self):
        m = self.manifest(self.payload)
        for data in (m + m.split(b"\r\n\r\n",1)[1],
                     m.replace(b"Manifest-Version: 1.0",b"Manifest-Version: 1.0\r\nManifest-Version: 1.0")):
            with self.assertRaises(ValueError):
                manifest_digests(data)

    def test_stripped_or_wrong_native_denied(self):
        self.payload["base/lib/arm64-v8a/libgodot_android.so"] = b"stripped"
        self.sign()
        with self.assertRaisesRegex(ValueError, "native library inventory or SHA256"):
            audit(self.unsigned, self.signed, native=self.native)

    def test_extra_abi_denied(self):
        self.payload["base/lib/x86_64/libgodot_android.so"] = b"foreign"
        self.sign()
        with self.assertRaisesRegex(ValueError, "native library inventory"):
            audit(self.unsigned, self.signed, native=self.native)

    def test_missing_or_changed_install_pack(self):
        for missing in (True, False):
            files = {n.removeprefix("installTime/").removeprefix("base/"):d for n,d in self.payload.items()
                     if n.startswith(("installTime/assets/","base/lib/"))}
            if missing:
                files.pop("assets/other.dat")
            else:
                files["assets/other.dat"] = b"tamper"
            self.zip(self.apk, files)
            with self.assertRaisesRegex(ValueError, "Universal APK lost/changed"):
                audit(self.unsigned, self.signed, self.apk, self.native)


if __name__ == "__main__":
    unittest.main(verbosity=2)
