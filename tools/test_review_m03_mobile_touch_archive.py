"""Exercise the verifier against real pinned touch evidence and mutations."""
import copy
import json
import os
import unittest
from pathlib import Path
from review_m03_cross_proof import read_zip
from review_m03_mobile_touch import verify, verify_inputs, verify_frames

class ActualTouchTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        root=Path(os.environ['M03_TOUCH_ARCHIVES'])
        cls.archive=read_zip(root/'touch.zip')
        cls.report=json.loads(cls.archive['report.json'])
        cls.manifest=json.loads(read_zip(root/'browser.zip')['studio-version.json'])
    def test_actual(self):
        proof=verify(self.archive,self.manifest)
        self.assertEqual(proof['input']['buttons'],8)
        self.assertEqual(proof['input']['taps'],11)
        self.assertEqual(proof['input']['trusted_events'],40)
        self.assertEqual(proof['frames'],14)
        self.assertEqual(proof['exact_restorations'],6)
    def test_untrusted(self):
        report=copy.deepcopy(self.report)
        report['events'][0]['touch'][0]['trusted']=False
        with self.assertRaisesRegex(ValueError,'untrusted'):
            verify_inputs(report)
    def test_false_geometry(self):
        report=copy.deepcopy(self.report)
        report['scroll']['after']['REPARAR']['y']-=.02
        with self.assertRaisesRegex(ValueError,'uniformly'):
            verify_inputs(report)
    def test_false_touch_order(self):
        report=copy.deepcopy(self.report)
        report['all_touch'][0],report['all_touch'][1]=report['all_touch'][1],report['all_touch'][0]
        with self.assertRaisesRegex(ValueError,'input order'):
            verify_inputs(report)
    def test_false_delta(self):
        report=copy.deepcopy(self.report)
        report['frames']['bullet']['changed_pixels']+=1
        with self.assertRaisesRegex(ValueError,'recomputed delta'):
            verify_frames(self.archive,report)
    def test_missing_effect(self):
        report=copy.deepcopy(self.report)
        archive={**self.archive,'bullet.png':self.archive['healthy.png']}
        report['frames']['bullet']={**report['frames']['healthy'],'file':'bullet.png'}
        with self.assertRaisesRegex(ValueError,'missing mobile action pixels'):
            verify_frames(archive,report)

if __name__=='__main__':
    unittest.main()
