#!/usr/bin/env python3
"""Tests the disposable original-only Android preparation contract without Godot."""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from prepare_android_ost43 import prepare

PROJECT='run/main_scene="res://scenes/Main.tscn"\n'
PRESET='architectures/x86_64=false\narchitectures/arm64-v8a=true\npackage/unique_name="com.edwinrodri12.tarvoka"\npackage/name="TARVOKA"\n'

class PreparationTest(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.mode=self.root/'mode.txt'
        (self.root/'project.godot').write_text(PROJECT)
        (self.root/'export_presets.cfg').write_text(PRESET)
        self.music=self.root/'assets/audio/music'
        self.music.mkdir(parents=True)
        source=self.root/'tests/android_ost43'
        source.mkdir(parents=True)
        (source/'runner.gd').write_text('extends Control\n')
        (source/'runner.tscn').write_text('res://tests/android_ost43/runner.gd\n')

    def unchanged(self):
        self.assertEqual((self.root/'project.godot').read_text(),PROJECT)
        self.assertEqual((self.root/'export_presets.cfg').read_text(),PRESET)
        self.assertFalse((self.root/'qa_android_ost43').exists())
        self.assertFalse(self.mode.exists())

    def test_missing_originals_no_mutation(self):
        with self.assertRaisesRegex(ValueError,'Exact original'):
            prepare(self.root,self.mode)
        self.unchanged()

    def test_partial_originals_no_mutation(self):
        (self.music/'partial.ogg').write_bytes(b'not a master')
        with self.assertRaisesRegex(ValueError,'Exact original'):
            prepare(self.root,self.mode)
        self.unchanged()

    def test_verifier_failure_no_mutation(self):
        import subprocess
        (self.music/'soundtrack_manifest.json').write_text('{}')
        with patch('prepare_android_ost43.subprocess.run',side_effect=subprocess.CalledProcessError(1,'verify')):
            with self.assertRaises(subprocess.CalledProcessError):
                prepare(self.root,self.mode)
        self.unchanged()

    def test_verified_originals_only_qa_checkout(self):
        (self.music/'soundtrack_manifest.json').write_text('{}')
        with patch('prepare_android_ost43.subprocess.run') as verify:
            prepare(self.root,self.mode)
        verify.assert_called_once()
        self.assertEqual(self.mode.read_text(),'originals\n')
        self.assertIn('com.edwinrodri12.tarvoka.audioqa',(self.root/'export_presets.cfg').read_text())
        self.assertIn('architectures/x86_64=true',(self.root/'export_presets.cfg').read_text())
        self.assertIn('architectures/arm64-v8a=false',(self.root/'export_presets.cfg').read_text())
        self.assertIn('qa_android_ost43/runner.tscn',(self.root/'project.godot').read_text())
        self.assertIn('qa_android_ost43/runner.gd',(self.root/'qa_android_ost43/runner.tscn').read_text())
        with self.assertRaisesRegex(ValueError,'already modified'):
            prepare(self.root,self.mode)

if __name__=='__main__':
    unittest.main()
