import io
from pathlib import Path
import struct
import sys
import tempfile
import types
import unittest
from unittest.mock import patch
import wave
import zipfile

from build_sfx_ab_listening import build, sha, wav_from_float


class ListeningTests(unittest.TestCase):
    def test_unity_stereo(self):
        raw = struct.pack('<ffff', .25, -.5, 0., .75)
        with wave.open(io.BytesIO(wav_from_float(raw, 44100, 2)), 'rb') as w:
            self.assertEqual((w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()), (2, 2, 44100, 2))
            self.assertEqual(struct.unpack('<hhhh', w.readframes(2)), (8192, -16384, 0, 24575))

    def test_reject_bad_capture(self):
        for raw, rate, frames in [(b'',44100,1), (struct.pack('<ff',float('nan'),0),44100,1), (struct.pack('<ff',.95,0),44100,1), (b'\0'*8,100,1)]:
            with self.subTest(raw=raw, rate=rate), self.assertRaises(ValueError):
                wav_from_float(raw, rate, frames)

    def test_archive_and_existing_output(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); rows=[]
            for i in range(11):
                for mode in ('v32','v33'):
                    cue=f'cue_{i}'; name=f'{mode}_{cue}.f32le'; raw=struct.pack('<ff',.1,-.2)
                    (root/name).write_bytes(raw)
                    rows.append(dict(mode=mode,name=cue,file=name,sha256=sha(raw),rate=44100,frames=1))
            mock=types.ModuleType('audit_sfx_loop_mix_ab')
            mock.native=lambda *a, **kw: dict(schema=2,windows=rows,release_approved=False)
            with patch.dict(sys.modules, {'audit_sfx_loop_mix_ab':mock}):
                target=root/'review.zip'; build(root,target,root/'unused.json'); before=target.read_bytes()
                with zipfile.ZipFile(target) as z:
                    self.assertEqual(len(z.namelist()),25)
                    self.assertIsNone(z.testzip())
                with self.assertRaises(FileExistsError):
                    build(root,target,root/'unused.json')
                self.assertEqual(target.read_bytes(),before)
                (root/rows[0]['file']).write_bytes(b'\0'*8)
                with self.assertRaisesRegex(ValueError,'changed after replay'):
                    build(root,root/'bad.zip',root/'unused.json')
                self.assertFalse((root/'bad.zip').exists())


if __name__ == '__main__':
    unittest.main()
