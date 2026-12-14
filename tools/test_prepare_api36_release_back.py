import unittest
from prepare_api36_release_back import compare_manifest,activity_patch

OLD=b'''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
<application android:allowBackup="false"><activity android:name="com.godot.game.GodotApp" android:exported="true"/></application></manifest>'''
NEW=OLD.replace(b'android:exported="true"',b'android:exported="true" android:enableOnBackInvokedCallback="true"')

class Tests(unittest.TestCase):
    def test_only_launcher_flag(self):
        self.assertTrue(compare_manifest(OLD,NEW))
    def test_wrong_flag_or_unrelated_change(self):
        for bad in (OLD,NEW.replace(b'Callback="true"',b'Callback="false"'),
                    NEW.replace(b'allowBackup="false"',b'allowBackup="true"'),
                    NEW.replace(b'<application ',b'<application android:enableOnBackInvokedCallback="true" '),
                    NEW.replace(b'com.godot.game.GodotApp',b'com.example.Other')):
            with self.subTest(bad=bad),self.assertRaises(ValueError):compare_manifest(OLD,bad)
    def test_unknown_launcher_source_rejected(self):
        with self.assertRaisesRegex(ValueError,"tested stock template"):
            activity_patch(b"unknown")
if __name__=="__main__":unittest.main(verbosity=2)
