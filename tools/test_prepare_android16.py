#!/usr/bin/env python3
"""The anchors of prepare_android16.py against the texts of Godot 4.3."""
from pathlib import Path
import unittest

import prepare_android16 as tool

MANIFEST = '''<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="x">
        <activity
            android:name=".GodotApp"
            android:exported="true" />
    </application>
</manifest>
'''
ACTIVITY = '''package com.godot.game;

import android.os.Bundle;

public class GodotApp extends GodotActivity {
	@Override
	public void onCreate(Bundle savedInstanceState) {
		super.onCreate(savedInstanceState);
	}
}
'''


class Android16(unittest.TestCase):
    def setUp(self):
        self.source = (Path(__file__).resolve().parents[1] / "export_presets.cfg").read_text(encoding="utf-8")

    def test_variants(self):
        for name, v in tool.VARIANTS.items():
            lines = tool.preset(self.source, name).splitlines()
            self.assertIn('package/unique_name="%s"' % v["package"], lines)
            self.assertIn("gradle_build/export_format=" + v["format"], lines)
            self.assertIn('gradle_build/target_sdk="36"', lines)
            on = [x for x in lines if x.startswith("architectures/") and x.endswith("=true")]
            self.assertEqual(on, ["architectures/%s=true" % v["arch"]])

    def test_only_the_store_bundle_has_the_final_identity(self):
        self.assertEqual([n for n, v in tool.VARIANTS.items() if v["package"] == tool.PACKAGE], ["aab"])

    def test_preset_with_a_key_is_refused(self):
        with self.assertRaises(ValueError):
            tool.preset(self.source + '\nkeystore/release="/x"\n', "aab")

    def test_back(self):
        text = tool.back_manifest(MANIFEST)
        self.assertEqual(text.count('android:enableOnBackInvokedCallback="true"'), 1)
        self.assertRaises(ValueError, tool.back_manifest, text)
        java = tool.back_activity(ACTIVITY)
        self.assertEqual(java.count("GodotApp.super.onBackPressed();"), 1)
        self.assertRaises(ValueError, tool.back_activity, java)

    def test_return_from_background(self):
        java = tool.surface_activity(tool.back_activity(ACTIVITY))
        self.assertEqual(java.count("SurfaceGuard.watch(getWindow().getDecorView());"), 1)
        self.assertEqual(java.count("{"), java.count("}"))
        self.assertRaises(ValueError, tool.surface_activity, java)
        guard = (Path(tool.__file__).resolve().parent / "android" / "SurfaceGuard.java").read_text(encoding="utf-8")
        self.assertTrue(guard.startswith("package com.godot.game;"))


if __name__ == "__main__":
    unittest.main()