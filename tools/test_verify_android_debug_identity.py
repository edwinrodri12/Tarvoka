"""Synthetic parser fixtures; never evidence of a real APK export."""
import hashlib
import pathlib
import tempfile
import unittest
import warnings
import zipfile

from verify_android_debug_identity import build_receipt

PACKAGE = 'com.edwinrodri12.tarvoka'
ACTIVITY = PACKAGE + '.GodotApp'
PRESET = '''[preset.0.options]
package/unique_name="com.edwinrodri12.tarvoka"
package/name="TARVOKA"
version/code=1
version/name="0.1.0"
'''
BADGING = f"package: name='{PACKAGE}' versionCode='1' versionName='0.1.0' compileSdkVersion='34'\napplication-label:'TARVOKA'\nlaunchable-activity: name='{ACTIVITY}' label='TARVOKA' icon=''\n"
XML = '''N: android=http://schemas.android.com/apk/res/android
  E: manifest (line=2)
    E: application (line=14)
      E: activity (line=24)
        A: android:name(0x01010003)=".GodotApp" (Raw: ".GodotApp")
        A: android:exported(0x01010010)=(type 0x12)0xffffffff
        A: android:screenOrientation(0x0101001e)=(type 0x10)0x0
        E: intent-filter (line=36)
          E: action (line=37)
            A: android:name(0x01010003)="android.intent.action.MAIN"
      E: activity (line=40)
        A: android:name(0x01010003)=".OtherActivity"
        A: android:screenOrientation(0x0101001e)=(type 0x10)0x1
'''
CERT = 'Signer #1 certificate SHA-256 digest: ' + 'a' * 64 + '\n'
ENV = {'GITHUB_EVENT_NAME': 'pull_request', 'GITHUB_REF': 'refs/pull/1/merge',
       'GITHUB_RUN_ID': '123', 'GITHUB_RUN_ATTEMPT': '1', 'TARVOKA_SIGNING_MODE': 'ephemeral'}
SHA = 'b' * 40
MANIFEST = 'AndroidManifest.xml'
LIB = 'lib/arm64-v8a/libgodot_android.so'


