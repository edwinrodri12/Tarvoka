import hashlib
import json
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path
import review_m01_evidence as audit


class NativeEvidenceTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.counter = 0

    def make(self, revision, mutate=None):
        self.counter += 1
        target = Path(self.tmp.name) / f'{self.counter}.zip'
        png = b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR' + struct.pack('>II', 900, 650) + bytes(9)
        files = {n: png for n in audit.VIEWS[revision]}
        files['evidence.json'] = json.dumps({n: hashlib.sha256(v).hexdigest() for n, v in files.items()}).encode()
        for name, lods in zip(audit.WORKLOAD, ((8, 13), (6,))):
            files[name] = json.dumps([{'faction': f, 'lod': lod, 'damage': d, 'allocated_meshes': lod * 10, 'visible_meshes': lod * 5, 'visible_triangles': lod * 100 + d} for f in range(-1, 8) for lod in lods for d in range(5)]).encode()
        if mutate:
            mutate(files)
        with zipfile.ZipFile(target, 'w') as z:
            for n, data in files.items():
                z.writestr(n, data)
        return target

    def test_exact_parity(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.8', '1.9'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 135)
        self.assertEqual(result['matched_views'], 22)
        self.assertEqual(set(result['added_views']), audit.DAMAGE)

    def test_wrong_archive_hash(self):
        with self.assertRaisesRegex(ValueError, 'archive SHA'):
            audit.archive(self.make('1.8'), '1.8', '0' * 64)

    def test_missing_view(self):
        with self.assertRaisesRegex(ValueError, 'unexpected ZIP'):
            audit.archive(self.make('1.8', lambda x: x.pop('patrol_0.png')), '1.8')

    def test_tampered_png(self):
        with self.assertRaisesRegex(ValueError, 'PNG hash'):
            audit.archive(self.make('1.8', lambda x: x.update({'patrol_0.png': b'bad'})), '1.8')

    def test_dimension_change(self):
        def mutate(x):
            x['patrol_0.png'] = x['patrol_0.png'][:16] + struct.pack('>II', 901, 650) + x['patrol_0.png'][24:]
            m = json.loads(x['evidence.json']); m['patrol_0.png'] = hashlib.sha256(x['patrol_0.png']).hexdigest(); x['evidence.json'] = json.dumps(m).encode()
        with self.assertRaisesRegex(ValueError, 'dimensions'):
            audit.archive(self.make('1.8', mutate), '1.8')

    def test_duplicate_state(self):
        def mutate(x):
            rows = json.loads(x['workload_lod6.json']); rows[1] = rows[0]; x['workload_lod6.json'] = json.dumps(rows).encode()
        with self.assertRaisesRegex(ValueError, 'duplicate/invalid'):
            audit.archive(self.make('1.8', mutate), '1.8')

    def test_resource_regression(self):
        def mutate(x):
            rows = json.loads(x['workload.json']); rows[-1]['visible_triangles'] += 1; x['workload.json'] = json.dumps(rows).encode()
        old = audit.archive(self.make('1.8'), '1.8')
        new = audit.archive(self.make('1.9', mutate), '1.9')
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            audit.compare(old, new)

    def test_lod_inversion(self):
        def mutate(x):
            rows = json.loads(x['workload_lod6.json']); rows[0]['visible_triangles'] = 99999; x['workload_lod6.json'] = json.dumps(rows).encode()
        with self.assertRaisesRegex(ValueError, 'LOD resource'):
            audit.archive(self.make('1.8', mutate), '1.8')


    def test_v110_parity(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.9', '1.10'))
        result = audit.compare(old, new)
        self.assertEqual(result['matched_views'], 25)
        self.assertEqual(set(result['added_views']), audit.SURFACES)

    def browser_zip(self, revision='1.10', mutate=None):
        target = Path(self.tmp.name) / 'browser.zip'
        with zipfile.ZipFile(target, 'w') as z:
            for stage in ((0, 3) if revision in ('1.9', '1.10') else (0,)):
                rows = []
                for width, height in ((1280, 720), (844, 390)):
                    info = dict(role='patrol', revision=revision, lod=13, stage=stage, factions=9, damage_states=5, controls_visible=True, controls_in_quick_panel=True, water_visible=True, generic_animation_hidden=True, generic_faction_hidden=True, visible_smoke=6 if stage else 0, visible_fire=6 if stage else 0, unexpected_alpha=0)
                    rows.append(dict(width=width, height=height, info=info, errors=[]))
                    png = b'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR' + struct.pack('>II', width, height) + bytes(9)
                    z.writestr(f'patrol-{width}' + ('-D3' if stage else '') + '.png', png)
                if mutate:
                    mutate(stage, rows)
                z.writestr('damage-report.json' if stage else 'report.json', json.dumps(rows))
        return target

    def test_webgl_current_and_legacy(self):
        self.assertEqual(audit.browser(self.browser_zip(), '1.10')['screenshots'], 4)
        self.assertEqual(audit.browser(self.browser_zip('1.8'), '1.8')['screenshots'], 2)

    def test_webgl_damage_regression(self):
        def mutate(stage, rows):
            if stage == 3:
                rows[0]['info']['visible_fire'] = 0
        with self.assertRaisesRegex(ValueError, 'damage effects'):
            audit.browser(self.browser_zip(mutate=mutate), '1.10')

    def test_webgl_duplicate_viewport(self):
        def mutate(stage, rows):
            rows[1]['width'], rows[1]['height'] = 1280, 720
        with self.assertRaisesRegex(ValueError, 'duplicate WebGL'):
            audit.browser(self.browser_zip(mutate=mutate), '1.10')

    def test_webgl_control_regression(self):
        def mutate(stage, rows):
            rows[0]['info']['water_visible'] = False
        with self.assertRaisesRegex(ValueError, 'WebGL controls'):
            audit.browser(self.browser_zip(mutate=mutate), '1.10')

if __name__ == '__main__':
    unittest.main()
