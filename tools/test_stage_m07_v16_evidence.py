import hashlib
import stat
import tempfile
import unittest
import warnings
from pathlib import Path
from zipfile import ZipFile, ZipInfo

import stage_m07_v16_evidence as stage


class StageTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.native = self.archive('native', stage.NATIVE)
        self.pre = self.archive('pre', stage.PRE)
        self.public = self.archive('public', stage.BROWSER)
        self.out = self.root / 'out'

    def archive(self, name, inventory, extras=(), replace=None):
        path = self.root / (name + '.zip')
        with ZipFile(path, 'w') as z:
            for n in sorted(inventory):
                data = b'[]' if n == 'report.json' else b'{}' if n.endswith('.json') else b'evidence'
                z.writestr(n, replace.get(n, data) if replace else data)
            with warnings.catch_warnings():
                warnings.simplefilter('ignore', UserWarning)
                for n, data in extras:
                    z.writestr(n, data)
        return path, hashlib.sha256(path.read_bytes()).hexdigest()

    def test_complete_and_pre_only(self):
        receipt = stage.stage(self.out, self.native, self.pre, self.public)
        self.assertEqual(set(receipt['files']), {'native', 'predeploy', 'public'})
        self.assertEqual((self.out / 'public/report.json').read_bytes(), b'[]')
        self.assertEqual(len(receipt['files']['predeploy']), len(stage.PRE))
        partial = stage.stage(self.root / 'partial', self.native, self.pre)
        self.assertIsNone(partial['public_sha256'])
        self.assertNotIn('public', partial['files'])

    def test_wrong_digest_no_output(self):
        with self.assertRaisesRegex(ValueError, 'SHA256 mismatch'):
            stage.stage(self.out, self.native, (self.pre[0], '0'*64))
        self.assertFalse(self.out.exists())

    def test_invalid_inventory(self):
        for name in ('../escape', 'scripts//ui/bad.gd', 'report.json', '/absolute', 'unrelated/'):
            with self.subTest(name=name):
                bad = self.archive('bad', stage.PRE, [(name, b'x')])
                with self.assertRaises(ValueError):
                    stage.stage(self.out, self.native, bad)
                self.assertFalse(self.out.exists())
        bad = self.archive('bad', stage.PRE - {'report.json'})
        with self.assertRaisesRegex(ValueError, 'missing ZIP'):
            stage.stage(self.out, self.native, bad)

    def test_symlink(self):
        info = ZipInfo('report.json')
        info.create_system = 3
        info.external_attr = (stat.S_IFLNK | 0o777) << 16
        bad = self.archive('bad', stage.PRE - {'report.json'}, [(info, b'elsewhere')])
        with self.assertRaisesRegex(ValueError, 'unexpected ZIP file'):
            stage.stage(self.out, self.native, bad)

    def test_json_ambiguity(self):
        for raw in (b'{"a":1,"a":2}', b'{"a":NaN}', b'[]', b'{"x":{"a":0,"a":1}}'):
            with self.subTest(raw=raw):
                bad = self.archive('bad', stage.PRE, replace={'studio-version.json': raw})
                with self.assertRaises(ValueError):
                    stage.stage(self.out, self.native, bad)
                self.assertFalse(self.out.exists())

    def test_crc_and_existing_destination(self):
        path, _ = self.public
        raw = path.read_bytes().replace(b'evidence', b'EVIdence', 1)
        path.write_bytes(raw)
        with self.assertRaises(Exception):
            stage.stage(self.out, self.native, self.pre, (path, hashlib.sha256(raw).hexdigest()))
        self.assertFalse(self.out.exists())
        self.out.mkdir()
        sentinel = self.out / 'keep'
        sentinel.write_text('preserve')
        with self.assertRaises(FileExistsError):
            stage.stage(self.out, self.native, self.pre)
        self.assertEqual(sentinel.read_text(), 'preserve')

    def test_directory_entries(self):
        valid = self.archive('dirs', stage.PRE, [('scripts/', b''), ('scripts/ui/', b'')])
        self.assertEqual(set(stage.read_verified(*valid, stage.PRE)), stage.PRE)


if __name__ == '__main__':
    unittest.main()
