"""Real JDK cryptography tests with disposable local keys and synthetic AAB ZIPs."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
import warnings
import zipfile


class BundleSignerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.temp.cleanup)
        cls.root = Path(cls.temp.name)
        cls.source = Path(__file__).with_name("VerifyAndroidBundleSigner.java").resolve()
        cls.run_cmd("javac", "--release", "17", "-d", cls.root, cls.source)
        cls.keystore = cls.root / "fixtures.p12"
        cls.password = "fixture-only-123"
        cls.fingerprints = {}
        for alias in ("fixture1", "fixture2"):
            cls.run_cmd("keytool", "-genkeypair", "-storetype", "PKCS12", "-keystore",
                        cls.keystore, "-alias", alias, "-keyalg", "RSA", "-keysize", "2048",
                        "-validity", "7", "-dname", "CN=" + alias, "-storepass", cls.password,
                        "-keypass", cls.password)
            cert = cls.root / (alias + ".der")
            cls.run_cmd("keytool", "-exportcert", "-keystore", cls.keystore, "-alias",
                        alias, "-storepass", cls.password, "-file", cert)
            cls.fingerprints[alias] = hashlib.sha256(cert.read_bytes()).hexdigest()
        cls.original = cls.root / "original.aab"
        cls.make_zip(cls.original)
        cls.sign(cls.original, "fixture1")

    @staticmethod
    def run_cmd(*args):
        return subprocess.run([str(a) for a in args], check=True, capture_output=True,
                              text=True, timeout=45)

    @staticmethod
    def make_zip(path, include_config=True, extra=None):
        with zipfile.ZipFile(path, "w") as z:
            if include_config:
                z.writestr("BundleConfig.pb", b"fixture configuration")
            z.writestr("base/manifest/AndroidManifest.xml", b"fixture manifest")
            z.writestr("base/assets/data.bin", b"fixture asset")
            if extra:
                z.writestr(extra, b"fixture extra")

    @classmethod
    def sign(cls, path, alias):
        cls.run_cmd("jarsigner", "-keystore", cls.keystore, "-storepass", cls.password,
                    "-keypass", cls.password, path, alias)

    def verify(self, path, signer=None, source_mode=False):
        args = ["java", "--source", "17", self.source] if source_mode else [
            "java", "-cp", self.root, "VerifyAndroidBundleSigner"]
        return subprocess.run([*map(str, args), str(path),
                               signer or self.fingerprints["fixture1"]],
                              capture_output=True, text=True, timeout=45)

    def reject(self, path, signer=None):
        result = self.verify(path, signer)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertIn("FAILED", result.stderr)

    def copy(self, name):
        return Path(shutil.copyfile(self.original, self.root / name))

    def test_exact_expected_signer(self):
        result = self.verify(self.original, source_mode=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        row = json.loads(result.stdout)
        self.assertEqual(row["sha256"], hashlib.sha256(self.original.read_bytes()).hexdigest())
        self.assertEqual(row["expected_signer_sha256"], self.fingerprints["fixture1"])
        self.assertEqual(row["signed_entries"], 3)
        self.assertTrue(row["every_payload_entry_signed_by_expected_cert"])
        self.assertFalse(row["play_signing_verified"])

    def test_wrong_certificate(self):
        self.reject(self.original, self.fingerprints["fixture2"])

    def test_unsigned_archive(self):
        path = self.root / "unsigned.aab"
        self.make_zip(path)
        self.reject(path)

    def test_unsigned_appended_payload(self):
        path = self.copy("appended.aab")
        with zipfile.ZipFile(path, "a") as z:
            z.writestr("base/assets/unsigned.bin", b"unsigned")
        self.reject(path)

    def test_tampered_signed_payload(self):
        path = self.root / "tampered.aab"
        with zipfile.ZipFile(self.original) as src, zipfile.ZipFile(path, "w") as dst:
            for name in src.namelist():
                dst.writestr(name, b"tampered" if name == "base/assets/data.bin" else src.read(name))
        self.reject(path)

    def test_duplicate_zip_path(self):
        path = self.copy("duplicate.aab")
        with warnings.catch_warnings(), zipfile.ZipFile(path, "a") as z:
            warnings.simplefilter("ignore", UserWarning)
            z.writestr("base/assets/data.bin", b"fixture asset")
        self.reject(path)

    def test_missing_aab_configuration(self):
        path = self.root / "missing-config.aab"
        self.make_zip(path, include_config=False)
        self.sign(path, "fixture1")
        self.reject(path)

    def test_multiple_signers(self):
        path = self.copy("multi.aab")
        self.sign(path, "fixture2")
        self.reject(path)

    def test_ambiguous_signed_path(self):
        path = self.root / "ambiguous.aab"
        self.make_zip(path, extra="base/assets/../ambiguous")
        self.sign(path, "fixture1")
        self.reject(path)

    def test_malformed_expected_fingerprint(self):
        self.reject(self.original, "invalid")


if __name__ == "__main__":
    unittest.main()
