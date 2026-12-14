#!/usr/bin/env python3
"""Fixture tests: no claim of real release ELF or Android device validation."""
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile
import warnings

import prepare_arm64_safe_ui_template as prep
from install_android_safe_insets_lab import install

MANIFEST = b'''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application>
        <activity
            android:name=".GodotApp"
            android:exported="true" />
    </application>
</manifest>
'''
ACTIVITY = b'''package com.godot.game;
import android.os.Bundle;
public class GodotApp extends GodotActivity {
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
    }
}
'''
LIBS = {"libgodot_android.so":b"synthetic godot", "libc++_shared.so":b"synthetic libc"}
sha = lambda raw:hashlib.sha256(raw).hexdigest()


class PreparationTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.project = self.root/"game"
        self.project.mkdir()
        self.out = self.root/"evidence"
        self.out.mkdir()
        self.source = self.project/"tools/android/TarvokaSafeInsets.java"
        self.source.parent.mkdir(parents=True)
        self.source.write_text("public final class TarvokaSafeInsets {}")
        self.preset = self.project/"export_presets.cfg"
        self.preset.write_text("unchanged tracked preset")
        self.template = self.root/"template.zip"
        buf=io.BytesIO()
        with zipfile.ZipFile(buf,"w") as aar:
            for name,raw in LIBS.items():
                aar.writestr("jni/arm64-v8a/"+name,raw)
        self.members={prep.RELEASE:buf.getvalue(),prep.DEBUG:b"unchanged debug AAR",
                      "AndroidManifest.xml":MANIFEST,"src/com/godot/game/GodotApp.java":ACTIVITY,
                      "config.gradle":b"fixture config","gradlew":b"#!/bin/sh\n"}
        self.pins={n:sha(raw) for n,raw in LIBS.items()}
        self.rewrite()

    def rewrite(self):
        with zipfile.ZipFile(self.template,"w") as z:
            for name,data in self.members.items():
                z.writestr(name,data)
        self.receipt={"status":"PASS","native_pins":dict(self.pins),"prepared_sha256":prep.digest(self.template)}

    def prepare(self, installer=install):
        with patch.object(prep,"GODOT_PIN",self.pins["libgodot_android.so"]), patch.object(prep,"LIBC_PIN",self.pins["libc++_shared.so"]):
            return prep.prepare(self.project,self.template,self.receipt,self.out,installer)

    def test_exact_patch_and_aar_preservation(self):
        report=self.prepare()
        self.assertEqual(report["status"],"PASS")
        self.assertFalse(report["production_approved"])
        self.assertFalse(report["runtime_certified"])
        b=self.project/"android/build"
        for name in (prep.RELEASE,prep.DEBUG):
            self.assertEqual((b/name).read_bytes(),self.members[name])
        m=(b/"AndroidManifest.xml").read_text()
        self.assertIn('android:enableOnBackInvokedCallback="true"',m)
        self.assertEqual(m.count('org.godotengine.plugin.v2.TarvokaSafeInsets'),1)
        self.assertIn("GodotApp.super.onBackPressed();",(b/"src/com/godot/game/GodotApp.java").read_text())
        self.assertEqual((b/"src/com/godot/game/TarvokaSafeInsets.java").read_bytes(),self.source.read_bytes())
        self.assertEqual((b.parent/".build_version").read_text(),"4.3.stable\n")
        self.assertEqual(self.preset.read_text(),"unchanged tracked preset")
        self.assertEqual(json.loads((self.out/"safe-insets.json").read_text())["source_sha256"],sha(self.source.read_bytes()))

    def test_wrong_template_hash_and_native_pin_rejected(self):
        self.receipt["prepared_sha256"]="0"*64
        with self.assertRaisesRegex(ValueError,"Wrong prepared"):
            self.prepare()
        self.rewrite()
        self.receipt["native_pins"]["libgodot_android.so"]="0"*64
        with self.assertRaisesRegex(ValueError,"Wrong independently"):
            self.prepare()
        self.assertFalse((self.project/"android").exists())

    def test_native_byte_change_rolls_back(self):
        self.members[prep.RELEASE]=self.aar_with_libc(b"modified libc")
        self.rewrite()
        with self.assertRaisesRegex(ValueError,"native bytes differ"):
            self.prepare()
        self.assertFalse((self.project/"android").exists())

    def aar_with_libc(self, libc, duplicate=False):
        buf=io.BytesIO()
        with zipfile.ZipFile(buf,"w") as aar:
            aar.writestr("jni/arm64-v8a/libgodot_android.so",LIBS["libgodot_android.so"])
            if duplicate:
                aar.writestr("jni/arm64-v8a/libc++_shared.so",b"shadowed native")
            with warnings.catch_warnings():
                warnings.simplefilter("ignore",UserWarning)
                aar.writestr("jni/arm64-v8a/libc++_shared.so",libc)
        return buf.getvalue()

    def test_forged_matching_libc_pin_rejected(self):
        changed=b"foreign libc"
        self.members[prep.RELEASE]=self.aar_with_libc(changed)
        self.rewrite()
        self.receipt["native_pins"]["libc++_shared.so"]=sha(changed)
        with self.assertRaisesRegex(ValueError,"Wrong independently"):
            self.prepare()
        self.assertFalse((self.project/"android").exists())

    def test_duplicate_native_member_rejected(self):
        self.members[prep.RELEASE]=self.aar_with_libc(LIBS["libc++_shared.so"],duplicate=True)
        self.rewrite()
        with self.assertRaisesRegex(ValueError,"Duplicate or invalid ZIP inventory"):
            self.prepare()
        self.assertFalse((self.project/"android").exists())

    def test_dangling_receipt_symlink_rejected_before_extraction(self):
        link=self.out/"safe-insets.json"
        link.symlink_to(self.out/"nonexistent")
        with self.assertRaisesRegex(ValueError,"existing adapter"):
            self.prepare()
        self.assertTrue(link.is_symlink())
        self.assertFalse((self.project/"android").exists())

    def test_malformed_receipt_rejected(self):
        for malformed in (None,[],{"status":"PASS"}):
            self.receipt=malformed
            with self.assertRaisesRegex(ValueError,"Wrong prepared"):
                self.prepare()
        self.assertFalse((self.project/"android").exists())

    def test_unsafe_zip_member_rejected(self):
        self.members["../escape"]=b"no"
        self.rewrite()
        with self.assertRaisesRegex(ValueError,"Unsafe ZIP entry"):
            self.prepare()
        self.assertFalse((self.project/"android").exists())
        self.assertFalse((self.project/"escape").exists())

    def test_wrong_activity_anchor_rolls_back(self):
        self.members["src/com/godot/game/GodotApp.java"]=b"wrong"
        self.rewrite()
        with self.assertRaises(ValueError):
            self.prepare()
        self.assertFalse((self.project/"android").exists())
        self.assertFalse((self.out/"safe-insets.json").exists())

    def test_existing_android_or_evidence_preserved(self):
        android=self.project/"android"
        android.mkdir()
        (android/"foreign").write_text("keep")
        with self.assertRaisesRegex(ValueError,"existing Android"):
            self.prepare()
        self.assertEqual((android/"foreign").read_text(),"keep")
        (android/"foreign").unlink()
        android.rmdir()
        receipt=self.out/"safe-insets.json"
        receipt.write_text("keep")
        with self.assertRaisesRegex(ValueError,"existing adapter"):
            self.prepare()
        self.assertEqual(receipt.read_text(),"keep")

    def test_failed_install_preserves_foreign_receipt(self):
        def fail(project,out):
            out.write_text("foreign evidence")
            raise ValueError("simulated collision")
        with self.assertRaisesRegex(ValueError,"simulated collision"):
            self.prepare(fail)
        self.assertFalse((self.project/"android").exists())
        self.assertEqual((self.out/"safe-insets.json").read_text(),"foreign evidence")


if __name__=="__main__":
    unittest.main(verbosity=2)
