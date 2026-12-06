"""Synthetic fixtures for the M07 evidence auditor, never game evidence."""
import json
import struct
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

import review_m07_evidence as m07


def fixture_workload():
    rows = []
    for faction in range(-1, 8):
        for lod in (6, 8, 13):
            for stage, extra in enumerate((0, 24, 180, 192, 36)):
                rows.append(dict(faction=faction, lod=lod, damage=stage,
                                 allocated_meshes=60+lod, allocated_triangles=900+lod*100,
                                 visible_meshes=35+lod+stage,
                                 visible_triangles=500+lod*80+extra))
    return {'schema': 1, 'revision': '1.4', 'states': rows,
            'geometry_cache': {'unique_resources': 80, 'mesh_instances': 9*sum(60+lod for lod in (6,8,13))}}


def png(rectangles, alpha=255, compression=-1):
    width, height = 900, 650
    def chunk(kind, data):
        return struct.pack('>I', len(data))+kind+data+struct.pack('>I', zlib.crc32(kind+data)&0xffffffff)
    raw = bytearray()
    for y in range(height):
        line = bytearray(bytes((34, 48, 62, 255))*width)
        for x0, y0, x1, y1, color in rectangles:
            if y0 <= y < y1:
                line[x0*4:x1*4] = bytes((*color, alpha))*(x1-x0)
        raw.extend(b'\0'+line)
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',width,height,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw, compression))+chunk(b'IEND',b'')


class EvidenceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.root = Path(cls.temp.name)
        cls.art = cls.root/'model.gd'
        cls.controls = cls.root/'controls.gd'
        cls.art.write_text('root.set_meta("m07_art_revision","1.4")\n')
        cls.controls.write_text('extends VBoxContainer\n')
        (cls.root/'workload.json').write_text(json.dumps(fixture_workload()))
        base = [(300, 260, 600, 430, (130, 140, 150))]
        clean = png(base)
        for name in ('m07_clean.png', 'm07_repaired.png'):
            (cls.root/name).write_bytes(clean)
        (cls.root/'m07_sunk.png').write_bytes(png([]))
        for n, name in enumerate(sorted(m07.NAMES-{'m07_clean.png','m07_repaired.png','m07_sunk.png'})):
            patch_rect = (330+n*8, 200, 365+n*8, 245, (200, 65+n*8, 40))
            (cls.root/name).write_bytes(png(base+[patch_rect]))

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def audit(self):
        return m07.audit(self.root, '1.4', 'a'*40, 'b'*40, self.art, self.controls)

    def test_real_png_decoder_and_valid_synthetic_manifest(self):
        proof = self.audit()
        self.assertEqual(proof['states'], 135)
        self.assertEqual(len(proof['png_sha256']), 16)
        self.assertEqual(proof['changed_pixels']['m07_repaired.png'], 0)
        self.assertGreater(proof['changed_pixels']['m07_sunk.png'], 100)
        self.assertEqual(proof['sampled_pixels'], 146250)
        self.assertEqual(len(proof['silhouettes']), 16)
        self.assertEqual(proof['silhouettes']['m07_sunk.png']['foreground_samples'], 0)

    def test_reencoded_duplicate_inspection_view_rejected(self):
        source = self.root/'m07_view_0.png'
        target = self.root/'m07_view_1.png'
        original = target.read_bytes()
        # Preserve the exact raster but change the IDAT compression level.
        image = source.read_bytes()
        # Decode IDAT through its explicit length; fixture has one IDAT.
        size = struct.unpack('>I', image[33:37])[0]
        self.assertEqual(image[37:41], b'IDAT')
        raw = zlib.decompress(image[41:41+size])
        payload = zlib.compress(raw, 1)
        chunk = struct.pack('>I',len(payload))+b'IDAT'+payload+struct.pack('>I',zlib.crc32(b'IDAT'+payload)&0xffffffff)
        altered = image[:33]+chunk+image[45+size:]
        self.assertNotEqual(altered, image)
        try:
            target.write_bytes(altered)
            self.assertEqual(m07._smoke_rgb_samples(altered, step=2), m07._smoke_rgb_samples(image, step=2))
            with self.assertRaisesRegex(ValueError, 'duplicate decoded inspection views'):
                self.audit()
        finally:
            target.write_bytes(original)

    def test_silhouette_blank_rejected(self):
        empty = m07._smoke_rgb_samples(png([]), step=2)
        with self.assertRaisesRegex(ValueError, 'empty or oversized'):
            m07.silhouette(empty, empty[0], 'blank')

    def test_silhouette_clipping_rejected(self):
        clipped = m07._smoke_rgb_samples(png([(0,260,300,430,(130,140,150))]), step=2)
        with self.assertRaisesRegex(ValueError, 'clipped silhouette'):
            m07.silhouette(clipped, clipped[0], 'clipped')

    def test_silhouette_background_drift_rejected(self):
        image = m07._smoke_rgb_samples(png([]), step=2)
        with self.assertRaisesRegex(ValueError, 'background mismatch'):
            m07.silhouette(image, (0,0,0), 'wrong background')

    def test_silhouette_bounds_and_coverage(self):
        image = m07._smoke_rgb_samples(png([(300,260,600,430,(130,140,150))]), step=2)
        result = m07.silhouette(image, image[0], 'healthy')
        self.assertEqual(result['foreground_samples'], 12750)
        self.assertEqual(result['bounds_sampled'], [150,130,299,214])
        self.assertAlmostEqual(result['coverage'], 12750/146250, places=6)
        empty = m07._smoke_rgb_samples(png([]), step=2)
        self.assertIsNone(m07.silhouette(empty, empty[0], 'sunk', False)['bounds_sampled'])

    def test_missing_view(self):
        name = self.root/'m07_move.png'
        data = name.read_bytes()
        try:
            name.unlink()
            with self.assertRaisesRegex(ValueError, 'inventory'):
                self.audit()
        finally:
            name.write_bytes(data)

    def test_revision_mismatch(self):
        with self.assertRaisesRegex(ValueError, 'source revision'):
            m07.audit(self.root, '1.5', 'a'*40, 'b'*40, self.art, self.controls)

    def test_transparent_pixel_rejected(self):
        data = png([(1, 1, 2, 2, (220, 30, 50))], alpha=0)
        with self.assertRaisesRegex(ValueError, 'not opaque'):
            m07._smoke_rgb_samples(data, step=2)

    def test_workload_duplicate(self):
        report = fixture_workload()
        report['states'][-1] = report['states'][0]
        with self.assertRaisesRegex(ValueError, 'duplicate'):
            m07.workload(report, '1.4')

    def test_workload_fractional(self):
        report = fixture_workload()
        report['states'][0]['visible_triangles'] = 700.5
        with self.assertRaisesRegex(ValueError, 'invalid workload row'):
            m07.workload(report, '1.4')

    def test_workload_faction_drift(self):
        report = fixture_workload()
        report['states'][-1]['visible_triangles'] += 1
        with self.assertRaisesRegex(ValueError, 'faction geometry parity'):
            m07.workload(report, '1.4')

    def test_workload_allocated_budget(self):
        report = fixture_workload()
        report['states'][0]['allocated_triangles'] = 4500
        with self.assertRaisesRegex(ValueError, 'invalid geometry budget'):
            m07.workload(report, '1.4')

    def test_geometry_cache_inventory(self):
        report = fixture_workload()
        budgets = m07.workload(report, '1.4')
        self.assertEqual(m07.geometry_cache(report, budgets)['unique_resources'], 80)
        report['geometry_cache']['mesh_instances'] += 1
        with self.assertRaisesRegex(ValueError, 'instance total'):
            m07.geometry_cache(report, budgets)

    def test_geometry_cache_reuse_required(self):
        report = fixture_workload()
        budgets = m07.workload(report, '1.4')
        report['geometry_cache']['unique_resources'] = report['geometry_cache']['mesh_instances']
        with self.assertRaisesRegex(ValueError, 'insufficient geometry'):
            m07.geometry_cache(report, budgets)

    def test_geometry_cache_rejects_missing_or_boolean_counts(self):
        report = fixture_workload()
        budgets = m07.workload(report, '1.4')
        del report['geometry_cache']
        with self.assertRaisesRegex(ValueError, 'invalid geometry cache'):
            m07.geometry_cache(report, budgets)
        report['geometry_cache'] = {'unique_resources': True, 'mesh_instances': 5}
        with self.assertRaisesRegex(ValueError, 'invalid geometry cache'):
            m07.geometry_cache(report, budgets)

    def test_pixel_threshold(self):
        self.assertEqual(m07.changed([(0,0,0),(0,0,0)],[(12,0,0),(13,0,0)]), 1)
        with self.assertRaisesRegex(ValueError, 'incompatible'):
            m07.changed([], [])

    def test_repair_and_sinking_rejections(self):
        # Tiny mocked sample arrays isolate proof logic after decoder checks.
        samples = {p.name: [(20,30,40)]*160 for p in self.root.glob('*.png')}
        samples['m07_clean.png'] = [(100,100,100)]*160
        samples['m07_repaired.png'] = [(100,100,100)]*160
        samples['m07_ramp_100.png'] = [(50,60,70)]*160
        samples['m07_damage_3.png'] = [(70,80,90)]*160
        for index, name in enumerate(sorted(m07.VIEWS)):
            samples[name] = [(20+index*20,30,40)]*160
        def fake(data, step):
            for p in self.root.glob('*.png'):
                if p.read_bytes() == data:
                    return samples[p.name]
            raise AssertionError('unrecognised fixture PNG')
        # Distinct but still valid repair bytes identify the sample explicitly.
        repaired = self.root/'m07_repaired.png'
        original = repaired.read_bytes()
        altered = png([(301,260,600,430,(130,140,150))])
        try:
            repaired.write_bytes(altered)
            samples['m07_repaired.png'] = [(0,0,0)]*160
            with patch.object(m07, '_smoke_rgb_samples', side_effect=fake):
                with self.assertRaisesRegex(ValueError, 'repair differs'):
                    self.audit()
                samples['m07_repaired.png'] = samples['m07_clean.png']
                samples['m07_sunk.png'] = [(0,0,0)]*80+[(20,30,40)]*80
                with self.assertRaisesRegex(ValueError, 'still contains geometry'):
                    self.audit()
        finally:
            repaired.write_bytes(original)


if __name__ == '__main__':
    unittest.main()
