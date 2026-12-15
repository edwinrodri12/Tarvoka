import hashlib
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile
from audit_a06_android_package import SOURCES, audit, read_json

HEAD = 'a' * 40
HASHES = {path: 'b' * 64 for path in SOURCES}


class PackageTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.apk = Path(self.temp.name) / 'test.apk'

    def fixture(self, missing=None, bad=None, extra=None):
        records = {'AndroidManifest.xml': b'manifest', 'lib/arm64-v8a/libgodot_android.so': b'runtime',
                   'assets/project.binary': b'config', 'assets/scenes/Main.tscn.remap': b'scene'}
        for source in SOURCES:
            compiled = source[:-3] + '.gdc'
            records['assets/' + source + '.remap'] = ('[remap]\n\npath="res://' + compiled + '"\n').encode()
            records['assets/' + compiled] = b'GDSC' + bytes(20)
        if missing:
            del records['assets/' + missing]
        if bad:
            records['assets/' + bad[0]] = bad[1]
        if extra:
            records[extra] = b'extra'
        with ZipFile(self.apk, 'w') as archive:
            for name, data in records.items():
                archive.writestr(name, data)
        return {'schema': 2, 'source_commit': HEAD, 'apk_bytes': self.apk.stat().st_size,
                'apk_sha256': hashlib.sha256(self.apk.read_bytes()).hexdigest(),
                'package': 'com.edwinrodri12.tarvoka', 'abis': ['arm64-v8a']}

    def test_complete(self):
        result = audit(self.apk, self.fixture(), HEAD, HASHES)
        self.assertEqual(len(result['compiled_resources']), 18)
        self.assertFalse(result['android_runtime_tested'])
        self.assertFalse(result['artistic_approval'])

    def test_missing_every_resource(self):
        for source in SOURCES:
            for path in (source + '.remap', source[:-3] + '.gdc'):
                with self.subTest(path=path), self.assertRaisesRegex(ValueError, 'Missing A06 gameplay resource'):
                    audit(self.apk, self.fixture(missing=path), HEAD, HASHES)

    def test_remap(self):
        identity = self.fixture(bad=(SOURCES[0] + '.remap', b'wrong path'))
        with self.assertRaisesRegex(ValueError, 'Incorrect compiled resource remap'):
            audit(self.apk, identity, HEAD, HASHES)

    def test_header(self):
        identity = self.fixture(bad=(SOURCES[0][:-3] + '.gdc', b'not bytecode'))
        with self.assertRaisesRegex(ValueError, 'Invalid compiled GDScript'):
            audit(self.apk, identity, HEAD, HASHES)

    def test_wrong_source(self):
        with self.assertRaisesRegex(ValueError, 'identity source'):
            audit(self.apk, self.fixture(), 'c' * 40, HASHES)

    def test_tampered_identity(self):
        identity = self.fixture()
        identity['apk_sha256'] = 'd' * 64
        with self.assertRaisesRegex(ValueError, 'APK SHA'):
            audit(self.apk, identity, HEAD, HASHES)

    def test_wrong_abi(self):
        identity = self.fixture()
        identity['abis'] = ['x86_64']
        with self.assertRaisesRegex(ValueError, 'ARM64'):
            audit(self.apk, identity, HEAD, HASHES)

    def test_source_inventory(self):
        with self.assertRaisesRegex(ValueError, 'source inventory'):
            audit(self.apk, self.fixture(), HEAD, {})

    def test_studio_and_qa_leak(self):
        for path in ('assets/scripts/ui/BastionStudioAdapter.gdc', 'assets/tests/test_a06_transport.gdc'):
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, 'Studio or QA resource'):
                audit(self.apk, self.fixture(extra=path), HEAD, HASHES)

    def test_duplicate_normalized_path(self):
        path = 'assets/res://' + SOURCES[0][:-3] + '.gdc'
        with self.assertRaisesRegex(ValueError, 'Duplicate normalized'):
            audit(self.apk, self.fixture(extra=path), HEAD, HASHES)

    def test_raw_script(self):
        with self.assertRaisesRegex(ValueError, 'Unexpected raw script'):
            audit(self.apk, self.fixture(extra='assets/' + SOURCES[0]), HEAD, HASHES)

    def test_duplicate_json_key(self):
        path = Path(self.temp.name) / 'identity.json'
        path.write_text('{"schema":2,"schema":1}')
        with self.assertRaisesRegex(ValueError, 'Duplicate identity key'):
            read_json(path)


if __name__ == '__main__':
    unittest.main()
