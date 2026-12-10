#!/usr/bin/env python3
"""Exercise the update checker against actual SDK-signed, non-playable APK fixtures.

The compiled manifests and signatures are real. The native-library entry is
deliberately a dummy; these tiny packages are not TARVOKA builds or device tests.
All signing keys are disposable and live only inside a temporary directory.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
import zipfile

from verify_android_debug_identity import build_receipt

TOOLS = Path(os.environ.get("ANDROID_HOME", "")) / "build-tools/34.0.0"
PLATFORM = Path(os.environ.get("ANDROID_HOME", "")) / "platforms/android-34/android.jar"
CHECKER = Path(__file__).with_name("check_android_update_compatibility.py")
PACKAGE = "com.tarvoka.qa.fixture"
PASS = "android"


def run(*args):
    completed = subprocess.run([str(a) for a in args], capture_output=True,
                               text=True, encoding="utf-8", check=False, timeout=60)
    if completed.returncode:
        raise RuntimeError(f"{Path(str(args[0])).name} failed: {completed.stderr[-2000:]}")
    return completed.stdout


def create_key(path, name):
    run("keytool", "-genkeypair", "-keystore", path, "-storetype", "PKCS12",
        "-alias", "qa", "-keyalg", "RSA", "-keysize", "2048", "-validity", "30",
        "-storepass", PASS, "-keypass", PASS, "-dname", f"CN={name}")


def make_apk(root, name, key, version, payload):
    directory = root / name
    directory.mkdir()
    manifest = directory / "AndroidManifest.xml"
    manifest.write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="{PACKAGE}" android:versionCode="{version}" android:versionName="0.{version}">
    <uses-sdk android:minSdkVersion="23" android:targetSdkVersion="34" />
    <application android:label="@string/app_name">
        <activity android:name=".FixtureActivity" android:exported="true"
            android:screenOrientation="landscape">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
''', encoding="utf-8")
    resources = directory / "res"
    values = resources / "values"
    values.mkdir(parents=True)
    (values / "strings.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?><resources>'
        '<string name="app_name">TARVOKA QA</string></resources>', encoding="utf-8")
    unsigned = directory / "unsigned.apk"
    run(TOOLS / "aapt", "package", "-f", "-M", manifest, "-S", resources,
        "-I", PLATFORM, "-F", unsigned)
    # Satisfy the metadata check only. Never install or distribute this fixture.
    with zipfile.ZipFile(unsigned, "a", compression=zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("lib/arm64-v8a/libgodot_android.so", b"not a native library")
        archive.writestr("assets/fixture.txt", payload)
    aligned = directory / "aligned.apk"
    run(TOOLS / "zipalign", "-f", "4", unsigned, aligned)
    apk = directory / "fixture.apk"
    run(TOOLS / "apksigner", "sign", "--ks", key, "--ks-key-alias", "qa",
        "--ks-pass", "pass:" + PASS, "--key-pass", "pass:" + PASS,
        "--out", apk, aligned)
    preset = directory / "preset.cfg"
    preset.write_text(f'''[preset.0.options]
package/unique_name="{PACKAGE}"
package/name="TARVOKA QA"
version/code={version}
version/name="0.{version}"
''', encoding="utf-8")
    cert_output = run(TOOLS / "apksigner", "verify", "--print-certs", apk)
    certificates = "\n".join(
        row for row in cert_output.splitlines()
        if re.match(r"^Signer #[0-9]+ certificate SHA-256 digest:", row))
    badging = run(TOOLS / "aapt", "dump", "badging", apk)
    xmltree = run(TOOLS / "aapt", "dump", "xmltree", apk, "AndroidManifest.xml")
    env = {"GITHUB_EVENT_NAME": "pull_request", "GITHUB_RUN_ID": "1",
           "GITHUB_RUN_ATTEMPT": "1", "TARVOKA_SIGNING_MODE": "ephemeral"}
    # This fixture SHA is only a deterministic test identifier, not an actual commit.
    source = hashlib.sha1(name.encode()).hexdigest()
    try:
        receipt = build_receipt(apk, preset, badging, xmltree, certificates, env, source)
    except ValueError as error:
        # Public fixture diagnostics; no keystore content or credentials.
        raise ValueError(f"{name}: {error}\nSDK badging:\n{badging}\nSDK manifest:\n{xmltree}") from error
    receipt_path = directory / "receipt.json"
    receipt_path.write_text(json.dumps(receipt), encoding="utf-8")
    return apk, receipt_path, receipt


class SignedFixtures(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not os.environ.get("ANDROID_HOME") or not PLATFORM.is_file():
            raise RuntimeError("Android SDK platform 34 is required")
        for tool in ("aapt", "zipalign", "apksigner"):
            if not (TOOLS / tool).is_file():
                raise RuntimeError("Android build tool missing: " + tool)
        cls.tmp = tempfile.TemporaryDirectory(prefix="tarvoka-signed-fixture-")
        cls.addClassCleanup(cls.tmp.cleanup)
        root = Path(cls.tmp.name)
        first = root / "first.p12"
        other = root / "other.p12"
        create_key(first, "Disposable QA A")
        create_key(other, "Disposable QA B")
        cls.old = make_apk(root, "old", first, 2, "previous")
        cls.new = make_apk(root, "new", first, 3, "candidate")
        cls.same_version = make_apk(root, "same_version", first, 2, "different bytes")
        cls.other_key = make_apk(root, "other_key", other, 3, "other signer")
        cls.downgrade = make_apk(root, "downgrade", first, 1, "lower version")

    def invoke(self, previous, candidate):
        completed = subprocess.run(
            [sys.executable, str(CHECKER), "--old-apk", str(previous[0]),
             "--old-receipt", str(previous[1]), "--new-apk", str(candidate[0]),
             "--new-receipt", str(candidate[1])],
            capture_output=True, text=True, encoding="utf-8", timeout=30)
        report = json.loads(completed.stdout) if completed.stdout.strip() else None
        return completed.returncode, report, completed.stderr

    def assert_comparison(self, candidate, code, blocker=None):
        status, report, error = self.invoke(self.old, candidate)
        self.assertEqual(status, code, error)
        self.assertIsNotNone(report)
        self.assertEqual(report["metadata_compatible"], code == 0)
        self.assertEqual(report["blockers"], [blocker] if blocker else [])
        self.assertFalse(report["physical_installation_verified"])
        self.assertFalse(report["save_migration_verified"])
        return report

    def test_real_same_key_and_upgrade(self):
        self.assertEqual(self.old[2]["certificate_sha256"], self.new[2]["certificate_sha256"])
        report = self.assert_comparison(self.new, 0)
        self.assertFalse(report["same_apk_bytes"])
        self.assertFalse(report["same_version_code"])

    def test_real_same_key_and_same_version(self):
        report = self.assert_comparison(self.same_version, 0)
        self.assertTrue(report["same_version_code"])
        self.assertFalse(report["same_apk_bytes"])

    def test_real_different_key_rejected(self):
        self.assertNotEqual(self.old[2]["certificate_sha256"], self.other_key[2]["certificate_sha256"])
        self.assert_comparison(self.other_key, 1, "CERTIFICATE_CHANGED")

    def test_real_downgrade_rejected(self):
        self.assert_comparison(self.downgrade, 1, "VERSION_DOWNGRADE")

    def test_real_receipt_swap_rejected(self):
        mismatched = (self.new[0], self.same_version[1], self.same_version[2])
        status, report, error = self.invoke(self.old, mismatched)
        self.assertEqual(status, 2)
        self.assertIsNone(report)
        self.assertTrue("size" in error or "SHA-256" in error, error)


if __name__ == "__main__":
    unittest.main(verbosity=2)