class IdentityFixtures(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = pathlib.Path(self.tmp.name)
        self.apk = root / 'fixture.apk'
        self.preset = root / 'export_presets.cfg'
        self.preset.write_text(PRESET)
        self.make_zip([MANIFEST, LIB])

    def make_zip(self, names):
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with zipfile.ZipFile(self.apk, 'w') as z:
                for name in names:
                    z.writestr(name, 'synthetic')

    def receipt(self, **overrides):
        values = dict(apk=self.apk, preset_path=self.preset, badging=BADGING,
                      xmltree=XML, cert_text=CERT, env=ENV, source_commit=SHA)
        values.update(overrides)
        return build_receipt(**values)

    def test_valid_relative_activity(self):
        receipt = self.receipt()
        self.assertEqual(receipt['launch_activity'], ACTIVITY)
        self.assertEqual(receipt['launch_orientation'], 'landscape')
        self.assertEqual(receipt['apk_sha256'], hashlib.sha256(self.apk.read_bytes()).hexdigest())
        self.assertFalse(receipt['physical_android_validation'])
        self.assertEqual(receipt['debug_signing_mode'], 'ephemeral')

    def test_valid_persistent_main_dispatch(self):
        receipt = self.receipt(env={**ENV, 'GITHUB_EVENT_NAME': 'workflow_dispatch',
                                   'GITHUB_REF': 'refs/heads/main', 'TARVOKA_SIGNING_MODE': 'persistent'})
        self.assertEqual(receipt['debug_signing_mode'], 'persistent')

    def test_valid_fully_qualified_activity(self):
        self.assertEqual(self.receipt(xmltree=XML.replace('".GodotApp"', f'"{ACTIVITY}"'))['launch_activity'], ACTIVITY)

    def test_reject_package(self):
        with self.assertRaises(ValueError):
            self.receipt(badging=BADGING.replace(PACKAGE, 'wrong.game'))

    def test_reject_version(self):
        with self.assertRaises(ValueError):
            self.receipt(badging=BADGING.replace("versionCode='1'", "versionCode='2'"))

    def test_reject_label(self):
        with self.assertRaises(ValueError):
            self.receipt(badging=BADGING.replace("application-label:'TARVOKA'", "application-label:'Other'"))

    def test_reject_missing_launchable_activity(self):
        with self.assertRaises(ValueError):
            self.receipt(badging=BADGING.split('launchable-activity:')[0])

    def test_reject_wrong_activity(self):
        with self.assertRaises(ValueError):
            self.receipt(badging=BADGING.replace(ACTIVITY, PACKAGE + '.OtherActivity'))

    def test_reject_portrait(self):
        with self.assertRaises(ValueError):
            self.receipt(xmltree=XML.replace('(type 0x10)0x0', '(type 0x10)0x1'))

    def test_reject_sensor_landscape(self):
        with self.assertRaises(ValueError):
            self.receipt(xmltree=XML.replace('(type 0x10)0x0', '(type 0x10)0x6'))

    def test_reject_nonexported(self):
        with self.assertRaises(ValueError):
            self.receipt(xmltree=XML.replace('0xffffffff', '0x0'))

    def test_reject_wrong_abi(self):
        self.make_zip([MANIFEST, LIB, 'lib/x86/libgodot_android.so'])
        with self.assertRaises(ValueError):
            self.receipt()

    def test_reject_missing_runtime(self):
        self.make_zip([MANIFEST, 'lib/arm64-v8a/other.so'])
        with self.assertRaises(ValueError):
            self.receipt()

    def test_reject_missing_manifest(self):
        self.make_zip([LIB])
        with self.assertRaises(ValueError):
            self.receipt()

    def test_reject_duplicate_path(self):
        self.make_zip([MANIFEST, LIB, LIB])
        with self.assertRaises(ValueError):
            self.receipt()

    def test_reject_nested_library(self):
        self.make_zip([MANIFEST, LIB, 'lib/arm64-v8a/nested/other.so'])
        with self.assertRaises(ValueError):
            self.receipt()

    def test_reject_missing_certificate(self):
        with self.assertRaises(ValueError):
            self.receipt(cert_text='')

    def test_reject_duplicate_certificate(self):
        with self.assertRaises(ValueError):
            self.receipt(cert_text=CERT + CERT)

    def test_reject_additional_signer(self):
        with self.assertRaisesRegex(ValueError, 'exactly one'):
            self.receipt(cert_text=CERT + 'Signer #2 certificate SHA-256 digest: ' + 'c' * 64 + '\n')

    def test_reject_nonprimary_signer(self):
        with self.assertRaisesRegex(ValueError, 'non-primary'):
            self.receipt(cert_text=CERT.replace('#1', '#2'))

    def test_reject_malformed_additional_signer(self):
        with self.assertRaisesRegex(ValueError, 'exactly one'):
            self.receipt(cert_text=CERT + 'Signer #2 certificate SHA-256 digest: invalid\n')

    def test_reject_truncated_primary_fingerprint(self):
        with self.assertRaisesRegex(ValueError, 'Invalid'):
            self.receipt(cert_text=CERT[:-5] + '\n')

    def test_normalize_uppercase_fingerprint(self):
        self.assertEqual(self.receipt(cert_text=CERT.replace('a' * 64, 'A' * 64))['certificate_sha256'], 'a' * 64)

    def test_source_stamp_is_not_an_apk_signer(self):
        self.assertEqual(self.receipt(cert_text=CERT + 'Source Stamp certificate SHA-256 digest: ' + 'd' * 64 + '\n')['certificate_sha256'], 'a' * 64)

    def test_expected_signing_certificate_matches(self):
        receipt = self.receipt(expected_certificate_sha256='a' * 64)
        self.assertEqual(receipt['certificate_sha256'], 'a' * 64)
        self.assertEqual(receipt, self.receipt())

    def test_reject_unexpected_signing_certificate(self):
        for mode in ('ephemeral', 'persistent'):
            env = {**ENV, 'GITHUB_EVENT_NAME': 'workflow_dispatch',
                   'GITHUB_REF': 'refs/heads/main', 'TARVOKA_SIGNING_MODE': mode}
            with self.subTest(mode=mode), self.assertRaisesRegex(ValueError, 'differs from the prepared'):
                self.receipt(env=env, expected_certificate_sha256='b' * 64)

    def test_reject_malformed_expected_fingerprint(self):
        for expected in ('', 'a' * 63, 'z' * 64, 'A' * 64, True, 'a' * 64 + '\n'):
            with self.subTest(expected=expected), self.assertRaisesRegex(ValueError, 'Invalid expected'):
                self.receipt(expected_certificate_sha256=expected)

    def test_reject_unknown_signing_mode(self):
        with self.assertRaises(ValueError):
            self.receipt(env={**ENV, 'TARVOKA_SIGNING_MODE': 'unknown'})

    def test_reject_persistent_pr(self):
        with self.assertRaises(ValueError):
            self.receipt(env={**ENV, 'TARVOKA_SIGNING_MODE': 'persistent'})

    def test_reject_persistent_other_branch(self):
        with self.assertRaises(ValueError):
            self.receipt(env={**ENV, 'GITHUB_EVENT_NAME': 'workflow_dispatch',
                              'GITHUB_REF': 'refs/heads/other', 'TARVOKA_SIGNING_MODE': 'persistent'})

    def test_reject_invalid_source_commit(self):
        with self.assertRaises(ValueError):
            self.receipt(source_commit='not-a-sha')


if __name__ == '__main__':
    unittest.main(verbosity=2)
