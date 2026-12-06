import copy
import json
import unittest
from review_m03_cross_proof import verify_native,receipt,sha,ART,CONTROLS,FRAME

def fixture():
    frames={f'{i}.png':bytes([i]) for i in range(24)}
    sources={ART:sha(b'art'),'tests/test_m03_corvette_v1.gd':sha(b'test')}
    def txt(d):
        return ''.join(f'{v}  {k}\n' for k,v in d.items()).encode()
    proof={'schema':1,'revision':'1.4','checkout':'a'*40,'states':135,'frames':24,'source_sha256':sources,'workload_sha256':sha(b'workload'),'png_sha256':{k:sha(v) for k,v in frames.items()},'budgets':{'13':{'visible_triangles_D0_D4':[3548,3572,3784,3820,0]}}}
    frames.update({'native-proof.json':json.dumps(proof).encode(),'checkout.txt':b'a'*40,'source-sha256.txt':txt(sources),'workload.json':b'workload','controls-audit-sha256.txt':txt({CONTROLS:sha(b'controls')}),'frame-sha256.txt':txt({FRAME:sha(b'frame')})})
    return frames

class CrossTests(unittest.TestCase):
    def test_strict(self):
        self.assertEqual(len(verify_native(fixture())[1]),3)
    def test_duplicate_receipt(self):
        with self.assertRaisesRegex(ValueError,'duplicate'):
            receipt(('a'*64+'  a\n') .encode()*2)
    def test_missing_frame(self):
        f=fixture(); del f['frame-sha256.txt']
        with self.assertRaisesRegex(ValueError,'camera receipt absent'):
            verify_native(f)
    def test_historical_not_v14(self):
        with self.assertRaisesRegex(ValueError,'only V1.3'):
            verify_native(fixture(),True)
    def test_tampered_frame(self):
        f=fixture(); f['0.png']=b'altered'
        with self.assertRaisesRegex(ValueError,'PNG hash'):
            verify_native(f)
    def test_tampered_workload(self):
        f=fixture(); f['workload.json']=b'altered'
        with self.assertRaisesRegex(ValueError,'workload hash'):
            verify_native(f)
    def test_wrong_checkout(self):
        f=fixture(); f['checkout.txt']=b'b'*40
        with self.assertRaisesRegex(ValueError,'native checkout'):
            verify_native(f)
    def test_extra_frame(self):
        f=fixture(); f['extra.png']=b'new'
        with self.assertRaisesRegex(ValueError,'inventory'):
            verify_native(f)

if __name__=='__main__':
    unittest.main()
