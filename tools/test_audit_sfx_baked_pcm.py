import copy
import io
from pathlib import Path
import tempfile
import unittest
import wave
import zipfile
from audit_sfx_baked_pcm import native_inventory, validate, unique_json, identity_digest, check_reference


def make_wav(rate=22050):
    data = io.BytesIO()
    with wave.open(data, 'wb') as stream:
        stream.setparams((1, 2, rate, 0, 'NONE', 'not compressed'))
        stream.writeframes(b'\x00\x00\x01\x00' * 100)
    return data.getvalue()


class PcmAudit(unittest.TestCase):
    def test_native_manifest(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            path = root / 'native.zip'
            with zipfile.ZipFile(path, 'w') as z:
                z.writestr('test.wav', make_wav())
            rows = native_inventory(path)
            (root / 'test.wav').write_bytes(make_wav())
            self.assertEqual(rows, native_inventory(root))
            manifest = {'schema': 1, 'count': 1, 'pcm_bytes': 400, 'loops': 0, 'cues': {'test': {**rows['test'], 'loop': False}}}
            self.assertEqual(validate(rows, manifest)['pcm_bytes'], 400)
            reference = {'schema': 1, 'sample_rate': 22050, 'count': 1, 'pcm_bytes': 400, 'identity_sha256': identity_digest(rows)}
            check_reference(rows, reference)
            altered = copy.deepcopy(rows)
            altered['test']['pcm_sha256'] = '0' * 64
            with self.assertRaisesRegex(ValueError, 'certified reference'):
                check_reference(altered, reference)
            self.assertEqual(identity_digest(rows), identity_digest(dict(reversed(list(rows.items())))))
            for key, value, message in [('pcm_sha256', '0' * 64, 'hash differs'), ('bytes', 398, 'byte count differs'), ('loop', 0, 'invalid manifest row')]:
                bad = copy.deepcopy(manifest)
                bad['cues']['test'][key] = value
                with self.assertRaisesRegex(ValueError, message):
                    validate(rows, bad)
            bad = copy.deepcopy(manifest)
            bad['cues']['extra'] = bad['cues']['test']
            with self.assertRaisesRegex(ValueError, 'inventory differs'):
                validate(rows, bad)
            bad = copy.deepcopy(manifest)
            bad['loops'] = 1
            with self.assertRaisesRegex(ValueError, 'totals differ'):
                validate(rows, bad)
            with zipfile.ZipFile(path, 'w') as z:
                z.writestr('test.wav', make_wav(44100))
            with self.assertRaisesRegex(ValueError, 'unexpected WAV format'):
                native_inventory(path)
            with zipfile.ZipFile(path, 'w') as z:
                z.writestr('../test.wav', make_wav())
            with self.assertRaisesRegex(ValueError, 'unexpected archive member'):
                native_inventory(path)
            bad_json = root / 'manifest.json'
            bad_json.write_text('{"cues":{},"cues":{}}')
            with self.assertRaisesRegex(ValueError, 'duplicate JSON key'):
                unique_json(bad_json)


if __name__ == '__main__':
    unittest.main()
