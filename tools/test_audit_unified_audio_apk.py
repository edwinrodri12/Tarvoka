#!/usr/bin/env python3
"""Adversarial host fixtures for the immutable music APK auditor."""
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import warnings
import wave
import zipfile

import audit_unified_audio_apk as audit


class MusicPackageAudit(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.folder=self.root/audit.ROOT
        self.folder.mkdir(parents=True)
        self.native=self.root/'.godot/imported'
        self.native.mkdir(parents=True)
        self.apk=self.root/'test.apk'
        self.report=self.root/'result.json'
        self.pins={}
        self.files={}
        for i,name in enumerate(audit.EXPECTED):
            stream=io.BytesIO()
            with wave.open(stream,'wb') as w:
                w.setparams((1,2,22050,8,'NONE','not compressed'))
                w.writeframes(bytes([i,0])*8)
            raw=stream.getvalue()
            (self.folder/name).write_bytes(raw)
            self.pins[name]=audit.blob(raw)
            native=f'.godot/imported/{name}-{hashlib.md5(name.encode()).hexdigest()}.sample'
            remap=('[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\npath="res://'+native+'"\n\n[deps]\n').encode()
            (self.folder/(name+'.import')).write_bytes(remap)
            audio=b'RSRC'+raw
            (self.root/native).write_bytes(audio)
            self.files['assets/'+audit.ROOT+name+'.import']=remap
            self.files['assets/'+native]=audio
        self.original=dict(self.files)
        self.stub=patch.object(audit,'EXPECTED',self.pins)
        self.stub.start()
        self.addCleanup(self.stub.stop)

    def run_audit(self):
        with zipfile.ZipFile(self.apk,'w') as z:
            for name,raw in self.files.items():
                z.writestr(name,raw)
        audit.audit(self.root,self.apk,self.report)
        return json.loads(self.report.read_text())

    def reject(self):
        with self.assertRaises((ValueError,KeyError,FileNotFoundError,zipfile.BadZipFile)):
            self.run_audit()
        self.assertFalse(self.report.exists())

    def test_exact_original_inventory_and_bytes(self):
        result=self.run_audit()
        self.assertEqual(result['status'],'PASS_ORIGINAL_MUSIC_APK_RESOURCES')
        self.assertEqual(result['count'],12)
        self.assertEqual(result['pcm_frames'],96)
        self.assertEqual(result['apk_sha256'],audit.sha(self.apk.read_bytes()))
        self.assertEqual(set(result['resources']),set(self.pins))
        for name,row in result['resources'].items():
            self.assertEqual(row['original_git_blob'],self.pins[name])
            self.assertEqual(row['native_sha256'],audit.sha(self.files['assets/'+row['native_path']]))

    def test_missing_and_extra_remap(self):
        k=next(k for k in self.files if k.endswith('.wav.import'))
        del self.files[k]
        self.reject()
        self.files=dict(self.original)
        self.files['assets/'+audit.ROOT+'extra.wav.import']=self.files[k]
        self.reject()

    def test_changed_source_wav(self):
        name=next(iter(self.pins))
        p=self.folder/name
        p.write_bytes(p.read_bytes()+b'\0\0')
        self.reject()

    def test_mutated_native_package_bytes(self):
        k=next(k for k in self.files if k.endswith('.sample'))
        self.files[k]=self.files[k][:-1]+b'\xff'
        self.reject()

    def test_missing_native_package(self):
        k=next(k for k in self.files if k.endswith('.sample'))
        del self.files[k]
        self.reject()

    def test_wrong_native_type_or_path(self):
        k=next(k for k in self.files if k.endswith('.wav.import'))
        for changed in (
            self.original[k].replace(b'type="AudioStreamWAV"',b'type="Resource"'),
            self.original[k].replace(b'importer="wav"',b'importer="mp3"'),
            self.original[k].replace(b'res://.godot/imported/',b'res://../'),
            self.original[k].replace(b'.sample"',b'.res"'),
            self.original[k].replace(b'[deps]',b'path="res://.godot/imported/other.sample"\n[deps]')):
            self.files[k]=changed
            self.reject()
        self.files=dict(self.original)

    def test_duplicate_zip_member_rejected(self):
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            with zipfile.ZipFile(self.apk,'w') as z:
                for k,v in self.files.items():
                    z.writestr(k,v)
                k=next(iter(self.files))
                z.writestr(k,self.files[k])
        with self.assertRaisesRegex(ValueError,'invalid APK ZIP'):
            audit.audit(self.root,self.apk,self.report)
        self.assertFalse(self.report.exists())

    def test_native_magic_invalid_even_when_equal(self):
        k=next(k for k in self.files if k.endswith('.sample'))
        raw=b'FAKE'+self.files[k][4:]
        self.files[k]=raw
        (self.root/k.removeprefix('assets/')).write_bytes(raw)
        self.reject()


if __name__=='__main__':
    unittest.main()
