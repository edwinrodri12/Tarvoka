"""Regression tests; real archive mutations are enabled by an explicit fixture."""
import io
import json
import os
import tempfile
import unittest
import zipfile
from pathlib import Path
from PIL import Image
import audit_android_page_probe_archive as a

PIN='7749eef65599ca7f173898cd820f983c7238391b7f83fa9b3471b0248befa5e6'
ARCHIVE_PIN='9dde944a521e2b2484f60601c89e1b3f8dc42a7576ce76e54521dd4373c126d1'


class LayerTests(unittest.TestCase):
    def test_only_game_blast(self):
        text=f'SurfaceView[{a.PKG}/Activity](BLAST)#147 parentId=146\nBounds for {a.PKG}/Activity#145\nSurfaceView[other.app/Activity](BLAST)#9'
        self.assertEqual(a.layers(text),[147])
        self.assertTrue(a.layer_transition(dict(zip(a.PHASES,([147],[],[177],[177])))))
        self.assertFalse(a.layer_transition(dict(zip(a.PHASES,([147],[147],[177],[177])))))
        self.assertFalse(a.layer_transition(dict(zip(a.PHASES,([147],[],[147],[147])))))
        with self.assertRaises(ValueError):a.layer_transition({})


@unittest.skipUnless(os.environ.get('TARVOKA_PROBE_ARCHIVE'),'Explicit actual archive fixture not provided')
class RealArchiveTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.original=Path(os.environ['TARVOKA_PROBE_ARCHIVE'])
        if a.sha(cls.original.read_bytes())!=ARCHIVE_PIN:
            raise ValueError('Wrong immutable test archive')

    def test_actual_archive(self):
        result=a.audit(self.original,ARCHIVE_PIN,PIN,3)
        self.assertEqual((result['diagnostic_hashes'],result['save_hashes']),(16,10))
        self.assertTrue(result['observed_layer_recreation'])
        self.assertTrue(result['exact_restored_frame'])

    def test_wrong_external_pin_and_dwell(self):
        with self.assertRaisesRegex(ValueError,'Archive SHA mismatch'):a.audit(self.original,'0'*64,PIN,3)
        with self.assertRaisesRegex(ValueError,'dwell receipt'):a.audit(self.original,ARCHIVE_PIN,PIN,15)

    def mutate(self,changes,reason):
        with tempfile.TemporaryDirectory() as tmp:
            target=Path(tmp)/'mutated.zip'
            with zipfile.ZipFile(self.original) as src,zipfile.ZipFile(target,'w') as dst:
                for name in src.namelist():
                    raw=src.read(name)
                    if name in changes:raw=changes[name](raw)
                    dst.writestr(name,raw)
            with self.assertRaisesRegex(ValueError,reason):a.audit(target,a.sha(target.read_bytes()),PIN,3)

    def test_diagnostic_mutation(self):
        self.mutate({a.PREFIX+'probe-before_resume-layers.txt':lambda raw:raw+b'changed'},'Diagnostic missing or changed')

    def test_save_mutation(self):
        self.mutate({a.PREFIX+'resume-auto.json':lambda raw:raw+b' '},'Save state differs')

    def test_trace_process_mutation(self):
        def change(raw):
            rows=json.loads(raw);rows[-1]['pid']='99999';return json.dumps(rows).encode()
        self.mutate({a.PREFIX+'battle-resumed-trace.json':change},'Trace PID or sequence')

    def test_forged_black_frame_receipt(self):
        buf=io.BytesIO();Image.new('RGB',(2280,1080)).save(buf,format='PNG');black=buf.getvalue()
        def change(raw):
            rows=json.loads(raw);rows[-1]['evidence']['sha256']=a.sha(black);return json.dumps(rows).encode()
        self.mutate({a.PREFIX+'battle-resumed-attempt-02.png':lambda raw:black,a.PREFIX+'battle-resumed-trace.json':change},'Accepted frame mismatch')


if __name__=='__main__':unittest.main()
