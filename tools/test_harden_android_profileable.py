import unittest
import xml.etree.ElementTree as ET

from harden_android_profileable import strip_profileable, semantic, EXPECTED, ANDROID
from audit_api36_manifest import projection, RELEASE_LAB

FIXTURE=b'''<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools">
    <application android:allowBackup="false">
        <profileable
            android:shell="true"
            android:enabled="true"
            tools:targetApi="29" />
        <activity android:name=".GodotApp" android:exported="true"/>
    </application>
</manifest>
'''


class ProfileHardeningTests(unittest.TestCase):
    def test_exact_removal_preserves_other_structure(self):
        out=strip_profileable(FIXTURE)
        self.assertNotIn(b"<profileable",out)
        old=ET.fromstring(FIXTURE);old.find("application").remove(old.find("application/profileable"))
        self.assertEqual(semantic(old),semantic(ET.fromstring(out)))
        self.assertIn(b'android:allowBackup="false"',out)
        self.assertIn(b'android:name=".GodotApp"',out)

    def test_mutations_and_unknown_profile_denied(self):
        for raw in (FIXTURE.replace(b'android:shell="true"',b'android:shell="false"'),
                    FIXTURE.replace(b'tools:targetApi="29"',b'tools:targetApi="30"'),
                    FIXTURE.replace(b'<activity',b'<profileable android:shell="true"/><activity'),
                    FIXTURE.replace(b'<profileable',b'<notProfileable'),
                    b'<!DOCTYPE manifest>'+FIXTURE):
            with self.subTest(raw=raw),self.assertRaises((ValueError,ET.ParseError)):
                strip_profileable(raw)
        with self.assertRaisesRegex(ValueError,"Unknown manifest profile"):
            projection(ET.Element("manifest",{"package":RELEASE_LAB}),"guess")

    def test_second_patch_refused(self):
        with self.assertRaisesRegex(ValueError,"Expected one stock"):
            strip_profileable(strip_profileable(FIXTURE))

    def test_other_comments_and_policy_unchanged(self):
        original=FIXTURE.replace(b'<activity',b'<!-- keep provider and navigation policy -->\n        <activity')
        self.assertIn(b'<!-- keep provider and navigation policy -->',strip_profileable(original))


if __name__=="__main__":
    unittest.main(verbosity=2)
