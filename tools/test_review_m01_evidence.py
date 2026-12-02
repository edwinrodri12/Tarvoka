import hashlib
import json
import struct
import tempfile
import unittest
import zipfile
import zlib
from functools import lru_cache
from pathlib import Path
import review_m01_evidence as audit


def chunk(kind, payload):
    return struct.pack('>I', len(payload)) + kind + payload + struct.pack('>I', zlib.crc32(kind + payload) & 0xffffffff)


@lru_cache(maxsize=16)
def make_png(width, height, value=0, filter_byte=0, short=False):
    rows = (bytes([filter_byte]) + bytes([value]) * width * 3) * height
    if short:
        rows = rows[:-1]
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(rows)) + chunk(b'IEND', b'')


class NativeEvidenceTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.counter = 0

    def make(self, revision, mutate=None):
        self.counter += 1
        target = Path(self.tmp.name) / f'{self.counter}.zip'
        png = make_png(900, 650)
        files = {n: png for n in audit.VIEWS[revision]}
        files['evidence.json'] = json.dumps({n: hashlib.sha256(v).hexdigest() for n, v in files.items()}).encode()
        for name, lods in zip(audit.WORKLOAD, ((8, 13), (6,))):
            files[name] = json.dumps([{'faction': f, 'lod': lod, 'damage': d, 'allocated_meshes': lod * 10 + audit.inspection_mesh_offset(revision, lod, d)[0], 'visible_meshes': lod * 5 + audit.inspection_mesh_offset(revision, lod, d)[1], 'visible_triangles': lod * 100 + d + (audit.LOD13_TRIANGLE_OFFSETS.get(revision, 0) if lod == 13 else 0)} for f in range(-1, 8) for lod in lods for d in range(5)]).encode()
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
            x['patrol_0.png'] = make_png(901, 650)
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

    def browser_zip(self, revision='1.10', mutate=None, identical=False):
        target = Path(self.tmp.name) / 'browser.zip'
        with zipfile.ZipFile(target, 'w') as z:
            for stage in ((0, 3) if revision in ('1.9', '1.10', '1.11', '1.12', '1.13', '1.14', '1.15', '1.16', '1.17', '1.18', '1.19', '1.20', '1.21') else (0,)):
                rows = []
                for width, height in ((1280, 720), (844, 390)):
                    info = dict(role='patrol', revision=revision, lod=13, stage=stage, factions=9, damage_states=5, controls_visible=True, controls_in_quick_panel=True, water_visible=True, generic_animation_hidden=True, generic_faction_hidden=True, visible_smoke=(2 if revision in ('1.18', '1.19', '1.20', '1.21') else 6) if stage else 0, visible_fire=6 if stage else 0, unexpected_alpha=0)
                    if revision in ('1.19', '1.20', '1.21'):
                        info['compact_panel'] = dict(state_row=True, same_height=True, quick_actions=2, min_visible_ratio=1.0, min_touch_height=44)
                    if revision in ('1.20', '1.21'):
                        info.update(soft_smoke=2, visible_soft_smoke=2 if stage else 0)
                    rows.append(dict(width=width, height=height, info=info, errors=[]))
                    png = make_png(width, height, 0 if identical else stage)
                    z.writestr(f'patrol-{width}' + ('-D3' if stage else '') + '.png', png)
                if mutate:
                    mutate(stage, rows)
                z.writestr('damage-report.json' if stage else 'report.json', json.dumps(rows))
        return target

    def test_webgl_current_and_legacy(self):
        self.assertEqual(audit.browser(self.browser_zip(), '1.10')['screenshots'], 4)
        self.assertEqual(audit.browser(self.browser_zip('1.8'), '1.8')['screenshots'], 2)

    def test_webgl_bound_public_identity(self):
        identity = dict(source_commit='a'*40, bundle_sha256='b'*64, patrol='V1.16', patrol_source_sha256='c'*64, patrol_entry='?unidad=patrol', patrol_status='EN REVISION')
        def bind(stage, rows, identical=False):
            for row in rows:
                width, height = row['width'], row['height']
                alias = 'patrol' if stage or width == 1280 else 'm01'
                row['identity'] = identity.copy()
                row['png_sha256'] = hashlib.sha256(make_png(width, height, 0 if identical else stage)).hexdigest()
                row['entry_url'] = 'https://edwinrodri12.github.io/Tarvoka/?unidad=' + alias + '&rev=' + identity['source_commit'] + ('&dano=3' if stage else '')
        self.assertEqual(audit.browser(self.browser_zip('1.16', bind), '1.16', expected_identity=identity, require_public=True)['screenshots'], 4)
        for field, replacement, pattern in (
            ('identity', {}, 'identity mismatch'),
            ('png_sha256', '0'*64, 'screenshot hash'),
            ('entry_url', 'http://127.0.0.1:8126/?unidad=patrol&rev='+'a'*40, 'not from public'),
        ):
            def wrong(stage, rows):
                bind(stage, rows)
                if stage == 0:
                    rows[0][field] = replacement
            with self.assertRaisesRegex(ValueError, pattern):
                audit.browser(self.browser_zip('1.16', wrong), '1.16', expected_identity=identity, require_public=True)
        with self.assertRaisesRegex(ValueError, 'requires expected identity'):
            audit.browser(self.browser_zip('1.16'), '1.16', require_public=True)
        with self.assertRaisesRegex(ValueError, 'D0/D3 screenshots identical'):
            audit.browser(self.browser_zip('1.16', lambda stage, rows: bind(stage, rows, True), identical=True), '1.16', expected_identity=identity, require_public=True)

    def test_webgl_framing_current_and_legacy(self):
        def framed(stage, rows):
            for row in rows:
                row['info']['framing'] = dict(viewport_width=row['width']-100,
                    viewport_height=row['height'], width_ratio=0.8, height_ratio=0.6,
                    center_x_ratio=0.0, center_y_ratio=0.0, zoom=1, underwater=False)
        self.assertEqual(audit.browser(self.browser_zip('1.16', framed), '1.16',
                         require_framing=True)['framing_verified'], 4)
        self.assertEqual(audit.browser(self.browser_zip('1.16'), '1.16')['framing_verified'], 0)
        with self.assertRaisesRegex(ValueError, 'framing record'):
            audit.browser(self.browser_zip('1.16'), '1.16', require_framing=True)
        for key, value, message in (
            ('viewport_width', 2000, 'framing viewport'),
            ('viewport_height', 0, 'framing viewport'),
            ('viewport_width', True, 'framing viewport'),
            ('width_ratio', float('nan'), 'nonfinite'),
            ('height_ratio', float('inf'), 'nonfinite'),
            ('center_x_ratio', True, 'nonfinite'),
            ('width_ratio', 0.92, 'unsafe or undersized'),
            ('width_ratio', 10**400, 'unsafe or undersized'),
            ('width_ratio', 0.1, 'unsafe or undersized'),
            ('center_y_ratio', 0.1, 'unsafe or undersized'),
            ('zoom', True, 'framing camera'),
            ('zoom', 1.2, 'framing camera'),
            ('underwater', True, 'framing camera'),
        ):
            def broken(stage, rows):
                framed(stage, rows)
                if stage == 3:
                    rows[1]['info']['framing'][key] = value
            with self.subTest(key=key, value=value):
                with self.assertRaisesRegex(ValueError, message):
                    audit.browser(self.browser_zip('1.16', broken), '1.16')
        def missing(stage, rows):
            framed(stage, rows)
            if stage == 3:
                rows[1]['info'].pop('framing')
        with self.assertRaisesRegex(ValueError, 'framing record'):
            audit.browser(self.browser_zip('1.16', missing), '1.16', require_framing=True)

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


    def test_v111_parity(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.10', '1.11'))
        result = audit.compare(old, new)
        self.assertEqual(result['matched_views'], 28)
        self.assertEqual(set(result['added_views']), audit.FULL)
        self.assertEqual(audit.browser(self.browser_zip('1.11'), '1.11')['screenshots'], 4)

    def test_v112_inspection_only(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.11', '1.12'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 90)
        self.assertEqual(result['validated_resource_states'], 135)
        self.assertEqual(result['inspection_triangle_delta'], 512)
        self.assertEqual(result['matched_views'], 32)
        self.assertEqual(set(result['added_views']), audit.HARDWARE)
        self.assertEqual(audit.browser(self.browser_zip('1.12'), '1.12')['screenshots'], 4)

    def test_v112_reject_tactical_regression(self):
        def mutate(x):
            rows = json.loads(x['workload_lod6.json'])
            rows[0]['visible_triangles'] += 1
            x['workload_lod6.json'] = json.dumps(rows).encode()
        old = audit.archive(self.make('1.11'), '1.11')
        new = audit.archive(self.make('1.12', mutate), '1.12')
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            audit.compare(old, new)

    def test_v112_reject_inexact_inspection_delta(self):
        def mutate(x):
            rows = json.loads(x['workload.json'])
            rows[-1]['visible_triangles'] += 1
            x['workload.json'] = json.dumps(rows).encode()
        old = audit.archive(self.make('1.11'), '1.11')
        new = audit.archive(self.make('1.12', mutate), '1.12')
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            audit.compare(old, new)

    def test_v113_inspection_only(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.12', '1.13'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 90)
        self.assertEqual(result['inspection_triangle_delta'], 32)
        self.assertEqual(result['matched_views'], 36)
        self.assertEqual(set(result['added_views']), audit.ACCESS)
        self.assertEqual(audit.browser(self.browser_zip('1.13'), '1.13')['screenshots'], 4)

    def test_v113_cumulative_budget(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.11', '1.13'))
        self.assertEqual(audit.compare(old, new)['inspection_triangle_delta'], 544)

    def test_v113_reject_unchanged_inspection_budget(self):
        def mutate(x):
            rows = json.loads(x['workload.json'])
            rows[-1]['visible_triangles'] -= 32
            x['workload.json'] = json.dumps(rows).encode()
        old = audit.archive(self.make('1.12'), '1.12')
        new = audit.archive(self.make('1.13', mutate), '1.13')
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            audit.compare(old, new)

    def test_v114_inspection_only(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.13', '1.14'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 90)
        self.assertEqual(result['inspection_triangle_delta'], 160)
        self.assertEqual(result['matched_views'], 40)
        self.assertEqual(set(result['added_views']), audit.EQUIPMENT)
        self.assertEqual(audit.browser(self.browser_zip('1.14'), '1.14')['screenshots'], 4)

    def test_v114_reject_tactical_change(self):
        def mutate(x):
            rows = json.loads(x['workload_lod6.json'])
            rows[0]['visible_triangles'] += 1
            x['workload_lod6.json'] = json.dumps(rows).encode()
        old = audit.archive(self.make('1.13'), '1.13')
        new = audit.archive(self.make('1.14', mutate), '1.14')
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            audit.compare(old, new)

    def test_v115_inspection_only(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.14', '1.15'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 90)
        self.assertEqual(result['inspection_triangle_delta'], 64)
        self.assertEqual(result['matched_views'], 48)
        self.assertEqual(set(result['added_views']), audit.FINISH)
        self.assertEqual(audit.browser(self.browser_zip('1.15'), '1.15')['screenshots'], 4)

    def test_v115_reject_wrong_inspection_delta(self):
        def mutate(x):
            rows = json.loads(x['workload.json'])
            rows[-1]['visible_triangles'] -= 1
            x['workload.json'] = json.dumps(rows).encode()
        old = audit.archive(self.make('1.14'), '1.14')
        new = audit.archive(self.make('1.15', mutate), '1.15')
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            audit.compare(old, new)

    def test_v116_exact_resource_parity(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.15', '1.16'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 135)
        self.assertEqual(result['inspection_triangle_delta'], 0)
        self.assertEqual(result['matched_views'], 52)
        self.assertEqual(set(result['added_views']), audit.PLUME)
        self.assertEqual(audit.browser(self.browser_zip('1.16'), '1.16')['screenshots'], 4)

    def test_v117_exact_resource_parity(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.16', '1.17'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 135)
        self.assertEqual(result['inspection_triangle_delta'], 0)
        self.assertEqual(result['matched_views'], 56)
        self.assertEqual(result['added_views'], [])
        self.assertEqual(audit.browser(self.browser_zip('1.17'), '1.17')['screenshots'], 4)

    def test_v118_continuous_plume_budget(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.17', '1.18'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 90)
        self.assertEqual(result['validated_resource_states'], 135)
        self.assertEqual(result['inspection_triangle_delta'], 0)
        self.assertEqual(result['added_views'], [])
        self.assertEqual(audit.browser(self.browser_zip('1.18'), '1.18')['screenshots'], 4)
        def stale_smoke(stage, rows):
            if stage == 3:
                rows[0]['info']['visible_smoke'] = 6
        with self.assertRaisesRegex(ValueError, 'damage effects'):
            audit.browser(self.browser_zip('1.18', stale_smoke), '1.18')
        def wrong_mesh(files):
            rows = json.loads(files['workload.json'])
            next(r for r in rows if r['lod'] == 13 and r['damage'] == 2)['visible_meshes'] += 1
            files['workload.json'] = json.dumps(rows).encode()
        with self.assertRaisesRegex(ValueError, 'resource regression'):
            audit.compare(old, audit.archive(self.make('1.18', wrong_mesh), '1.18'))

    def test_v119_billowing_smoke_budget(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.18', '1.19'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 135)
        self.assertEqual(result['inspection_triangle_delta'], 0)
        self.assertEqual(audit.browser(self.browser_zip('1.19'), '1.19')['compact_panels_verified'], 4)

    def test_compact_panel_required_and_invalid(self):
        self.assertEqual(audit.browser(self.browser_zip('1.18'), '1.18')['compact_panels_verified'], 0)
        for key, value, message in (
            ('state_row', False, 'state row'),
            ('same_height', 1, 'state row'),
            ('quick_actions', 1, 'quick actions'),
            ('min_visible_ratio', 0.5, 'clipped'),
            ('min_visible_ratio', 1.1, 'clipped'),
            ('min_visible_ratio', float('nan'), 'nonfinite'),
            ('min_touch_height', 43, 'undersized'),
            ('min_touch_height', True, 'nonfinite'),
            ('min_touch_height', float('inf'), 'nonfinite'),
        ):
            def broken(stage, rows):
                if stage == 3:
                    rows[1]['info']['compact_panel'][key] = value
            with self.subTest(key=key, value=value):
                with self.assertRaisesRegex(ValueError, message):
                    audit.browser(self.browser_zip('1.19', broken), '1.19')
        def missing(stage, rows):
            if stage == 3:
                rows[1]['info'].pop('compact_panel')
        with self.assertRaisesRegex(ValueError, 'compact panel record'):
            audit.browser(self.browser_zip('1.19', missing), '1.19')

    def test_v120_soft_smoke_budget_and_inventory(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.19', '1.20'))
        self.assertEqual(audit.compare(old, new)['equal_resource_states'], 135)
        self.assertEqual(audit.browser(self.browser_zip('1.20'), '1.20')['screenshots'], 4)
        for key, value in (('soft_smoke', 3), ('visible_soft_smoke', 0), ('soft_smoke', True)):
            def broken(stage, rows):
                if stage == 3:
                    rows[0]['info'][key] = value
            with self.assertRaisesRegex(ValueError, 'intentional smoke shader'):
                audit.browser(self.browser_zip('1.20', broken), '1.20')
        def missing(stage, rows):
            if stage == 0:
                rows[0]['info'].pop('soft_smoke')
        with self.assertRaisesRegex(ValueError, 'intentional smoke shader'):
            audit.browser(self.browser_zip('1.20', missing), '1.20')

    def test_v121_animated_smoke_budget(self):
        old, new = (audit.archive(self.make(v), v) for v in ('1.20', '1.21'))
        result = audit.compare(old, new)
        self.assertEqual(result['equal_resource_states'], 135)
        self.assertEqual(result['inspection_triangle_delta'], 0)
        self.assertEqual(audit.browser(self.browser_zip('1.21'), '1.21')['compact_panels_verified'], 4)

    def smoke_zip(self, mutate=None):
        path = Path(self.tmp.name) / 'smoke-proof.zip'
        files = {name+'.png':make_png(900,650,value) for name,value in (('phase0',40),('phase025',50),('hidden',10),('opaque',100))}
        count = 300*217
        report = dict(schema=1,source_commit='a'*40,revision='1.21',size=[900,650],stride=3,hashes={name:hashlib.sha256(data).hexdigest() for name,data in files.items()},counts=dict(animated=count,affected=count,partial=count))
        if mutate:
            mutate(files, report)
        files['smoke-proof.json']=json.dumps(report).encode()
        with zipfile.ZipFile(path,'w') as z:
            for name,data in files.items():
                z.writestr(name,data)
        return path

    def test_smoke_proof_pixels_and_source(self):
        result=audit.smoke_proof(self.smoke_zip(),'1.21',expected_source='a'*40)
        self.assertEqual(result['counts'],dict(animated=65100,affected=65100,partial=65100))
        with self.assertRaisesRegex(ValueError,'source mismatch'):
            audit.smoke_proof(self.smoke_zip(),'1.21',expected_source='b'*40)
        with self.assertRaisesRegex(ValueError,'pixel counts mismatch'):
            audit.smoke_proof(self.smoke_zip(lambda files,report:report['counts'].update(partial=500)),'1.21')
        def hidden_equals_soft(files,report):
            files['hidden.png']=files['phase0.png']
            report['hashes']['hidden.png']=hashlib.sha256(files['hidden.png']).hexdigest()
        with self.assertRaisesRegex(ValueError,'lacks real pixel'):
            audit.smoke_proof(self.smoke_zip(hidden_equals_soft),'1.21')
        with self.assertRaisesRegex(ValueError,'PNG hash mismatch'):
            audit.smoke_proof(self.smoke_zip(lambda files,report:files.update({'hidden.png':make_png(900,650,11)})),'1.21')

    def test_smoke_png_filters(self):
        # Encode nonconstant rows with all five PNG filters, both RGB and RGBA.
        # Compute expected RGB independently from the unfiltered source.
        def paeth(a,b,c):
            p=a+b-c
            return min((a,b,c),key=lambda v:abs(p-v))
        width,height=900,650
        for channels in (3,4):
            rows=[bytes(255 if channels==4 and i%channels==3 else (i+17*y)%251
                        for i in range(width*channels)) for y in range(7)]
            for kind in range(5):
                with self.subTest(channels=channels,filter=kind):
                    previous=bytes(width*channels)
                    raw=bytearray()
                    for row in rows:
                        raw.append(kind)
                        for i,value in enumerate(row):
                            left=row[i-channels] if i>=channels else 0
                            up=previous[i]
                            corner=previous[i-channels] if i>=channels else 0
                            predictor=(0,left,up,(left+up)//2,paeth(left,up,corner))[kind]
                            raw.append((value-predictor)&255)
                        previous=row
                    # Sample filtered rows 0, 3 and 6, including dependency on
                    # preceding rows; remaining rows use filter 0.
                    raw.extend((b'\x00'+rows[-1])*(height-len(rows)))
                    data=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',width,height,8,2 if channels==3 else 6,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
                    pixels=audit._smoke_rgb_samples(data)
                    expected=[tuple(rows[min(y,len(rows)-1)][x*channels:x*channels+3])
                              for y in range(0,height,3) for x in range(0,width,3)]
                    self.assertEqual(pixels,expected)

    def test_smoke_proof_rejects_nonopaque_rgba(self):
        # Even one invisible pixel, outside the stride-3 sampling grid, must
        # not be accepted as an opaque native framebuffer.
        width,height=900,650
        good=bytes((40,50,60,255))*width
        bad=bytearray(good)
        bad[7]=0
        raw=(b'\x00'+good)+(b'\x00'+bad)+(b'\x00'+good)*(height-2)
        data=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',width,height,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
        self.assertEqual(audit.png_size(data),(width,height))
        with self.assertRaisesRegex(ValueError,'framebuffer is not opaque'):
            audit._smoke_rgb_samples(data)

    def live_zip(self, mutate=None, identical=False, ambient=False):
        path = Path(self.tmp.name) / 'live.zip'
        files = {name + '.png': make_png(900, 650, 0 if identical else i)
                 for i, name in enumerate(('move', 'attack_impact', 'slow_impact', 'sink_start', 'sink_mid', 'sink_end', 'counter_sink'))}
        if ambient:
            files['ambient_a.png'] = make_png(900, 650, 20)
            files['ambient_b.png'] = make_png(900, 650, 21)
        files['evidence.json'] = json.dumps({n: hashlib.sha256(data).hexdigest() for n, data in files.items()}).encode()
        if mutate:
            mutate(files)
        with zipfile.ZipFile(path, 'w') as z:
            for name, data in files.items():
                z.writestr(name, data)
        return path

    def test_live_archive(self):
        path = self.live_zip()
        result = audit.live(path, hashlib.sha256(path.read_bytes()).hexdigest())
        self.assertEqual(result['screenshots'], 7)
        self.assertEqual(result['distinct_sinking_phases'], 3)

    def test_live_ambient_pair(self):
        result = audit.live(self.live_zip(ambient=True), require_ambient=True)
        self.assertEqual(result['screenshots'], 9)
        self.assertEqual(result['distinct_ambient_phases'], 2)

    def test_live_missing_required_ambient(self):
        with self.assertRaisesRegex(ValueError, 'missing required ambient'):
            audit.live(self.live_zip(), require_ambient=True)

    def test_live_partial_ambient(self):
        with self.assertRaisesRegex(ValueError, 'unexpected live entries'):
            audit.live(self.live_zip(lambda x: x.pop('ambient_a.png'), ambient=True))

    def test_live_identical_ambient(self):
        def mutate(x):
            x['ambient_b.png'] = x['ambient_a.png']
            m = json.loads(x['evidence.json'])
            m['ambient_b.png'] = m['ambient_a.png']
            x['evidence.json'] = json.dumps(m).encode()
        with self.assertRaisesRegex(ValueError, 'ambient phases identical'):
            audit.live(self.live_zip(mutate, ambient=True))

    def test_live_identical_sinks(self):
        with self.assertRaisesRegex(ValueError, 'sinking phases identical'):
            audit.live(self.live_zip(identical=True))

    def test_live_tampered_frame(self):
        with self.assertRaisesRegex(ValueError, 'live PNG hash'):
            audit.live(self.live_zip(lambda x: x.update({'move.png': make_png(900, 650, 8)})))

    def test_live_invalid_dimensions(self):
        def mutate(x):
            x['move.png'] = make_png(901, 650)
            manifest = json.loads(x['evidence.json'])
            manifest['move.png'] = hashlib.sha256(x['move.png']).hexdigest()
            x['evidence.json'] = json.dumps(manifest).encode()
        with self.assertRaisesRegex(ValueError, 'dimensions changed'):
            audit.live(self.live_zip(mutate))

    def test_png_crc(self):
        data = bytearray(make_png(8, 8)); data[-1] ^= 1
        with self.assertRaisesRegex(ValueError, 'PNG CRC'):
            audit.png_size(bytes(data))

    def test_png_truncated(self):
        with self.assertRaisesRegex(ValueError, 'missing PNG IDAT or IEND'):
            audit.png_size(make_png(8, 8)[:-12])

    def test_png_invalid_scanlines(self):
        with self.assertRaisesRegex(ValueError, 'scanline length'):
            audit.png_size(make_png(8, 8, short=True))
        with self.assertRaisesRegex(ValueError, 'scanline filter'):
            audit.png_size(make_png(8, 8, filter_byte=5))

    def test_studio_native(self):
        path = Path(self.tmp.name) / 'studio.zip'
        with zipfile.ZipFile(path, 'w') as z:
            z.writestr('patrol_v111_D0.png', make_png(838, 648))
            z.writestr('patrol_v111_D3.png', make_png(838, 648, 4))
        self.assertEqual(audit.studio(path, '1.11')['screenshots'], 2)
        with self.assertRaisesRegex(ValueError, 'unexpected Studio captures'):
            audit.studio(path, '1.10')

    def test_studio_identical_damage(self):
        path = Path(self.tmp.name) / 'studio.zip'
        with zipfile.ZipFile(path, 'w') as z:
            for stage in (0, 3):
                z.writestr(f'patrol_v111_D{stage}.png', make_png(838, 648))
        with self.assertRaisesRegex(ValueError, 'captures identical'):
            audit.studio(path, '1.11')


if __name__ == '__main__':
    unittest.main()
