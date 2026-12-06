import tempfile
import unittest
from pathlib import Path
from review_m03_tactical_proof import verify_receipt,verify_log,check_phase_pairs,sha,PAIRS,RECEIPTS,verify_trigger_coverage,record_dependencies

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
    def test_workflow_trigger_coverage(self):
        source=Path(__file__).resolve().parents[1]
        workflow=(source/'.github/workflows/m03-tactical-qa.yml').read_text()
        verify_trigger_coverage(workflow)
        line="      - 'scripts/core/CampTactics.gd'\n"
        self.assertEqual(workflow.count(line),2)
        for index in (workflow.index(line),workflow.rindex(line)):
            with self.assertRaisesRegex(ValueError,'workflow receipt path mismatch'):
                verify_trigger_coverage(workflow[:index]+workflow[index+len(line):])
            with self.assertRaisesRegex(ValueError,'duplicate workflow path'):
                verify_trigger_coverage(workflow[:index]+line+workflow[index:])
    def test_record_dependency_receipt(self):
        source=Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder)
            count=record_dependencies(root,source)
            name='dependencies-sha256.txt'
            receipt=(root/name).read_bytes()
            self.assertEqual(count,len(RECEIPTS[name]))
            self.assertEqual(set(verify_receipt(receipt,RECEIPTS[name],source)),RECEIPTS[name])
            self.assertEqual([line.split('  ',1)[1] for line in receipt.decode().splitlines()],sorted(RECEIPTS[name]))
            self.assertIn('scripts/core/CampTactics.gd',RECEIPTS[name])
            self.assertIn('scripts/ui/InfantryGuardLod8Review.gd',RECEIPTS[name])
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
