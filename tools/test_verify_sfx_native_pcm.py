import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
import zipfile
from verify_sfx_native_pcm import HEADER, AFTER_ID, PREFIX, audit, native_pcm


def fixture(pcm, loop=False):
    n=len(pcm)
    tail=[3,3,1]+([4,3,1,6,3,n//2] if loop else [])+[7,3,22050,9,1]
    return HEADER+b'abc12'+AFTER_ID+struct.pack('<4I',6 if loop else 4,2,31,n)+pcm+bytes(-n%4)+struct.pack('<'+'I'*len(tail),*tail)+b'RSRC'


class NativePcmTests(unittest.TestCase):
    def test_exact_layout(self):
        for pcm in (b'\x01\x00\xff\xff', b'\x00\x00\x10\x00\xef\xff'):
            for loop in (False,True):
                self.assertEqual(native_pcm(fixture(pcm,loop),loop),dict(bytes=len(pcm),pcm_sha256=hashlib.sha256(pcm).hexdigest(),loop=loop))

    def test_reject_mutated_properties(self):
        pcm=b'\x00\x00\x10\x00\xef\xff'
        raw=fixture(pcm,True)
        end=338+len(pcm)+(-len(pcm)%4)
        for index in (0,12,28,107,295,322,326,330,334,344,end+8,end+20,end+32,end+44,len(raw)-1):
            bad=bytearray(raw);bad[index]^=1
            with self.subTest(index=index), self.assertRaises(ValueError):native_pcm(bytes(bad),True)
        with self.assertRaises(ValueError):native_pcm(raw,False)
        with self.assertRaises(ValueError):native_pcm(raw+b'\x00',True)
        with self.assertRaises(ValueError):native_pcm(raw[:-1],True)

    def test_reject_forged_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            apk=Path(tmp)/'fixture.apk'
            resources={};cues={}
            for i in range(67):
                key=f'cue_{i:02d}';pcm=struct.pack('<hh',i,-i);loop=i<18
                resources[key]=fixture(pcm,loop)
                cues[key]=dict(bytes=len(pcm),pcm_sha256=hashlib.sha256(pcm).hexdigest(),loop=loop)
            identity=hashlib.sha256(json.dumps({k:{'bytes':v['bytes'],'pcm_sha256':v['pcm_sha256']} for k,v in cues.items()},sort_keys=True,separators=(',',':')).encode()).hexdigest()
            manifest=dict(count=67,loops=18,pcm_bytes=268,cues=cues)
            reference=dict(schema=1,sample_rate=22050,count=67,pcm_bytes=268,loop_cues=sorted(k for k,v in cues.items() if v['loop']),identity_sha256=identity)
            def write():
                with zipfile.ZipFile(apk,'w') as z:
                    z.writestr(PREFIX+'manifest.json',json.dumps(manifest))
                    for key,raw in resources.items():z.writestr(PREFIX+key+'.res',raw)
            write();self.assertEqual(audit(apk,reference)['pcm_identity_sha256'],identity)
            changed=bytearray(resources['cue_00']);changed[338]^=1;resources['cue_00']=bytes(changed)
            write()
            with self.assertRaisesRegex(ValueError,'Actual native PCM differs from manifest'):audit(apk,reference)
            cues['cue_00']['pcm_sha256']=hashlib.sha256(changed[338:342]).hexdigest();write()
            with self.assertRaisesRegex(ValueError,'certified V32 reference'):audit(apk,reference)

if __name__=='__main__':unittest.main()
