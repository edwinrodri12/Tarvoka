import hashlib
import io
import json
from pathlib import Path
import struct
import tarfile
import tempfile
import unittest
from zipfile import ZipFile
from review_a08_pck import audit, inspect_pack, PREFIX, MODEL, FINISH


def fixture(stems=(MODEL, FINISH), bad=None):
    records = []
    for stem in stems:
        compiled = PREFIX + stem + '.gdc'
        remap = PREFIX + stem + '.gd.remap'
        records.extend([(remap, ('[remap]\n\npath="' + compiled + '"\n').encode()), (compiled, b'GDSC' + bytes(20))])
    if bad == 'duplicate':
        records.append(records[0])
    index, data = bytearray(), bytearray()
    for name, value in records:
        if bad == 'remap' and name.endswith('.remap'):
            value = b'wrong path'
        if bad == 'header' and name.endswith('.gdc'):
            value = b'not compiled script'
        raw = name.encode()
        raw += b'\0' * (-len(raw) % 4)
        index += struct.pack('<I', len(raw)) + raw
        index += struct.pack('<QQ16sI', len(data), len(value), hashlib.md5(value).digest(), int(bad == 'encrypted'))
        data += value
    base = 100 + len(index)
    header = struct.pack('<4sIIIIIQ', b'GDPC', 2, 4, 3, 0, 0, base) + bytes(64) + struct.pack('<I', len(records))
    pack = bytearray(header + index + data)
    if bad == 'md5':
        pack[-1] ^= 1
    if bad == 'bounds':
        pack = pack[:-1]
    return bytes(pack)


class Tests(unittest.TestCase):
    def test_modern_and_legacy(self):
        self.assertEqual(len(inspect_pack(fixture(), True)['resources']), 4)
        self.assertEqual(len(inspect_pack(fixture((MODEL,)), False)['resources']), 2)
        with self.assertRaisesRegex(ValueError, 'Missing packaged resource'):
            inspect_pack(fixture((MODEL,)), True)

    def test_corruption(self):
        for mode in ('duplicate', 'remap', 'header', 'encrypted', 'md5', 'bounds'):
            with self.subTest(mode=mode), self.assertRaises(ValueError):
                inspect_pack(fixture(bad=mode), True)

    def test_archive_identity(self):
        pack = fixture()
        source, model, rev = 'a'*40, 'b'*64, '1.10.2'
        manifest = dict(source_commit=source, a08_source_sha256=model, a08='V'+rev+' EN REVISION', bundle_sha256=hashlib.sha256(pack).hexdigest())
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)/'pages.zip'
            def write(meta):
                buffer = io.BytesIO()
                with tarfile.open(fileobj=buffer, mode='w') as tar:
                    for n, data in [('index.pck',pack), ('studio-version.json',json.dumps(meta).encode())]:
                        item = tarfile.TarInfo('./'+n); item.size = len(data); tar.addfile(item, io.BytesIO(data))
                with ZipFile(path,'w') as z:
                    z.writestr('artifact.tar', buffer.getvalue())
            write(manifest)
            self.assertEqual(audit(path,source,model,rev,True)['entry_count'],4)
            for key, value in [('source_commit','c'*40),('a08_source_sha256','c'*64),('bundle_sha256','c'*64),('a08','V1.9.1 EN REVISION')]:
                write(dict(manifest, **{key:value}))
                with self.subTest(key=key), self.assertRaises(ValueError):
                    audit(path,source,model,rev,True)
            modern=dict(manifest,a08='V1.10.3 EN REVISION')
            finish='d'*64
            write(modern)
            with self.assertRaisesRegex(ValueError,'Manifest finish'):
                audit(path,source,model,'1.10.3',True,finish)
            write(dict(modern,a08_finish_source_sha256=finish))
            self.assertEqual(audit(path,source,model,'1.10.3',True,finish)['finish_source_sha256'],finish)
            for expected in (None,'e'*64,'bad'):
                with self.subTest(expected=expected), self.assertRaises(ValueError):
                    audit(path,source,model,'1.10.3',True,expected)


if __name__ == '__main__':
    unittest.main()
