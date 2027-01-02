import tempfile
import unittest
import zipfile
from pathlib import Path

from prepare_android_api36_lab import LAB_ID, GRADLE_SHA, checked_entries, config, preset, replace_aar, wrapper

CONFIG = """ext.versions = [
    androidGradlePlugin: '8.2.0',
    compileSdk         : 34,
    minSdk             : 21,
    targetSdk          : 34,
    kotlinVersion      : '1.9.20',
    buildTools         : '34.0.0',
    ndkVersion         : '23.2.8568313',
    javaVersion        : JavaVersion.VERSION_17
]
ext.shouldNotStrip = { ->
    return isAndroidStudio() || project.hasProperty("doNotStrip")
}
"""
PRESET = """[preset.0]
name="Android"
export_path="build/TARVOKA-debug.apk"
[preset.0.options]
gradle_build/use_gradle_build=false
gradle_build/export_format=0
gradle_build/compress_native_libraries=false
package/unique_name="com.edwinrodri12.tarvoka"
package/name="TARVOKA"
package/signed=true
architectures/arm64-v8a=true
architectures/armeabi-v7a=false
architectures/x86=false
architectures/x86_64=false
"""

class Api36LabTests(unittest.TestCase):
    def test_config_exact_upstream_anchors(self):
        s = config(CONFIG)
        for token in ("'8.10.1'", "'2.2.20'", "compileSdk: 36", "targetSdk: 36", "'36.0.0'", "'28.1.13356709'"):
            self.assertIn(token, s)
        self.assertIn("minSdk             : 21", s)
        self.assertIn("ext.shouldNotStrip = { ->\n    return true\n}", s)
        with self.assertRaises(ValueError):
            config(CONFIG.replace('project.hasProperty("doNotStrip")', "false"))
        with self.assertRaises(ValueError):
            config(CONFIG.replace("8.2.0", "8.3.0"))
        with self.assertRaises(ValueError):
            config(CONFIG + CONFIG)
    def test_wrapper_pin(self):
        s = wrapper("distributionUrl=https\\://services.gradle.org/distributions/gradle-8.2-bin.zip\n")
        self.assertIn("gradle-8.11.1-bin.zip", s)
        self.assertIn(GRADLE_SHA, s)
        with self.assertRaises(ValueError):
            wrapper(s)
    def test_lab_preset_isolated(self):
        s = preset(PRESET)
        self.assertIn('package/unique_name="'+LAB_ID+'"', s)
        self.assertIn('gradle_build/target_sdk="36"', s)
        self.assertIn("gradle_build/export_format=1", s)
        self.assertIn("gradle_build/compress_native_libraries=true", s)
        self.assertIn("package/signed=false", s)
        self.assertNotIn('package/unique_name="com.edwinrodri12.tarvoka"', s)
    def test_preset_drift_rejected(self):
        for s in (PRESET.replace("arm64-v8a=true","arm64-v8a=false"),
                  PRESET + '\ngradle_build/target_sdk="35"\n',
                  PRESET + '\nkeystore/release="private.jks"\n', PRESET + "\n[preset.1]\n"):
            with self.subTest(s=s),self.assertRaises(ValueError):
                preset(s)
    def test_zip_paths(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)/"test.zip"
            for n in ("../bad","/absolute","x/../../bad","x\\bad"):
                with zipfile.ZipFile(p,"w") as z:
                    z.writestr(n,b"x")
                with zipfile.ZipFile(p) as z, self.assertRaises(ValueError):
                    checked_entries(z)
    def test_replace_aar_preserves_other_payload(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)/"test.aar"
            with zipfile.ZipFile(p,"w") as z:
                z.writestr("jni/arm64-v8a/libgodot_android.so",b"old1")
                z.writestr("jni/arm64-v8a/libc++_shared.so",b"old2")
                z.writestr("classes.jar",b"unchanged")
                z.writestr("jni/x86_64/libgodot_android.so",b"other abi")
            r = replace_aar(p,{"libgodot_android.so":b"new1","libc++_shared.so":b"new2"})
            self.assertEqual(r["unchanged"],2)
            with zipfile.ZipFile(p) as z:
                self.assertEqual(z.read("classes.jar"),b"unchanged")
                self.assertEqual(z.read("jni/x86_64/libgodot_android.so"),b"other abi")
                self.assertEqual(z.read("jni/arm64-v8a/libgodot_android.so"),b"new1")
    def test_wrong_aar_inventory(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)/"test.aar"
            with zipfile.ZipFile(p,"w") as z:
                z.writestr("classes.jar",b"x")
            with self.assertRaises(ValueError):
                replace_aar(p,{"libgodot_android.so":b"new"})

if __name__ == "__main__":
    unittest.main(verbosity=2)
