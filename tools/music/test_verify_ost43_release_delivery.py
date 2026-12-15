import json
import subprocess
import sys
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile
from verify_ost43_release_delivery import (compare_delivery, sha, PREFIX,
    PINNED_AUDIO_PATHS, verify_pinned_audio_sources)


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

    def test_private_candidate_aab(self):
        self.a['installTime/assets/.godot/imported/production.wav-'+'a'*32+'.sample']=b'RSRC'
        self.reject('Private audio candidate packaged')

    def test_private_candidate_apk(self):
        self.b['assets/tools/audio_candidates/service_v1/construction.wav.import']=b'private'
        self.reject('Private audio candidate packaged')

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


    def test_raw_master_apk(self):
        self.b['assets/assets/audio/music/track_00.ogg']=b'OggS'
        self.reject('Raw soundtrack source packaged')

    def test_raw_master_aab(self):
        self.a['installTime/assets/assets/audio/music/track_00.ogg']=b'OggS'
        self.reject('Raw soundtrack source packaged')

    def test_noncanonical_archive(self):
        self.b['assets/../assets/tools/music/score.mid']=b'MThd'
        self.reject('Noncanonical archive entry')

    def test_backslash_archive(self):
        self.b['assets'+chr(92)+'tools'+chr(92)+'music/score.mid']=b'MThd'
        self.reject('Noncanonical archive entry')

    def test_non_native_matches_receipt(self):
        raw=b'OggS'+b'fake'
        self.music['track_00'].update(bytes=len(raw),sha256=sha(raw))
        self.a['installTime/assets/'+self.path]=raw;self.b['assets/'+self.path]=raw
        self.reject('resource is not native')

    def test_compressed_native(self):
        raw=b'RSCC'+b'compressed fixture'
        self.music['track_00'].update(bytes=len(raw),sha256=sha(raw))
        self.a['installTime/assets/'+self.path]=raw;self.b['assets/'+self.path]=raw
        self.write();self.assertEqual(self.gate()['audio_entries'],154)


class ProvenanceTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory();self.addCleanup(temp.cleanup)
        self.repo=Path(temp.name).resolve()
        self.git('init','-q','--object-format=sha1')
        self.git('config','user.email','qa@example.invalid')
        self.git('config','user.name','QA fixture')
        self.paths=[]
        for name in PINNED_AUDIO_PATHS:
            if name in ('assets/audio/music','scripts/audio'):
                name += '/fixture.txt'
            path=self.repo/name;path.parent.mkdir(parents=True,exist_ok=True)
            path.write_bytes(b'pinned fixture')
            self.paths.append(path)
        self.git('add','.')
        self.git('commit','-qm','fixture')
        self.source=self.git('rev-parse','HEAD')
        self.tree=self.git('rev-parse','HEAD^{tree}')

    def git(self,*args):
        return subprocess.check_output(['git','-C',str(self.repo),*args],text=True).strip()

    def gate(self):
        return verify_pinned_audio_sources(self.repo,self.source,self.tree)

    def test_pinned(self):
        self.assertEqual(self.gate(),len(PINNED_AUDIO_PATHS))

    def test_modified(self):
        self.paths[0].write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'Pinned audio source modified'):self.gate()

    def test_staged(self):
        self.paths[1].write_bytes(b'changed');self.git('add',str(self.paths[1]))
        with self.assertRaisesRegex(ValueError,'Pinned audio source modified'):self.gate()

    def test_assume_unchanged(self):
        self.git('update-index','--assume-unchanged',str(self.paths[0]))
        self.paths[0].write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'Pinned audio source modified'):self.gate()

    def test_missing(self):
        self.paths[0].unlink()
        with self.assertRaisesRegex(ValueError,'Missing or linked pinned audio source'):self.gate()

    def test_symlink(self):
        target=self.repo/'outside.txt';target.write_bytes(self.paths[0].read_bytes())
        self.paths[0].unlink();self.paths[0].symlink_to(target)
        with self.assertRaisesRegex(ValueError,'Missing or linked pinned audio source'):self.gate()

    def test_wrong_tree(self):
        self.tree='0'*40
        with self.assertRaisesRegex(ValueError,'Source pin mismatch'):self.gate()

    def test_generated_import_allowed(self):
        (self.paths[0].parent/'fixture.ogg.import').write_bytes(b'generated')
        self.assertEqual(self.gate(),len(PINNED_AUDIO_PATHS))

    def test_existing_receipt_preserved(self):
        out=self.repo/'receipt.json';out.write_bytes(b'prior evidence')
        script=Path(__file__).with_name('verify_ost43_release_delivery.py')
        p=subprocess.run([sys.executable,str(script),str(self.repo),'missing.aab','missing.apk',
            '--source',self.source,'--tree',self.tree,'--receipt',str(out)],capture_output=True,text=True)
        self.assertNotEqual(p.returncode,0)
        self.assertIn('Receipt must be a new file',p.stderr)
        self.assertEqual(out.read_bytes(),b'prior evidence')


if __name__=='__main__':unittest.main()
