"""Synthetic controls; no Godot rendering or candidate certification."""
import copy
import hashlib
import io
import json
from pathlib import Path
import struct
import tarfile
import tempfile
import unittest
from zipfile import ZipFile
import review_m07_v16_package as audit


def resources(stems):
    out = {}
    for stem in stems:
        prefix = 'res://' + audit.PREFIX + stem
        out[prefix + '.gd.remap'] = ('[remap]\n\npath="' + prefix + '.gdc"\n').encode()
        out[prefix + '.gdc'] = b'GDSC' + b'synthetic-not-engine-bytecode-' + stem.encode()
    return out


def pack(files):
    index, payload = bytearray(), bytearray()
    for name, data in files.items():
        key = name.encode()
        key += b'\0' * (-len(key) % 4)
        index.extend(struct.pack('<I', len(key)) + key + struct.pack('<QQ16sI', len(payload), len(data), hashlib.md5(data).digest(), 0))
        payload.extend(data)
    base = 100 + len(index)
    header = struct.pack('<4sIIIIIQ', b'GDPC', 2, 4, 3, 0, 0, base) + b'\0' * 64 + struct.pack('<I', len(files))
    return header + index + payload


class PackageTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        (self.root / audit.PREFIX).mkdir(parents=True)
        for name in audit.SOURCES:
            (self.root / name).write_text('# synthetic source ' + name)
        (self.root / audit.SOURCES[0]).write_text('root.set_meta("m07_art_revision","1.5")')
        (self.root / audit.SOURCES[2]).write_text('\n'.join('res://' + audit.PREFIX + s + '.gd' for s in (audit.FINISH[0], audit.FINISH[4])))
        (self.root / audit.SOURCES[3]).write_text('\n'.join('res://' + audit.PREFIX + s + '.gd' for s in audit.FINISH[1:4]))
        self.expected = audit.identity(self.root)
        self.pack = pack(resources(audit.BASE + audit.FINISH))
        self.commit = 'a' * 40
        self.manifest = {**self.expected, 'source_commit': self.commit, 'bundle_sha256': audit.sha(self.pack),
                         'm07': 'V1.5', 'm07_status': 'EN REVISION', 'm07_entry': '?unidad=m07',
                         'm07_source_sha256': self.expected['m07_inspection_sources_sha256'][audit.SOURCES[0]],
                         'm07_controls_sha256': self.expected['m07_inspection_sources_sha256'][audit.SOURCES[1]]}

    def tearDown(self):
        self.temp.cleanup()

    def verify(self, p=None, m=None):
        return audit.verify_candidate(self.pack if p is None else p, self.manifest if m is None else m, self.expected, self.commit)

    def test_success(self):
        self.assertEqual(len(self.verify()['compiled']), 16)

    def test_legacy_relabelled_candidate_rejected(self):
        p = pack(resources(audit.BASE))
        with self.assertRaisesRegex(ValueError, 'missing compiled resource'):
            self.verify(p, dict(self.manifest, bundle_sha256=audit.sha(p)))

    def test_missing_each_new_module(self):
        for stem in audit.FINISH:
            p = pack(resources(tuple(x for x in audit.BASE + audit.FINISH if x != stem)))
            with self.subTest(stem=stem), self.assertRaisesRegex(ValueError, 'missing compiled resource'):
                self.verify(p, dict(self.manifest, bundle_sha256=audit.sha(p)))

    def test_corrupt_resource_even_with_new_pack_digest(self):
        p = self.pack[:-1] + bytes([self.pack[-1] ^ 1])
        with self.assertRaisesRegex(ValueError, 'PCK MD5'):
            self.verify(p, dict(self.manifest, bundle_sha256=audit.sha(p)))

    def test_wrong_remap_or_header(self):
        for suffix, bad in (('.gd.remap', b'wrong remap'), ('.gdc', b'not a GDScript header')):
            files = resources(audit.BASE + audit.FINISH)
            files['res://' + audit.PREFIX + audit.FINISH[0] + suffix] = bad
            p = pack(files)
            with self.assertRaises(ValueError):
                self.verify(p, dict(self.manifest, bundle_sha256=audit.sha(p)))

    def test_stale_identity(self):
        for key, value in (('source_commit', 'b' * 40), ('m07_inspection_revision', 'V1.5'), ('m07_source_sha256', '0' * 64)):
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.verify(m=dict(self.manifest, **{key: value}))
        m = copy.deepcopy(self.manifest)
        m['m07_inspection_sources_sha256'][audit.SOURCES[4]] = '0' * 64
        with self.assertRaisesRegex(ValueError, 'inspection identity'):
            self.verify(m=m)

    def test_missing_dependency(self):
        (self.root / audit.SOURCES[2]).write_text('old host')
        with self.assertRaisesRegex(ValueError, 'preview host missing dependency'):
            audit.identity(self.root)

    def test_json_duplicate(self):
        with self.assertRaisesRegex(ValueError, 'duplicate JSON'):
            audit.unique_json(b'{"m07":"V1.5","m07":"V1.6"}')

    def test_json_nonfinite_or_nonobject(self):
        for raw in (b'{"x":NaN}', b'{"x":Infinity}', b'{"x":-Infinity}', b'[]', b'null'):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                audit.unique_json(raw)

    def test_pck_noncanonical_paths(self):
        files = resources(audit.BASE + audit.FINISH)
        for name in ('res://scripts/../x', 'res://scripts//x', 'res://./x',
                     'res://scripts\\x', 'res://scripts/x\x01', 'res://'):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, 'PCK path'):
                audit.inventory(pack({**files, name: b'bad'}))
        self.assertIn('res://.godot/exported/x', audit.inventory(pack({'res://.godot/exported/x': b''})))

    def test_overlapping_pck_payloads(self):
        data = bytearray(pack({'res://a': b'abcdef', 'res://b': b'cdef'}))
        second = 100 + 4 + 8 + 36 + 4 + 8
        struct.pack_into('<Q', data, second, 2)
        # The second MD5 remains valid because its aliased bytes match.
        with self.assertRaisesRegex(ValueError, 'overlapping PCK entries'):
            audit.inventory(bytes(data))
        good = pack({'res://a': b'abcdef', 'res://empty': b'', 'res://b': b'cdef'})
        self.assertEqual(len(audit.inventory(good)), 3)

    def test_tar_alias_link_and_duplicate(self):
        manifest = json.dumps(self.manifest).encode()
        for name, kind in (('././index.pck', 'file'), ('./index.pck', 'file'),
                           ('../index.pck', 'file'), ('extra', 'link'),
                           ('a//b', 'file')):
            t = io.BytesIO()
            with tarfile.open(fileobj=t, mode='w') as tar:
                for n, data in (('index.pck', self.pack), ('studio-version.json', manifest)):
                    item = tarfile.TarInfo(n)
                    item.size = len(data)
                    tar.addfile(item, io.BytesIO(data))
                item = tarfile.TarInfo(name)
                if kind == 'link':
                    item.type = tarfile.SYMTYPE
                    item.linkname = 'index.pck'
                tar.addfile(item, io.BytesIO(b''))
            p = self.root / 'bad.zip'
            with ZipFile(p, 'w') as z:
                z.writestr('artifact.tar', t.getvalue())
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, 'tar path'):
                audit.read_pages(p, audit.sha(p.read_bytes()))

    def test_empty_tar_digest(self):
        p = self.root / 'empty-digest.zip'
        with ZipFile(p, 'w') as z:
            z.writestr('artifact.tar', b'not read')
            z.writestr('tar-sha256.txt', b'  \n')
        with self.assertRaisesRegex(ValueError, 'tar SHA mismatch'):
            audit.read_pages(p, audit.sha(p.read_bytes()))

    def test_archive_receipts(self):
        manifest = json.dumps(self.manifest).encode()
        t = io.BytesIO()
        with tarfile.open(fileobj=t, mode='w') as tar:
            for name, data in (('index.pck', self.pack), ('studio-version.json', manifest)):
                item = tarfile.TarInfo(name)
                item.size = len(data)
                tar.addfile(item, io.BytesIO(data))
        p = self.root / 'fixture.zip'
        for outer in (manifest, b'{}'):
            with ZipFile(p, 'w') as z:
                z.writestr('artifact.tar', t.getvalue())
                z.writestr('studio-version.json', outer)
                z.writestr('tar-sha256.txt', audit.sha(t.getvalue()))
            if outer == manifest:
                a, m = audit.read_pages(p, audit.sha(p.read_bytes()))
                self.assertEqual(self.verify(a, m)['entry_count'], 16)
                with self.assertRaisesRegex(ValueError, 'ZIP SHA'):
                    audit.read_pages(p, '0' * 64)
            else:
                with self.assertRaisesRegex(ValueError, 'outer/inner manifest'):
                    audit.read_pages(p, audit.sha(p.read_bytes()))


if __name__ == '__main__':
    unittest.main()
