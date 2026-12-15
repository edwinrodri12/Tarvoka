import copy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
from audit_sfx_apk_receipt import replay
from audit_sfx_pack import PREFIX


class ArchivedSfxReceipt(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.apk = self.root / 'test.apk'
        self.files = {PREFIX+'one.res': b'RSRCone', PREFIX+'two.res': b'RSRCtwo'}
        cues = {'one': {'bytes': 2, 'pcm_sha256': 'a'*64, 'loop': False},
                'two': {'bytes': 4, 'pcm_sha256': 'b'*64, 'loop': True}}
        self.manifest = {'schema': 1, 'count': 2, 'pcm_bytes': 6, 'loops': 1, 'cues': cues}
        rows = {k: {a: v[a] for a in ('bytes', 'pcm_sha256')} for k, v in cues.items()}
        identity = hashlib.sha256(json.dumps(rows, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
        self.reference = {'schema': 1, 'sample_rate': 22050, 'count': 2, 'pcm_bytes': 6,
                          'identity_sha256': identity}
        self.receipt = {'schema': 1, 'package': self.apk.name, 'count': 2, 'pcm_bytes': 6, 'loops': 1,
                        'resources': {k: {'bytes': len(v), 'sha256': hashlib.sha256(v).hexdigest()} for k, v in self.files.items()},
                        'reference_comparison': True, 'pcm_identity_sha256': identity}
        self.pack(self.files)

    def pack(self, files):
        with zipfile.ZipFile(self.apk, 'w') as archive:
            archive.writestr('AndroidManifest.xml', b'fixture')
            for name, data in files.items():
                archive.writestr('assets/'+name, data)

    def verify(self):
        return replay(self.apk, self.manifest, self.reference, self.receipt)

    def test_exact_archived_bytes(self):
        result = self.verify()
        self.assertEqual(result['status'], 'PASS')
        self.assertEqual(result['apk_sha256'], hashlib.sha256(self.apk.read_bytes()).hexdigest())
        self.assertEqual(result['resources'], self.receipt['resources'])

    def test_modified_resource_same_size(self):
        self.pack({**self.files, PREFIX+'one.res': b'RSRCxxx'})
        with self.assertRaisesRegex(ValueError, 'original SFX receipt'):
            self.verify()

    def test_missing_extra_duplicate(self):
        for files in ({}, {PREFIX+'one.res': b'RSRCone'}, {**self.files, PREFIX+'extra.res': b'RSRCextra'}):
            with self.subTest(files=files):
                self.pack(files)
                with self.assertRaisesRegex(ValueError, 'inventory'):
                    self.verify()
        self.pack(self.files)
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with zipfile.ZipFile(self.apk, 'a') as archive:
                archive.writestr('assets/'+PREFIX+'one.res', b'RSRCone')
        with self.assertRaisesRegex(ValueError, 'duplicate'):
            self.verify()

    def test_invalid_native_header(self):
        self.pack({**self.files, PREFIX+'one.res': b'FAKEone'})
        with self.assertRaisesRegex(ValueError, 'native resource'):
            self.verify()

    def test_manifest_mismatch(self):
        self.manifest['cues']['one']['pcm_sha256'] = 'c'*64
        with self.assertRaisesRegex(ValueError, 'certified reference'):
            self.verify()

    def test_receipt_cannot_be_substituted(self):
        original = copy.deepcopy(self.receipt)
        for key, value in [('package', 'another.apk'), ('reference_comparison', 1), ('count', 2.0), ('loops', 0)]:
            with self.subTest(key=key):
                self.receipt = {**original, key: value}
                with self.assertRaisesRegex(ValueError, 'original SFX receipt'):
                    self.verify()
        self.receipt = copy.deepcopy(original)
        self.receipt['resources'].pop(PREFIX+'one.res')
        with self.assertRaisesRegex(ValueError, 'original SFX receipt'):
            self.verify()

    def test_cli_pass_and_failure(self):
        args = [sys.executable, str(Path(__file__).with_name('audit_sfx_apk_receipt.py')), '--apk', str(self.apk)]
        for key in ('manifest', 'reference', 'receipt'):
            path = self.root/(key+'.json')
            path.write_text(json.dumps(getattr(self, key)))
            args += ['--'+key, str(path)]
        output = self.root/'report.json'
        args += ['--output', str(output)]
        self.assertEqual(subprocess.run(args, capture_output=True).returncode, 0)
        self.assertEqual(json.loads(output.read_text())['status'], 'PASS')
        output.unlink()
        self.pack({})
        failure = subprocess.run(args, capture_output=True)
        self.assertEqual(failure.returncode, 1)
        self.assertIn(b'inventory', failure.stderr)
        self.assertFalse(output.exists())


if __name__ == '__main__':
    unittest.main()
