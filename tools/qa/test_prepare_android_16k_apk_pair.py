import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from unittest.mock import patch

import prepare_android_16k_apk_pair as qa


class PairTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.a = self.root / 'old.apk'
        self.b = self.root / 'control.apk'
        self.c = self.root / 'backport.apk'
        self.original = {'AndroidManifest.xml': b'manifest', 'classes.dex': b'dex', 'assets/game.pck': b'game'}
        self.original.update({n: ('old-' + n).encode() for n in qa.LIBS})
        self.new = dict(self.original)
        self.new.update({n: ('new-' + n).encode() for n in qa.LIBS})
        self.write(self.a, self.original)
        self.write(self.b, self.original)
        self.write(self.c, self.new)
        p = patch.multiple(qa, ORIGINAL=qa.digest(self.a), NATIVE={Path(n).name: qa.sha(self.new[n]) for n in qa.LIBS})
        p.start()
        self.addCleanup(p.stop)

    def write(self, path, rows, compression=zipfile.ZIP_STORED):
        with zipfile.ZipFile(path, 'w', compression=compression) as z:
            for name, raw in rows.items():
                z.writestr(name, raw)

    def verify(self):
        return qa.verify(self.a, self.b, self.c)

    def test_exact_pair_and_signature_metadata(self):
        row = self.verify()
        self.assertEqual(row['unchanged_payload_entries'], 3)
        self.assertEqual(row['changed_native_entries'], sorted(qa.LIBS))
        self.write(self.c, dict(self.new, **{'META-INF/TEST.RSA': b'fixture'}))
        self.assertEqual(self.verify()['status'], 'PASS')

    def test_reject_game_manifest_dex_changes(self):
        for name in ('AndroidManifest.xml', 'classes.dex', 'assets/game.pck'):
            with self.subTest(name=name):
                self.write(self.c, dict(self.new, **{name: b'changed'}))
                with self.assertRaisesRegex(ValueError, 'unexpected payload'):
                    self.verify()

    def test_reject_wrong_control_or_original(self):
        self.write(self.b, self.new)
        with self.assertRaisesRegex(ValueError, 'Control payload'):
            self.verify()
        self.write(self.a, self.new)
        with self.assertRaisesRegex(ValueError, 'historical APK'):
            self.verify()

    def test_reject_missing_extra_or_wrong_native(self):
        rows = dict(self.new)
        rows.pop(next(iter(qa.LIBS)))
        self.write(self.c, rows)
        with self.assertRaisesRegex(ValueError, 'native ABI'):
            self.verify()
        self.write(self.c, dict(self.new, **{'lib/x86_64/extra.so': b'extra'}))
        with self.assertRaisesRegex(ValueError, 'native ABI'):
            self.verify()
        self.write(self.c, dict(self.new, **{next(iter(qa.LIBS)): b'wrong'}))
        with self.assertRaisesRegex(ValueError, 'native digest'):
            self.verify()

    def test_reject_extra_entry_and_compressed_native(self):
        self.write(self.c, dict(self.new, **{'assets/extra': b'x'}))
        with self.assertRaisesRegex(ValueError, 'inventory differs'):
            self.verify()
        self.write(self.c, self.new, zipfile.ZIP_DEFLATED)
        with self.assertRaisesRegex(ValueError, 'must be stored'):
            self.verify()

    def test_reject_duplicate_and_ambiguous_paths(self):
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with zipfile.ZipFile(self.c, 'a') as z:
                z.writestr('classes.dex', b'duplicate')
        with self.assertRaisesRegex(ValueError, 'Invalid archive'):
            self.verify()
        self.write(self.c, dict(self.new, **{'assets/../escape': b'x'}))
        with self.assertRaisesRegex(ValueError, 'Unsafe archive'):
            self.verify()


if __name__ == '__main__':
    unittest.main()
