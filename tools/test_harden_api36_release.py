import tempfile
import unittest
from pathlib import Path
import xml.etree.ElementTree as ET
from harden_api36_release import patch_manifest, prepare, compare_manifest, PATHS
from audit_api36_manifest import paths

ORIGINAL=b'''<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools">
  <application android:allowBackup="false">
    <profileable
        android:shell="true"
        android:enabled="true"
        tools:targetApi="29" />
    <activity android:name=".Game"/>
  </application>
</manifest>
'''

class HardeningTests(unittest.TestCase):
    def test_only_profile_removed(self):
        new=patch_manifest(ORIGINAL)
        self.assertTrue(compare_manifest(ORIGINAL,new))
        self.assertIn(b'android:allowBackup="false"',new)
    def test_anchor_drift(self):
        for bad in (ORIGINAL.replace(b'android:shell="true"',b'android:shell="false"'),patch_manifest(ORIGINAL)):
            with self.assertRaises(ValueError):patch_manifest(bad)
    def test_other_final_manifest_change_denied(self):
        with self.assertRaises(ValueError):
            compare_manifest(ORIGINAL,patch_manifest(ORIGINAL).replace(b'allowBackup="false"',b'allowBackup="true"'))
    def test_overlay_exact_and_refusal(self):
        with tempfile.TemporaryDirectory() as t:
            b=Path(t);(b/"AndroidManifest.xml").write_bytes(ORIGINAL)
            r=prepare(b)
            p=b/"res/xml/godot_provider_paths.xml"
            self.assertEqual(p.read_text(),PATHS)
            self.assertEqual(paths(ET.fromstring(PATHS)),[{"type":"files-path","name":"exports","path":"exports/","broad_scope_review":False}])
            self.assertFalse(r["production_approved"])
            with self.assertRaises(ValueError):prepare(b)
    def test_existing_overlay_keeps_original(self):
        with tempfile.TemporaryDirectory() as t:
            b=Path(t);m=b/"AndroidManifest.xml";m.write_bytes(ORIGINAL)
            p=b/"res/xml/godot_provider_paths.xml";p.parent.mkdir(parents=True);p.write_text("existing")
            with self.assertRaises(ValueError):prepare(b)
            self.assertEqual(m.read_bytes(),ORIGINAL);self.assertEqual(p.read_text(),"existing")
if __name__=="__main__":unittest.main(verbosity=2)
