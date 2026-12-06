import tempfile
import unittest
from pathlib import Path
from review_m03_tactical_proof import verify_receipt,verify_log,check_phase_pairs,sha,PAIRS

class TacticalProofTests(unittest.TestCase):
    def test_exact_source_receipt(self):
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder); (root/'a').write_bytes(b'actual')
            raw=f'{sha(b"actual")}  a\n'.encode()
            self.assertEqual(verify_receipt(raw,{'a'},root),{'a':sha(b'actual')})
            with self.assertRaisesRegex(ValueError,'duplicate'):
                verify_receipt(raw+raw,{'a'},root)
            with self.assertRaisesRegex(ValueError,'missing'):
                verify_receipt(raw,{'a','b'},root)
            (root/'a').write_bytes(b'tampered')
            with self.assertRaisesRegex(ValueError,'hash mismatch'):
                verify_receipt(raw,{'a'},root)
    def test_unexpected_receipt(self):
        with self.assertRaisesRegex(ValueError,'unexpected'):
            verify_receipt((sha(b'x')+'  ../x\n').encode(),{'x'},Path('.'))
    def test_success_log(self):
        log=b'Godot Engine v4.3.stable.official\nPASS actual\n'
        verify_log(log,'PASS actual')
        for bad in [log+b'ERROR: bad\n',log+b'PASS actual\n',log.replace(b'4.3',b'4.4')]:
            with self.assertRaises(ValueError):
                verify_log(bad,'PASS actual')
    def test_phase_contrast(self):
        samples={}
        for a,b in PAIRS:
            samples[a]=[(0,0,0)]*20
            samples[b]=[(30,0,0)]*20
        self.assertEqual(list(check_phase_pairs(samples).values()),[20,20])
        samples[PAIRS[1][1]]=samples[PAIRS[1][0]]
        with self.assertRaisesRegex(ValueError,'phase contrast'):
            check_phase_pairs(samples)

if __name__=='__main__':
    unittest.main()
