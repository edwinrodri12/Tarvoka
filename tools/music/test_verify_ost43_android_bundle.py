import copy
import json
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile

from verify_ost43_android_bundle import verify, sha, file_sha, PREFIX


class BundleTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.apk = self.root/'TARVOKA-debug.apk'
        self.source, self.tree = 'a'*40, 'b'*40
        self.entries = {'lib/arm64-v8a/libgodot_android.so': b'ELF fixture'}
        tracks = []
        music = {}
        for i in range(43):
            name = f'track_{i:02d}'
            tracks.append({'id': name, 'sha256': sha(name.encode()), 'bytes': 200, 'seconds': 10., 'channels': 2, 'rate': 44100})
            member = 'assets/.godot/imported/'+name+'.ogg-'+f'{i:032x}'+'.oggvorbisstr'
            raw = b'RSRC'+name.encode()
            self.entries[member] = raw
            self.entries['assets/assets/audio/music/'+name+'.ogg.import'] = ('[remap]\npath="res://'+member[7:]+'"\n').encode()
            music[name] = {'member': member, 'bytes': len(raw), 'sha256': sha(raw)}
        self.write('assets/audio/music/soundtrack_manifest.json', {'tracks': tracks})
        (self.root/'docs').mkdir()
        (self.root/'docs/OST43_MASTERS.sha256').write_text(''.join(t['sha256']+'  assets/audio/music/'+t['id']+'.ogg\n' for t in tracks))
        self.orig = {'count': 43, 'bytes': 43*200, 'duration': 430., 'tracks': tracks}
        self.music = dict(self.orig, apk_resources=music)
        cues, resources = {}, {}
        for i in range(67):
            name = f'cue_{i:02d}'
            raw = b'RSRC'+name.encode()
            cues[name] = {'bytes': 2, 'pcm_sha256': sha(name.encode()), 'loop': i<18}
            path = PREFIX+name+'.res'
            self.entries['assets/'+path] = raw
            resources[path] = {'bytes': len(raw), 'sha256': sha(raw)}
        reference = {'schema': 1, 'sample_rate': 22050, 'count': 67, 'pcm_bytes': 134,
                     'loop_cues': [f'cue_{i:02d}' for i in range(18)],
                     'identity_sha256': sha(json.dumps({k: {a:b for a,b in v.items() if a!='loop'} for k,v in cues.items()}, sort_keys=True, separators=(',', ':')).encode())}
        self.write('docs/sfx_pcm_v32_reference.json', reference)
        self.baked = {'schema': 1, 'count': 67, 'pcm_bytes': 134, 'loops': 18, 'cues': cues}
        self.entries['assets/'+PREFIX+'manifest.json'] = json.dumps(self.baked).encode()
        self.sfx = {'schema': 1, 'count': 67, 'pcm_bytes': 134, 'loops': 18, 'package': self.apk.name, 'reference_comparison': True, 'pcm_identity_sha256': reference['identity_sha256'], 'resources': resources}
        self.write_receipts()

    def write(self, name, data):
        path = self.root/name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data))

    def receipt(self, key, value):
        self.write('TARVOKA-debug.'+key+'.json', value)

    def archive(self):
        with zipfile.ZipFile(self.apk, 'w') as z:
            for path, raw in self.entries.items():
                z.writestr(path, raw)
        self.identity = {'schema': 2, 'source_commit': self.source, 'apk_sha256': file_sha(self.apk), 'apk_bytes': self.apk.stat().st_size, 'abis': ['arm64-v8a'], 'physical_android_validation': False}
        self.receipt('identity', self.identity)

    def write_receipts(self):
        self.archive()
        self.receipt('source', {'source_commit': self.source, 'source_tree': self.tree})
        self.receipt('ost43-source', self.orig)
        self.receipt('ost43', self.music)
        self.receipt('sfx', self.sfx)

    def run_gate(self):
        return verify(self.root, self.apk, self.root, self.source, self.tree)

    def reject(self, expected):
        with self.assertRaisesRegex(ValueError, expected):
            self.run_gate()

    def test_valid(self):
        r = self.run_gate()
        self.assertEqual((r['original_tracks'], r['sfx_cues']), (43, 67))
        self.assertEqual(r['apk_sha256'], file_sha(self.apk))

    def test_private_import(self):
        self.entries['assets/.godot/imported/construction.wav-'+'a'*32+'.sample']=b'RSRC'
        self.archive()
        self.reject('Private audio candidate packaged')

    def test_source_pin(self):
        self.receipt('source', {'source_commit': self.source, 'source_tree': 'c'*40})
        self.reject('Build source/tree mismatch')

    def test_identity_source(self):
        self.identity['source_commit'] = 'c'*40
        self.receipt('identity', self.identity)
        self.reject('APK identity receipt mismatch')

    def test_identity_hash(self):
        self.identity['apk_sha256'] = '0'*64
        self.receipt('identity', self.identity)
        self.reject('APK identity receipt mismatch')

    def test_wrong_arch(self):
        self.entries['lib/x86_64/libgodot_android.so'] = b'ELF'
        self.archive()
        self.reject('ARM64 inventory mismatch')

    def test_duplicate_zip(self):
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with zipfile.ZipFile(self.apk, 'a') as z:
                z.writestr(next(iter(self.entries)), b'duplicate')
        self.identity.update(apk_sha256=file_sha(self.apk), apk_bytes=self.apk.stat().st_size)
        self.receipt('identity', self.identity)
        self.reject('Invalid APK ZIP')

    def test_mixed_music_receipts(self):
        self.music['bytes'] = 0
        self.receipt('ost43', self.music)
        self.reject('Music source/package receipt mismatch')

    def test_wrong_original(self):
        self.orig['tracks'][0]['sha256'] = '0'*64
        self.write_receipts()
        self.reject('Original music identity mismatch')

    def test_wrong_remap(self):
        self.entries['assets/assets/audio/music/track_00.ogg.import'] = self.entries['assets/assets/audio/music/track_01.ogg.import']
        self.archive()
        self.reject('Wrong Vorbis remap')

    def test_music_bytes(self):
        path = self.music['apk_resources']['track_00']['member']
        self.entries[path] = b'X'*len(self.entries[path])
        self.archive()
        self.reject('APK resource digest mismatch')

    def test_wrong_resource_type(self):
        row = self.music['apk_resources']['track_00']
        self.entries[row['member']] = b'X'*row['bytes']
        row['sha256'] = sha(self.entries[row['member']])
        self.write_receipts()
        self.reject('APK resource is not native')

    def test_sfx_identity(self):
        self.sfx['pcm_identity_sha256'] = '0'*64
        self.receipt('sfx', self.sfx)
        self.reject('SFX receipt identity mismatch')

    def test_sfx_loop_roles(self):
        self.baked['cues']['cue_00']['loop'] = False
        self.baked['cues']['cue_18']['loop'] = True
        self.entries['assets/'+PREFIX+'manifest.json'] = json.dumps(self.baked).encode()
        self.archive()
        self.reject('PCM loop identities differ')

    def test_sfx_bytes(self):
        path = 'assets/'+PREFIX+'cue_00.res'
        self.entries[path] = b'X'*len(self.entries[path])
        self.archive()
        self.reject('APK resource digest mismatch')

    def test_sfx_inventory(self):
        self.entries['assets/'+PREFIX+'extra.res'] = b'RSRCextra'
        self.archive()
        self.reject('SFX resource inventory mismatch')


if __name__ == '__main__':
    unittest.main()
