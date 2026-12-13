"""Synthetic fixtures only; never substitute for successful native CI."""
import copy
import json
import struct
import tempfile
import unittest
import zlib
from pathlib import Path
from zipfile import ZipFile

import review_m07_v16_inspection_archives as audit


def png(width, height, index):
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
    row = bytes((index, 71, 121)) * (width - 1) + bytes((index, 72, 121))
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress((b'\0' + row) * height, 1)) + chunk(b'IEND', b''))


def sources(comparison):
    paths = audit.ART | (audit.COMPARE_TESTS | audit.REFERENCE if comparison else {audit.NATIVE_TEST})
    return {p: p.encode() for p in paths}


def source_receipt(files):
    return ''.join(f'{audit.sha(content)}  {path}\n' for path, content in sorted(files.items())).encode()


def states():
    return [dict(faction=f, lod=l, original_triangles=1996 if l == 13 else 1316,
                 candidate_triangles=4500 if l == 13 else 1316) for f in range(-1, 8) for l in (6, 8, 13)]


def models():
    return {tag: dict(triangles=3200 if tag.startswith('candidate') else 1364,
                      visible_meshes=80, normal_mapped_meshes=6 if tag.startswith('candidate') else 0,
                      visible_sprite_quads=4 if tag == 'candidate_D3' else 0,
                      sprite_triangles=8 if tag == 'candidate_D3' else 0,
                      detail_frame=[dict(angle=i, coverage=.8, camera_size=4.0, vertices=100) for i in range(3)])
            for tag in audit.TAGS}


def fixture(comparison):
    names = audit.COMPARE_PNG if comparison else audit.NATIVE_PNG
    w, h = (1000, 750) if comparison else (1200, 900)
    images = {name: png(w, h, i + 1) for i, name in enumerate(sorted(names))}
    if not comparison:
        for mode in ('baseline', 'candidate'):
            images[f'{mode}-repair.png'] = images[f'{mode}-2.png']
    hashes = {name: audit.sha(data) for name, data in images.items()}
    rgb = {name: audit.opaque_rgb_sha(data) for name, data in images.items()}
    if comparison:
        extra = {'comparison.json': dict(schema=1, failures=0, models=models()),
                 'raster-receipts.json': {n: dict(png_sha256=hashes[n], rgb_sha256=rgb[n]) for n in names}}
        logname, marker = 'comparison.log', 'PASS M07 Bastion comparison: 18 native D0/D3 frames'
    else:
        extra = {'receipt.json': dict(candidate='1.6-inspection', failures=0, states=states(), frames=hashes),
                 'rgb-audit.json': rgb}
        logname, marker = 'native.log', 'PASS M07 V1.6 inspection: 27 variants, 24 native frames'
    return {**images, **{n: json.dumps(v).encode() for n, v in extra.items()},
            'source-sha256.txt': source_receipt(sources(comparison)), 'checkout.txt': b'a' * 40 + b'\n',
            'import.log': b'OK\n', logname: marker.encode()}


class AuditTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.native = fixture(False)
        cls.compare = fixture(True)
        cls.n = cls.read(cls.native, False)
        cls.c = cls.read(cls.compare, True)
        cls.rows = audit.verify_native(*cls.n[1:])

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    @classmethod
    def read(cls, entries, comparison=False, digest=None, commit='a' * 40):
        path = Path(cls.temp.name) / 'fixture.zip'
        with ZipFile(path, 'w') as z:
            for name, data in entries.items():
                z.writestr(name, data)
        return audit.read_archive(path, digest or audit.sha(path.read_bytes()), commit, comparison)

    def test_valid_cross_archive(self):
        audit.verify_sources(self.n[0], self.c[0], sources(False).__getitem__, sources(True).__getitem__)
        self.assertEqual(len(self.rows), 27)
        self.assertEqual(len(audit.verify_compare(*self.c[1:], self.rows)), 6)

    def test_archive_hash_and_commit(self):
        with self.assertRaisesRegex(ValueError, 'archive SHA'):
            self.read(self.native, digest='0' * 64)
        with self.assertRaisesRegex(ValueError, 'checkout identity'):
            self.read(self.native, commit='b' * 40)

    def test_missing_entry_and_error_log(self):
        entries = dict(self.native)
        del entries['candidate-2.png']
        with self.assertRaisesRegex(ValueError, 'ZIP entry'):
            self.read(entries)
        entries = dict(self.native, **{'native.log': self.native['native.log'] + b'\nSCRIPT ERROR: failed'})
        with self.assertRaisesRegex(ValueError, 'runtime error'):
            self.read(entries)

    def test_source_receipt_paths(self):
        raw = self.native['source-sha256.txt']
        for bad in (raw + raw.splitlines()[0] + b'\n', raw + b'0' * 64 + b'  ../bad.gd\n', b'bad\n'):
            with self.assertRaises(ValueError):
                audit.parse_sources(bad)

    def test_source_content_and_cross_identity(self):
        with self.assertRaisesRegex(ValueError, 'native source hash'):
            audit.verify_sources(self.n[0], self.c[0], lambda _: b'wrong', sources(True).__getitem__)
        changed = sources(True)
        changed[next(iter(audit.ART))] = b'changed art'
        with self.assertRaisesRegex(ValueError, 'different M07 art'):
            audit.verify_sources(self.n[0], audit.parse_sources(source_receipt(changed), True),
                                 sources(False).__getitem__, changed.__getitem__)

    def test_native_states_and_repair(self):
        for mutation in ('duplicate', 'budget', 'type', 'repair'):
            _, receipt, declared, hashes, rgb = copy.deepcopy(self.n)
            if mutation == 'duplicate':
                receipt['states'][-1] = receipt['states'][0]
            elif mutation == 'budget':
                receipt['states'][0]['candidate_triangles'] += 1
            elif mutation == 'type':
                receipt['states'][0]['faction'] = True
            else:
                rgb['candidate-repair.png'] = rgb['candidate-damage.png']
                declared['candidate-repair.png'] = rgb['candidate-repair.png']
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                audit.verify_native(receipt, declared, hashes, rgb)

    def test_native_duplicate_state_rasters_with_matching_receipts(self):
        # Preserve all receipt equality checks: only the decoded RGB
        # duplicates reveal that different states reused the same image.
        for mode in ('baseline', 'candidate'):
            for target, source in (('ramp', 'damage'), ('deck-macro', 'stern-macro'),
                                   ('damage', '1')):
                _, receipt, declared, hashes, rgb = copy.deepcopy(self.n)
                a, b = f'{mode}-{target}.png', f'{mode}-{source}.png'
                rgb[a] = declared[a] = rgb[b]
                hashes[a] = receipt['frames'][a] = hashes[b]
                with self.subTest(mode=mode, target=target, source=source), self.assertRaisesRegex(
                        ValueError, 'duplicate native state/view raster'):
                    audit.verify_native(receipt, declared, hashes, rgb)

    def test_strict_json_receipts(self):
        self.assertEqual(audit.load_json(b'{"a":[1,{"b":2}]}'), {'a': [1, {'b': 2}]})
        for raw in (b'{"failures":1,"failures":0}', b'{"nested":{"key":1,"key":2}}',
                    b'{"a":NaN}', b'{"a":Infinity}', b'{"a":-Infinity}'):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                audit.load_json(raw)

    def test_comparison_metrics_and_duplicate_frames(self):
        for mutation in ('coverage', 'budget', 'smoke', 'normal', 'duplicate'):
            _, report, declared, hashes, rgb = copy.deepcopy(self.c)
            row = report['models']['candidate_D3']
            if mutation == 'coverage':
                row['detail_frame'][0]['coverage'] = float('nan')
            elif mutation == 'budget':
                row['triangles'] = 6500
            elif mutation == 'smoke':
                row['visible_sprite_quads'] = 0
                row['sprite_triangles'] = 0
            elif mutation == 'normal':
                row['normal_mapped_meshes'] = 0
            else:
                rgb['candidate_D3_0.png'] = rgb['candidate_D3_1.png']
                declared['candidate_D3_0.png']['rgb_sha256'] = rgb['candidate_D3_0.png']
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                audit.verify_compare(report, declared, hashes, rgb, self.rows)

    def test_wrong_size_and_corrupt_png(self):
        for invalid in (png(64, 64, 1), self.native['candidate-0.png'][:-1]):
            entries = dict(self.native, **{'candidate-0.png': invalid})
            with self.assertRaises(ValueError):
                self.read(entries)


if __name__ == '__main__':
    unittest.main()
