import copy
import json
from pathlib import Path
import tempfile
import unittest
from PIL import Image, ImageDraw

import qa_evidence_types as e
import active_lifecycle_contract as active
import audit_3d_runtime_calibration as pending
from test_active_lifecycle_contract import Device, reference
import test_audit_3d_runtime_calibration as replay_fixture


class EvidenceTypes(unittest.TestCase):
    def test_json_types_and_overflow(self):
        self.assertTrue(e.same({'hp':1,'acted':False}, {'acted':False,'hp':1.0}))
        for a,b in [(True,1),(False,0),({'u':[{'acted':False}]},{'u':[{'acted':0}]}),([1,2],[2,1]),(None,0),(float('inf'),float('inf'))]:
            self.assertFalse(e.same(a,b))
        for raw in (b'{"n":1e999}',b'{"n":-1e999}',b'{"n":NaN}',b'{"n":1,"n":2}'):
            with self.subTest(raw=raw),self.assertRaises(ValueError):e.parse(raw)
        for raw in (b'',b' '*262145,b'[]'):
            with self.assertRaises(ValueError):e.save_matches(raw,{})

    def test_forged_active_save_with_refreshed_hashes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);ref=reference();d=Device(root)
            receipt=active.run(d,ref)
            # Faction 0 becomes False, with every affected byte digest updated.
            raw=json.loads((root/'state-first.json').read_bytes());raw['faction']=False
            altered=json.dumps(raw).encode();(root/'state-first.json').write_bytes(altered)
            receipt['states']['first']=active.sha(altered)
            for key,source in active.CHECKPOINTS.items():
                if source=='first':
                    (root/('checkpoint-'+key+'.json')).write_bytes(altered)
                    receipt['checkpoints'][key]=active.sha(altered)
            self.assertEqual(json.loads(altered),ref['after_first'])  # old comparison passes
            with self.assertRaises(ValueError):active.replay_saves(root,ref,receipt)

    def test_forged_pending_save_with_refreshed_hashes(self):
        fixture=replay_fixture.Replay();fixture.setUp();self.addCleanup(fixture.tmp.cleanup)
        raw=b'{"fixture":false}';root=fixture.root
        (root/'baseline.json').write_bytes(raw);fixture.hashes['baseline']=pending.admission.sha(raw)
        for name in pending.CHECKPOINTS['baseline']:(root/('save-'+name+'.json')).write_bytes(raw)
        self.assertEqual(json.loads(raw),fixture.ref['baseline'])
        with self.assertRaises(ValueError):pending.verify_states(root,fixture.ref,fixture.hashes)

    def test_nav_bar_does_not_hide_blank_app(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'capture.png'
            im=Image.new('RGB',(2280,1080),(0,0,0));draw=ImageDraw.Draw(im)
            draw.rectangle((1000,1040,1280,1050),fill='white');im.save(p)
            self.assertTrue(any(lo!=hi for lo,hi in im.getextrema()))  # old check passes
            with self.assertRaises(ValueError):pending.capture(p,pending.admission.file_sha(p))
            draw.rectangle((1000,450,1280,600),fill='white');im.save(p)
            pending.capture(p,pending.admission.file_sha(p))


if __name__=='__main__':unittest.main()
