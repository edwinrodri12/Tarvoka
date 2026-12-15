#!/usr/bin/env python3
"""Real isolated filesystem regression for the safe-insets lab installer."""
import hashlib
import json
import os
from pathlib import Path
import stat
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import install_android_safe_insets_lab as installer

MANIFEST = b'''<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="TARVOKA">
        <activity android:name=".GodotApp" android:exported="true" />
    </application>
</manifest>
'''
JAVA = b"package com.godot.game; public class TarvokaSafeInsets {}\n"


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.project = self.root/"project"
        self.manifest = self.project/"android/build/AndroidManifest.xml"
        self.dest = self.project/"android/build/src/com/godot/game/TarvokaSafeInsets.java"
        self.source = self.project/"tools/android/TarvokaSafeInsets.java"
        self.out = self.root/"receipt.json"
        self.dest.parent.mkdir(parents=True)
        self.source.parent.mkdir(parents=True)
        self.manifest.write_bytes(MANIFEST)
        self.manifest.chmod(0o640)
        self.source.write_bytes(JAVA)

    def assert_clean(self, original=MANIFEST):
        self.assertEqual(self.manifest.read_bytes(), original)
        self.assertFalse(os.path.lexists(self.dest))
        self.assertFalse(os.path.lexists(self.out))
        self.assertEqual(list(self.manifest.parent.glob(".safe-insets-*")), [])
        self.assertEqual(self.source.read_bytes(), JAVA)

    def test_success_exact_manifest_and_receipt(self):
        receipt = installer.install(self.project, self.out)
        expected = installer.patch(MANIFEST)
        self.assertEqual(self.manifest.read_bytes(), expected)
        self.assertEqual(stat.S_IMODE(self.manifest.stat().st_mode), 0o640)
        self.assertEqual(self.dest.read_bytes(), JAVA)
        self.assertEqual(json.loads(self.out.read_bytes()), receipt)
        sha = lambda raw: hashlib.sha256(raw).hexdigest()
        self.assertEqual(receipt["manifest_before"], sha(MANIFEST))
        self.assertEqual(receipt["manifest_after"], sha(expected))
        self.assertEqual(receipt["source_sha256"], sha(JAVA))
        self.assertFalse(receipt["production_approved"])
        self.assertEqual(list(self.manifest.parent.glob(".safe-insets-*")), [])
        self.assertEqual(expected.count(installer.NAME.encode()), 1)

    def test_existing_receipt_preserved_without_partial_install(self):
        self.out.write_bytes(b"prior evidence")
        with self.assertRaisesRegex(ValueError, "already exists"):
            installer.install(self.project, self.out)
        self.assertEqual(self.out.read_bytes(), b"prior evidence")
        self.out.unlink()
        self.assert_clean()

    def test_missing_receipt_parent_rejected_before_mutation(self):
        with self.assertRaisesRegex(ValueError, "Invalid evidence destination"):
            installer.install(self.project, self.root/"absent"/"receipt.json")
        self.assert_clean()

    def test_output_alias_java_destination_rejected(self):
        with self.assertRaisesRegex(ValueError, "Invalid evidence destination"):
            installer.install(self.project, self.dest)
        self.assert_clean()

    def test_preexisting_java_preserved(self):
        self.dest.write_bytes(b"foreign plugin")
        with self.assertRaisesRegex(ValueError, "already exists"):
            installer.install(self.project, self.out)
        self.assertEqual(self.dest.read_bytes(), b"foreign plugin")
        self.dest.unlink()
        self.assert_clean()

    def test_existing_manifest_adapter_is_not_reinstalled(self):
        original = installer.patch(MANIFEST)
        self.manifest.write_bytes(original)
        with self.assertRaisesRegex(ValueError, "preexisting adapter"):
            installer.install(self.project, self.out)
        self.assert_clean(original)

    def test_source_symlink_and_broken_destination_symlink_rejected(self):
        other = self.root/"other.java"
        other.write_bytes(JAVA)
        self.source.unlink()
        self.source.symlink_to(other)
        with self.assertRaisesRegex(ValueError, "Unsafe template path"):
            installer.install(self.project, self.out)
        self.source.unlink()
        self.source.write_bytes(JAVA)
        missing = self.root/"never-created.java"
        self.dest.symlink_to(missing)
        with self.assertRaisesRegex(ValueError, "Unsafe template path"):
            installer.install(self.project, self.out)
        self.assertFalse(missing.exists())
        self.assertTrue(self.dest.is_symlink())
        self.dest.unlink()
        self.assert_clean()

    def test_failed_receipt_fsync_rolls_back_both_outputs(self):
        real = os.fsync
        calls = 0

        def flaky(fd):
            nonlocal calls
            calls += 1
            if calls == 3:
                raise OSError("receipt fsync failed")
            return real(fd)

        with patch.object(installer.os, "fsync", side_effect=flaky):
            with self.assertRaisesRegex(OSError, "receipt fsync failed"):
                installer.install(self.project, self.out)
        self.assertEqual(calls, 3)
        self.assert_clean()

    def test_failed_atomic_manifest_commit_rolls_back(self):
        with patch.object(installer.os, "replace", side_effect=OSError("replace failed")):
            with self.assertRaisesRegex(OSError, "replace failed"):
                installer.install(self.project, self.out)
        self.assert_clean()

    def test_foreign_manifest_change_is_not_overwritten(self):
        real = os.fsync
        calls = 0
        foreign = MANIFEST.replace(b"TARVOKA", b"OTHER")

        def change(fd):
            nonlocal calls
            calls += 1
            if calls == 3:
                self.manifest.write_bytes(foreign)
            return real(fd)

        with patch.object(installer.os, "fsync", side_effect=change):
            with self.assertRaisesRegex(ValueError, "Manifest changed"):
                installer.install(self.project, self.out)
        self.assert_clean(foreign)

    def test_empty_source_and_malformed_manifest_fail_closed(self):
        self.source.write_bytes(b"")
        with self.assertRaisesRegex(ValueError, "Empty adapter"):
            installer.install(self.project, self.out)
        self.source.write_bytes(JAVA)
        self.manifest.write_bytes(b"<manifest>")
        with self.assertRaises(installer.ET.ParseError):
            installer.install(self.project, self.out)
        self.assert_clean(b"<manifest>")


if __name__ == "__main__":
    unittest.main(verbosity=2)
