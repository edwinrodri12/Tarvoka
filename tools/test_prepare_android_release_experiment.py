"""Pure preset generation tests; no Godot or Android build."""
from pathlib import Path
import tempfile
import unittest
from prepare_android_release_experiment import generate, main

SOURCE = '''[preset.0]

name="Android"
platform="Android"
runnable=true
export_path="build/TARVOKA-debug.apk"
exclude_filter="tests/*,tools/*"

[preset.0.options]

custom_template/debug=""
custom_template/release=""
gradle_build/use_gradle_build=false
gradle_build/gradle_build_directory=""
gradle_build/android_source_template=""
gradle_build/compress_native_libraries=false
gradle_build/export_format=0
architectures/arm64-v8a=true
architectures/x86_64=false
version/code=1
version/name="0.1.0"
package/unique_name="com.edwinrodri12.tarvoka"
package/signed=true
'''


def render(source=SOURCE, **kwargs):
    options = dict(target=36, minimum=23, version=2, format="aab")
    options.update(kwargs)
    return generate(source, **options)


class PresetTests(unittest.TestCase):
    def test_bundle_and_preserved_resources(self):
        result = render()
        for line in ('name="Android Release Experiment"',
                     'export_path="build/TARVOKA-experiment.aab"',
                     'gradle_build/use_gradle_build=true',
                     'gradle_build/target_sdk="36"',
                     'gradle_build/min_sdk="23"',
                     'gradle_build/export_format=1',
                     'version/code=2', 'runnable=false',
                     'exclude_filter="tests/*,tools/*"',
                     'package/unique_name="com.edwinrodri12.tarvoka"'):
            self.assertIn(line, result.splitlines())
        self.assertIn("version/code=1", SOURCE)

    def test_apk_mode(self):
        result = render(format="apk")
        self.assertIn("gradle_build/export_format=0", result)
        self.assertIn('export_path="build/TARVOKA-experiment.apk"', result)

    def test_sdk_and_version_fail_closed(self):
        for args in ({"target": 35}, {"minimum": 37}, {"minimum": 20},
                     {"version": 1}, {"version": 0}, {"version": 2100000001}):
            with self.subTest(args=args), self.assertRaises(ValueError):
                render(**args)

    def test_extra_presets_rejected(self):
        with self.assertRaisesRegex(ValueError, "one source"):
            render(SOURCE + "\n[preset.1]\n")

    def test_identity_rejected(self):
        with self.assertRaisesRegex(ValueError, "identity"):
            render(SOURCE.replace("com.edwinrodri12.tarvoka", "com.example.other"))

    def test_no_signing_credentials_copied(self):
        with self.assertRaisesRegex(ValueError, "signing credentials"):
            render(SOURCE + 'keystore/release_password="fixture"\n')

    def test_replace_existing_sdk_without_duplicate(self):
        result = render(SOURCE + 'gradle_build/target_sdk="34"\n')
        self.assertEqual(result.count("gradle_build/target_sdk="), 1)
        self.assertIn('gradle_build/target_sdk="36"', result)

    def test_duplicate_key_rejected(self):
        with self.assertRaisesRegex(ValueError, "duplicate"):
            render(SOURCE + 'gradle_build/export_format=0\n')

    def test_arm64_required(self):
        with self.assertRaisesRegex(ValueError, "ARM64"):
            render(SOURCE.replace("architectures/arm64-v8a=true",
                                  "architectures/arm64-v8a=false"))

    def test_custom_template_removed(self):
        result = render(SOURCE.replace('custom_template/debug=""',
                                       'custom_template/debug="res://old.apk"'))
        self.assertIn('custom_template/debug=""', result)
        self.assertNotIn("old.apk", result)


if __name__ == "__main__":
    unittest.main()
