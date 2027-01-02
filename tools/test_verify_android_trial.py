"""Parser and ADB transcript tests only. These fixtures provide no device evidence."""
import unittest
from unittest.mock import patch

import verify_android_trial as trial
from test_verify_android_debug_identity import XML

BADGING = f"""package: name='{trial.PACKAGE}' versionCode='1' versionName='0.1.0'
sdkVersion:'21'
targetSdkVersion:'34'
application-label:'TARVOKA QA'
launchable-activity: name='{trial.ACTIVITY}'
native-code: 'arm64-v8a'
"""
MANIFEST = XML.replace(".GodotApp", trial.ACTIVITY)
SHA = "b"*64
RESUMED = f"mResumedActivity: ActivityRecord{{abc u0 {trial.PACKAGE}/{trial.ACTIVITY} t1}}"


class TrialTests(unittest.TestCase):
    def test_identity(self):
        result = trial.manifest(BADGING, MANIFEST)
        self.assertEqual(result["orientation"], "landscape")
        self.assertEqual(result["targetSdkVersion"], 34)

    def test_separate_evolution_identity(self):
        variant = BADGING.replace(".playableqa", ".playableqa.evolution").replace(" QA", " Evolución")
        self.assertEqual(trial.manifest(variant, MANIFEST, evolution=True)["package"], trial.PACKAGE + ".evolution")
        with self.assertRaises(ValueError):
            trial.manifest(variant, MANIFEST)
        with self.assertRaises(ValueError):
            trial.manifest(BADGING, MANIFEST, evolution=True)

    def test_no_production_or_debug_builds(self):
        for text in (BADGING.replace(".playableqa", ""), BADGING.replace(" QA", ""),
                     BADGING+"application-debuggable\n", BADGING+"uses-permission: name='x'\n",
                     BADGING.replace("arm64-v8a", "x86"), BADGING+BADGING):
            with self.subTest(text=text), self.assertRaises(ValueError):
                trial.manifest(text, MANIFEST)

    def test_only_the_network_permission(self):
        element = "\n    E: uses-permission (line=20)\n"
        row = trial.PERMISSION+"\n"
        self.assertEqual(trial.manifest(BADGING+row, MANIFEST+element)["targetSdkVersion"], 34)
        for badging, xml in ((BADGING+row, MANIFEST), (BADGING, MANIFEST+element), (BADGING+row*2, MANIFEST+element*2),
                             (BADGING+row.replace("INTERNET", "CAMERA"), MANIFEST+element),
                             (BADGING+row+"uses-permission: name='android.permission.CAMERA'\n", MANIFEST+element*2)):
            with self.subTest(badging=badging), self.assertRaises(ValueError):
                trial.manifest(badging, xml)

    def test_xml_flags(self):
        for flag in ("E: uses-permission-sdk-23", "A: android:testOnly(0x1)=(type 0x12)0xffffffff",
                     "A: android:debuggable(0x1)=(type 0x12)0x1"):
            with self.subTest(flag=flag), self.assertRaises(ValueError):
                trial.manifest(BADGING, MANIFEST+flag)

    def transcript(self, file="package:/data/app/~~hash/app==/base.apk", digest=SHA, page="16384",
                   pid="123", activity=RESUMED, last="123"):
        with patch.object(trial, "run", side_effect=[file, digest+"  base.apk", page, pid, activity, last]) as calls:
            receipt = trial.observe("qa123", SHA)
            self.assertTrue(all(c.args[:4]==("adb", "-s", "qa123", "shell") for c in calls.call_args_list))
            return receipt

    def test_page_measurement(self):
        for page in ("4096", "16384"):
            self.assertEqual(self.transcript(page=page)["kernel_page_bytes"], int(page))

    def test_no_stale_or_foreign_observations(self):
        for args in ({"file":"package:/data/app/a/base.apk\npackage:/data/app/a/config.apk"},
                     {"file":"package:/data/app/x;command/base.apk"}, {"digest":"c"*64}, {"page":"0"},
                     {"pid":""}, {"last":"42"}, {"activity":RESUMED.replace("mResumedActivity","mLastPausedActivity")},
                     {"activity":RESUMED.replace(".playableqa","")}):
            with self.subTest(args=args), self.assertRaises(ValueError):
                self.transcript(**args)


if __name__ == "__main__":
    unittest.main()
