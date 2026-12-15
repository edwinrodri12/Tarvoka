#!/usr/bin/env python3
"""Synthetic archive admission tests; do not substitute for native captures."""
import io
import json
import unittest
from unittest.mock import patch
import zipfile
import replay_sfx_v33_archive as gate


class V33ArchiveTest(unittest.TestCase):
    def fixture(self):
        source={p:('exact fixture '+p).encode() for p in gate.SOURCE_PATHS}
        files={p:b'fixture\n' for p in gate.ROOT_FILES}
        files.update({'source-commit.txt':(gate.SOURCE+'\n').encode(),
                      'source-tree.txt':(gate.TREE+'\n').encode(),
                      'summary.txt':b'python=success\nprepare=success\nparity=success\nnative_ab=success\n',
                      'engine-version.txt':b'4.3.stable.official.77dcf97d8\n',
                      'source.sha256':''.join(gate.sha(v)+'  '+p+'\n' for p,v in source.items()).encode(),
                      'source-recheck.log':''.join(p+': OK\n' for p in source).encode(),
                      'python-tests.log':b'Ran 13 tests in 0.1s\n\nOK\n',
                      'bake.log':b'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes\n',
                      'parity.log':b'DC candidate: 67 cues, 18 loops, 10 centered, 57 unchanged; failures=0\n',
                      'native-ab.log':b'Mechanical A/B: 22 native Master windows; failures=0\n',
                      'replay.log':b'PASS_CHANNEL_AND_INPUT_INTEGRITY_ONLY\n'})
        rows={f'cue_{i:02d}':{'bytes':50000 if i<66 else 52912,'pcm_sha256':gate.sha(str(i).encode())} for i in range(67)}
        pcm=gate.sha(json.dumps(rows,sort_keys=True,separators=(',',':')).encode())
        files['baked-v32.json']=json.dumps({'cues':rows,'loops':18,'pcm_bytes':3352912}).encode()
        captures={p:('synthetic '+p).encode() for p in sorted(gate.RAW|{'ab.json'})}
        files.update({'native-ab/'+p:v for p,v in captures.items()})
        files['native-ab/SHA256SUMS']=''.join(gate.sha(v)+'  '+p+'\n' for p,v in captures.items()).encode()
        return files,source,pcm

    def admit(self,files,source,pcm):
        data=io.BytesIO()
        with zipfile.ZipFile(data,'w') as z:
            for p,v in files.items():
                z.writestr(p,v)
        with zipfile.ZipFile(data) as z, patch.object(gate,'PCM',pcm):
            return gate.admit(z,source)

    def test_valid_synthetic_admission(self):
        files,source,pcm=self.fixture()
        rows,hashes=self.admit(files,source,pcm)
        self.assertEqual((len(rows),len(hashes)),(67,23))

    def test_rejects_mutations(self):
        cases=(('source-commit.txt',b'wrong\n','source commit'),
               ('source-tree.txt',b'wrong\n','source tree'),
               ('summary.txt',b'native_ab=failure\n','native job'),
               ('engine-version.txt',b'wrong\n','wrong engine'),
               ('source.sha256',b'0'*64+b'  ../escape\n','hash path'),
               ('source-recheck.log',b'fixture\n','recheck'),
               ('native-ab.log',b'Mechanical A/B: 22 native Master windows; failures=0\nWARNING: ObjectDB instances leaked at exit\n','native diagnostic'),
               ('parity.log',b'PASS\n','missing marker'),
               ('python-tests.log',b'OK\n','preflight'),
               ('native-ab/v32_boat_light.f32le',b'tampered','raw capture digest'),
               ('native-ab/SHA256SUMS',b'0'*64+b'  ab.json\n','incomplete hash'),
               ('baked-v32.json',b'{"cues":{},"loops":18,"pcm_bytes":3352912}','bank inventory'),
               ('../escape',b'bad','archive inventory'))
        for key,value,message in cases:
            with self.subTest(key=key):
                files,source,pcm=self.fixture()
                files[key]=value
                with self.assertRaisesRegex(ValueError,message):
                    self.admit(files,source,pcm)

    def test_rejects_changed_source_and_missing_capture(self):
        files,source,pcm=self.fixture()
        source[gate.SOURCE_PATHS[0]]=b'changed source'
        with self.assertRaisesRegex(ValueError,'source content'):
            self.admit(files,source,pcm)
        files,source,pcm=self.fixture()
        del files['native-ab/v33_submarine.f32le']
        with self.assertRaisesRegex(ValueError,'archive inventory'):
            self.admit(files,source,pcm)

    def test_hash_and_json_validation(self):
        with self.assertRaisesRegex(ValueError,'duplicate'):
            gate.parse_hashes((('0'*64+'  a\n')*2).encode(),{'a'})
        with self.assertRaisesRegex(ValueError,'duplicate JSON'):
            gate.unique_json(b'{"x":1,"x":2}')
        with self.assertRaisesRegex(ValueError,'nonfinite'):
            gate.unique_json(b'{"x":NaN}')

    def test_report_comparison(self):
        self.assertTrue(gate.same_report({'x':[1,0.25,False]},{'x':[1,0.25+1e-13,False]}))
        self.assertFalse(gate.same_report({'x':False},{'x':0}))
        self.assertFalse(gate.same_report({'x':0.25},{'x':0.26}))
        self.assertFalse(gate.same_report({'x':1},{'x':1,'y':2}))

if __name__=='__main__':
    unittest.main()
