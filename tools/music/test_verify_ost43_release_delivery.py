import json
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile
from verify_ost43_release_delivery import compare_delivery, sha, PREFIX


class DeliveryTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory();self.addCleanup(temp.cleanup)
        self.aab=Path(temp.name)/'test.aab';self.apk=Path(temp.name)/'universal.apk'
        self.music={};self.sfx={};self.entries={}
        for i in range(43):
            track=f'track_{i:02d}';path=f'.godot/imported/{track}.ogg-{i:032x}.oggvorbisstr'
            raw=b'RSRC'+track.encode();self.entries[path]=raw
            self.music[track]={'member':'assets/'+path,'bytes':len(raw),'sha256':sha(raw)}
            self.entries[f'assets/audio/music/{track}.ogg.import']=f'[remap]\npath="res://{path}"\n'.encode()
        for i in range(67):
            path=PREFIX+f'cue_{i:02d}.res';raw=b'RSRC'+path.encode()
            self.sfx[path]=raw;self.entries[path]=raw
        self.manifest=json.dumps({'fixture':True}).encode();self.entries[PREFIX+'manifest.json']=self.manifest
        self.a={'installTime/assets/'+p:v for p,v in self.entries.items()};self.b={'assets/'+p:v for p,v in self.entries.items()}
        self.path=self.music['track_00']['member'][7:]
        self.write()

    def write(self):
        for path,entries in [(self.aab,self.a),(self.apk,self.b)]:
            with zipfile.ZipFile(path,'w') as z:
                for k,v in entries.items():z.writestr(k,v)

    def gate(self):
        return compare_delivery(self.aab,self.apk,self.music,self.sfx,self.manifest)

    def reject(self,msg):
        self.write()
        with self.assertRaisesRegex(ValueError,msg):self.gate()

    def test_valid(self):
        self.assertEqual(self.gate()['audio_entries'],154)

    def test_missing(self):
        del self.a['installTime/assets/'+self.path];self.reject('inventory mismatch')

    def test_wrong_module(self):
        self.a['base/assets/'+self.path]=self.a.pop('installTime/assets/'+self.path);self.reject('outside installTime')

    def test_duplicate_module(self):
        self.a['base/assets/'+self.path]=self.a['installTime/assets/'+self.path];self.reject('outside installTime')

    def test_apk_changed(self):
        key='assets/'+self.path;self.b[key]=b'x'*len(self.b[key]);self.reject('AAB/APK audio bytes differ')

    def test_both_changed(self):
        raw=b'x'*len(self.b['assets/'+self.path]);self.a['installTime/assets/'+self.path]=raw;self.b['assets/'+self.path]=raw
        self.reject('differs from imported source')

    def test_extra_ogg(self):
        self.b['assets/.godot/imported/extra.ogg-'+'0'*32+'.oggvorbisstr']=b'RSRC';self.reject('inventory mismatch')

    def test_remap(self):
        path='assets/audio/music/track_00.ogg.import';raw=b'[remap]\npath="res://wrong"\n'
        self.a['installTime/assets/'+path]=raw;self.b['assets/'+path]=raw;self.reject('Wrong Vorbis remap')

    def test_manifest_changed(self):
        path=PREFIX+'manifest.json';raw=b'{}';self.a['installTime/assets/'+path]=raw;self.b['assets/'+path]=raw
        self.reject('differs from imported source')

    def test_sfx_changed(self):
        path=next(iter(self.sfx));raw=b'x'*len(self.sfx[path]);self.a['installTime/assets/'+path]=raw;self.b['assets/'+path]=raw
        self.reject('differs from imported source')

    def test_editable_sources(self):
        self.b['assets/tools/music/ost43_sources/score.mid']=b'MThd';self.reject('Editable music sources packaged')

    def test_duplicate_zip(self):
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            with zipfile.ZipFile(self.aab,'a') as z:z.writestr(next(iter(self.a)),b'duplicate')
        with self.assertRaisesRegex(ValueError,'Duplicate archive entry'):self.gate()

    def test_missing_receipt(self):
        self.music.pop('track_00')
        with self.assertRaisesRegex(ValueError,'Wrong exact audio inventory'):self.gate()


if __name__=='__main__':unittest.main()
