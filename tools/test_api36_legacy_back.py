import unittest
from prepare_android_api36_x86 import legacy_back_manifest, verify_back_tree

XML=b'''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <application>
    <activity
        android:name=".GodotApp"
        android:exported="true"/>
  </application>
</manifest>'''
TREE='''E: manifest (line=1)
  E: application (line=2)
    E: activity (line=3)
      A: android:name(0x01010003)="com.godot.game.GodotApp"
      A: android:enableOnBackInvokedCallback(0x0101066c)=(type 0x12)0x0
      E: intent-filter (line=4)
'''

class BackCompatibilityTests(unittest.TestCase):
    def test_exact_activity(self):
        p=legacy_back_manifest(XML)
        self.assertIn(b'android:enableOnBackInvokedCallback="false"',p)
        self.assertIn(b'android:exported="true"',p)
    def test_drift_rejected(self):
        for bad in (XML.replace(b".GodotApp",b".Other"),legacy_back_manifest(XML)):
            with self.assertRaises(ValueError):legacy_back_manifest(bad)
    def test_packaged_tree(self):
        self.assertTrue(verify_back_tree(TREE))
        for bad in (TREE.replace("0x12)0x0","0x12)0xffffffff"),TREE.replace("GodotApp","Other"),
                    TREE.replace("E: activity","E: service"),TREE.replace("android:enableOnBackInvokedCallback","android:other")):
            with self.assertRaises(ValueError):verify_back_tree(bad)
if __name__=="__main__":unittest.main(verbosity=2)
