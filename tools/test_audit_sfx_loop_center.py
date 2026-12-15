import io
import unittest
import wave
from pathlib import Path
from tempfile import TemporaryDirectory
from audit_sfx_loop_center import audit, center_samples, metrics, unpack_wav, wav_bytes


class CenterTest(unittest.TestCase):
    def test_centering(self):
        for samples, offset in [([1, 2], 2), ([-1, -2], -2), ([10, -4, 0], 2), ([-3, 3], 0), ([7], 7)]:
            with self.subTest(samples=samples):
                actual, shifted = center_samples(samples)
                self.assertEqual(actual, offset)
                self.assertEqual([s - offset for s in samples], shifted)
                self.assertEqual(metrics(samples)['seam_delta'], metrics(shifted)['seam_delta'])
                self.assertLessEqual(abs(metrics(shifted)['mean']), .5/32768)

    def test_invalid_pcm(self):
        for samples in ([], [32767, -32768, -32768], [32767, 32767, -32768]):
            with self.subTest(samples=samples), self.assertRaises(ValueError):
                center_samples(samples)

    def test_bad_source(self):
        with TemporaryDirectory() as tmp:
            p = Path(tmp) / 'fake.zip'
            p.write_bytes(b'invalid')
            with self.assertRaisesRegex(ValueError, 'source ZIP identity'):
                audit(p)

    def test_wav_roundtrip(self):
        raw = b'\x00\x00\x01\x00\xff\xff'
        self.assertEqual(unpack_wav(wav_bytes(raw)), (raw, [0,1,-1]))
        b = io.BytesIO()
        with wave.open(b, 'wb') as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(44100); w.writeframes(raw+b'\x00\x00')
        with self.assertRaisesRegex(ValueError, 'unexpected WAV format'):
            unpack_wav(b.getvalue())

if __name__ == '__main__':
    unittest.main()
