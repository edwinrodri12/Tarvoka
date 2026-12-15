import io
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
import wave
from audit_legacy_wav import audit, git_blob, inspect


def wav(samples, rate=22050):
    out = io.BytesIO()
    with wave.open(out, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
        w.writeframes(struct.pack('<'+'h'*len(samples), *samples))
    return out.getvalue()


class LegacyTests(unittest.TestCase):
    def test_valid(self):
        raw = wav([0, 2000, -2000, 0])
        row = inspect(raw, 'menu_loop')
        self.assertEqual((row['frames'], row['boundary_jump_pcm'], row['clipped_samples']), (4, 0, 0))
        self.assertEqual(row['role'], 'music_fallback')
        self.assertEqual(row['dc'], 0)

    def test_bad_pcm(self):
        for raw in (wav([0, 32767]), wav([0, 0]), wav([2, 4], 44100), wav([1, 2, 3])[:-2]):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                inspect(raw, 'test')

    def test_identity_and_inventory(self):
        raw = wav([100, -100])
        with tempfile.TemporaryDirectory() as tmp, patch('audit_legacy_wav.PINS', {'turn': git_blob(raw)}):
            repo = Path(tmp); folder = repo/'assets/audio/v1'; folder.mkdir(parents=True)
            path = folder/'turn.wav'; path.write_bytes(raw)
            report, originals = audit(repo)
            self.assertEqual(report['count'], 1)
            self.assertEqual(originals['turn.wav'], raw)
            path.write_bytes(wav([200, -200]))
            with self.assertRaisesRegex(ValueError, 'blob changed'):
                audit(repo)
            path.unlink()
            with self.assertRaisesRegex(ValueError, 'inventory changed'):
                audit(repo)


if __name__ == '__main__':
    unittest.main()
