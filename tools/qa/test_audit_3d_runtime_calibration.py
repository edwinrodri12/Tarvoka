"""Synthetic offline state/capture checks only; no real emulator evidence."""
import json
from pathlib import Path
import tempfile
import unittest
from PIL import Image,ImageDraw
import audit_3d_runtime_calibration as a
import admit_3d_api36_runtime as admission


class Replay(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.ref={};self.hashes={}
        for i,(state,names) in enumerate(a.CHECKPOINTS.items()):
            self.ref[state]={'fixture':i}
            raw=json.dumps(self.ref[state]).encode();self.hashes[state]=admission.sha(raw)
            (self.root/(state+'.json')).write_bytes(raw)
            for name in names:
                (self.root/('save-'+name+'.json')).write_bytes(raw)
                (self.root/('slots-'+name+'.txt')).write_text(a.c.AUTO+'\n')
    def test_state_replay(self):
        self.assertEqual(a.verify_states(self.root,self.ref,self.hashes),self.hashes)
    def test_state_corruptions(self):
        for name,raw in [('save-cancel_a.json',b'{}'),('save-unselected_b_dest.json',b'{}'),('slots-preview_a.txt',(a.c.AUTO+'\n'+a.c.MANUAL+'.tmp\n').encode()),('after_b.json',b'{"fixture":0}')]:
            path=self.root/name;old=path.read_bytes();path.write_bytes(raw)
            with self.subTest(name=name),self.assertRaises(ValueError):a.verify_states(self.root,self.ref,self.hashes)
            path.write_bytes(old)
        extra=self.root/'save-injected.json';extra.write_bytes(b'{}')
        with self.assertRaises(ValueError):a.verify_states(self.root,self.ref,self.hashes)
        extra.unlink()
        with self.assertRaises(ValueError):a.verify_states(self.root,self.ref,{**self.hashes,'baseline':'0'*64})
    def test_captures(self):
        path=self.root/'test.png';image=Image.new('RGB',(2280,1080),(10,20,30));ImageDraw.Draw(image).rectangle((10,10,100,100),fill=(200,40,30));image.save(path)
        a.capture(path,admission.file_sha(path))
        with self.assertRaises(ValueError):a.capture(path,'0'*64)
        Image.new('RGB',(2280,1080),(10,20,30)).save(path)
        with self.assertRaises(ValueError):a.capture(path,admission.file_sha(path))
        image.resize((1520,720)).save(path)
        with self.assertRaises(ValueError):a.capture(path,admission.file_sha(path))


if __name__=='__main__':unittest.main()
