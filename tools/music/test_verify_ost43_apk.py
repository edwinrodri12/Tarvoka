import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from verify_ost43_apk import verify_apk


class PackageTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.apk = self.root / 'test.apk'
        self.receipt = {'tracks': [{'id': 'alpha'}, {'id': 'beta'}]}
        self.entries = {}
        for i, name in enumerate(('alpha', 'beta')):
            rel = '.godot/imported/' + name + '.ogg-' + str(i) * 32 + '.oggvorbisstr'
            side = 'assets/audio/music/' + name + '.ogg.import'
            data = ('sound-' + name).encode()
            text = ('[remap]\npath="res://' + rel + '"\n').encode()
            for p, b in ((rel, data), (side, text)):
                f = self.root / p
                f.parent.mkdir(parents=True, exist_ok=True)
                f.write_bytes(b)
                self.entries['assets/' + p] = b

    def archive(self, entries=None):
        with zipfile.ZipFile(self.apk, 'w') as z:
            for k, v in (self.entries if entries is None else entries).items():
                z.writestr(k, v)

    def verify(self):
        return verify_apk(self.root, self.apk, self.receipt)

    def test_exact(self):
        self.archive()
        self.assertEqual(set(self.verify()), {'alpha', 'beta'})

    def test_reject_missing_remap(self):
        entries = dict(self.entries)
        del entries['assets/assets/audio/music/alpha.ogg.import']
        self.archive(entries)
        with self.assertRaisesRegex(ValueError, 'Missing APK remap'):
            self.verify()

    def test_reject_wrong_remap(self):
        entries = dict(self.entries)
        entries['assets/assets/audio/music/alpha.ogg.import'] = entries['assets/assets/audio/music/beta.ogg.import']
        self.archive(entries)
        with self.assertRaisesRegex(ValueError, 'Wrong Vorbis remap'):
            self.verify()

    def test_reject_different_hash_remap(self):
        entries = dict(self.entries)
        key = 'assets/assets/audio/music/alpha.ogg.import'
        entries[key] = entries[key].replace(b'0' * 32, b'9' * 32)
        self.archive(entries)
        with self.assertRaisesRegex(ValueError, 'APK remap mismatch'):
            self.verify()

    def test_reject_duplicate_remap_line(self):
        entries = dict(self.entries)
        key = 'assets/assets/audio/music/alpha.ogg.import'
        entries[key] += entries[key]
        self.archive(entries)
        with self.assertRaisesRegex(ValueError, 'Expected one Vorbis remap'):
            self.verify()

    def test_reject_mutated_resource_same_size(self):
        entries = dict(self.entries)
        key = next(k for k in entries if k.endswith('.oggvorbisstr'))
        entries[key] = b'X' * len(entries[key])
        self.archive(entries)
        with self.assertRaisesRegex(ValueError, 'bytes differ'):
            self.verify()

    def test_reject_extra_remap(self):
        entries = dict(self.entries)
        entries['assets/assets/audio/music/unknown.ogg.import'] = b'x'
        self.archive(entries)
        with self.assertRaisesRegex(ValueError, 'sidecar inventory mismatch'):
            self.verify()

    def test_reject_extra_import(self):
        entries = dict(self.entries)
        entries['assets/.godot/imported/alpha.ogg-' + '8' * 32 + '.oggvorbisstr'] = b'x'
        self.archive(entries)
        with self.assertRaisesRegex(ValueError, 'remap inventory mismatch'):
            self.verify()

    def test_reject_duplicate_zip_member(self):
        self.archive()
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with zipfile.ZipFile(self.apk, 'a') as z:
                z.writestr(next(iter(self.entries)), b'x')
        with self.assertRaisesRegex(ValueError, 'Duplicate APK entries'):
            self.verify()

    def test_reject_duplicate_receipt_id(self):
        self.archive()
        self.receipt['tracks'].append({'id': 'alpha'})
        with self.assertRaisesRegex(ValueError, 'receipt inventory'):
            self.verify()

    def test_reject_missing_local_import(self):
        self.archive()
        next((self.root / '.godot/imported').glob('alpha*')).unlink()
        with self.assertRaisesRegex(ValueError, 'Missing local import'):
            self.verify()


if __name__ == '__main__':
    unittest.main()
