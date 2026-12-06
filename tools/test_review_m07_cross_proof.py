"""Regression fixtures for the M07 cross-proof gate, not render evidence."""
import itertools
import json
import struct
import zlib
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from review_m07_cross_proof import audit, audit_public, opaque_rgb_sha, sha

HEAD = 'a' * 40
ART = 'M07LandingShipV1.gd'
CONTROLS = 'M07StudioControlsV1.gd'


def encoded(value):
    return json.dumps(value, sort_keys=True).encode()


def fixture_png(width, height, stage, *, level=6, filter_type=0, alpha=None, uniform=False):
    """Valid, small compressed RGB fixture; never evidence of a real render."""
    def chunk(kind, data):
        return (struct.pack('>I', len(data)) + kind + data +
                struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff))
    pixel = bytes((stage, 31, 127)) + (bytes((alpha,)) if alpha is not None else b'')
    other = bytes((stage, 47, 127)) + (bytes((alpha,)) if alpha is not None else b'')
    row = pixel * width if uniform else pixel + other * (width - 1)
    if filter_type == 1:
        channels = len(pixel)
        row = bytes((v - (row[i-channels] if i >= channels else 0)) & 255
                    for i, v in enumerate(row))
    raw = (bytes((filter_type,)) + row) * height
    return (b'\x89PNG\r\n\x1a\n' +
            chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6 if alpha is not None else 2, 0, 0, 0)) +
            chunk(b'IDAT', zlib.compress(raw, level)) + chunk(b'IEND', b''))


class CrossProofTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.native_path = Path(temp.name) / 'native.zip'
        self.web_path = Path(temp.name) / 'web.zip'
        self.native = {ART: b'fixture-art', CONTROLS: b'fixture-controls'}
        self.web = dict(self.native)
        self.rows = [dict(faction=f, lod=l, damage=d, allocated_meshes=95,
                          allocated_triangles=1996, visible_meshes=74+d,
                          visible_triangles=1364+d*100)
                     for f, l, d in itertools.product(range(-1, 8), (6, 8, 13), range(5))]
        self.workload = dict(schema=1, revision='1.4', states=self.rows)
        self.native.update({f'fixture-{i}.png': f'not-render-{i}'.encode() for i in range(16)})
        self.proof = dict(schema=1, states=135, candidate_head=HEAD, revision='1.4', art_sha256=sha(self.native[ART]),
                          controls_sha256=sha(self.native[CONTROLS]),
                          png_sha256={n: sha(v) for n, v in self.native.items() if n.endswith('.png')})
        self.manifest = dict(source_commit=HEAD, m07='V1.4', m07_entry='?unidad=m07',
                             m07_source_sha256=self.proof['art_sha256'],
                             m07_controls_sha256=self.proof['controls_sha256'], bundle_sha256='b'*64)
        self.report = []
        for (w, h), d in itertools.product(((1280, 720), (844, 390)), (0, 3)):
            name = f'm07-{w}-D{d}.png'
            self.web[name] = fixture_png(w, h, d)
            alias = "m07" if w == 1280 else "landing_ship"
            self.report.append(dict(width=w, height=h, stage=d, source_commit=HEAD,
                                    url=f"http://127.0.0.1:8127/?unidad={alias}&rev={HEAD}&dano={d}",
                                    art_sha256=self.proof['art_sha256'], controls_sha256=self.proof['controls_sha256'],
                                    bundle_sha256=self.manifest['bundle_sha256'], png_sha256=sha(self.web[name]), errors=[],
                                    info=dict(role='m07_landing', revision='1.4', stage=d, lod=13,
                                              same_selector=True, same_viewport=True, triangles=1364+d*100,
                                              visible_meshes=74+d, factions=9, damage_states=5,
                                              lod_states=3, unexpected_alpha=0, controls_visible=True,
                                              controls_in_quick_panel=True, generic_animation_hidden=True,
                                              generic_faction_hidden=True, water_visible=True,
                                              visible_smoke=d == 3, visible_fire=d == 3,
                                              compact_panel=dict(state_row=True, quick_actions=2,
                                                  min_touch_height=44, min_visible_ratio=1),
                                              viewport_width=w, viewport_height=h, frame_points=42,
                                              width_ratio=0.6, height_ratio=0.5, center_x=0.5, center_y=0.5)))

    def run_audit(self, *, diagnostic=False, omit_proof=False, refresh_workload_hash=True, require_manual=False, require_rgb=False):
        self.native['workload.json'] = encoded(self.workload)
        if refresh_workload_hash:
            self.proof['workload_sha256'] = sha(self.native['workload.json'])
        if omit_proof:
            self.native.pop('native-proof.json', None)
        else:
            self.native['native-proof.json'] = encoded(self.proof)
        self.web['studio-version.json'] = encoded(self.manifest)
        self.web['report.json'] = encoded(self.report)
        for path, entries in ((self.native_path, self.native), (self.web_path, self.web)):
            with ZipFile(path, 'w') as archive:
                for name, data in entries.items():
                    archive.writestr(name, data)
        return audit(self.native_path, self.web_path, HEAD, diagnostic=diagnostic, require_manual=require_manual, require_rgb=require_rgb)

    def rejects(self, message, **kwargs):
        with self.assertRaisesRegex(ValueError, message):
            self.run_audit(**kwargs)

    def test_valid_strict_fixture(self):
        result = self.run_audit()
        self.assertEqual(result['mode'], 'cross-proof')
        self.assertEqual(result['native_states'], 135)
        self.assertEqual(len(result['browser_cases']), 4)
        self.assertTrue(result['native_proof_present'])

    def test_diagnostic_cannot_be_approval(self):
        self.rejects('native approval proof absent', omit_proof=True)
        result = self.run_audit(omit_proof=True, diagnostic=True)
        self.assertEqual(result['mode'], 'diagnostic')
        self.assertFalse(result['native_proof_present'])

    def test_wrong_candidate(self):
        self.manifest['source_commit'] = 'c'*40
        self.rejects('WebGL candidate mismatch')

    def test_wrong_native_candidate(self):
        self.proof['candidate_head'] = 'c'*40
        self.rejects('native proof candidate mismatch')

    def test_separate_viewer(self):
        self.report[0]['info']['same_viewport'] = False
        self.rejects('not the exact shared model')

    def test_browser_runtime_error(self):
        self.report[0]['errors'] = ['synthetic runtime error']
        self.rejects('not the exact shared model')

    def test_duplicate_state(self):
        self.rows[-1] = dict(self.rows[0])
        self.rejects('invalid native state inventory')

    def test_missing_state(self):
        self.rows.pop()
        self.rejects('missing native states')

    def test_faction_parity(self):
        self.rows[-1]['visible_triangles'] += 1
        self.rejects('native faction parity mismatch')

    def test_geometry_parity(self):
        self.report[0]['info']['triangles'] += 1
        self.rejects('native/WebGL geometry parity mismatch')

    def test_native_source_replaced(self):
        self.native[ART] += b'changed'
        self.rejects('native archived source mismatch')

    def test_browser_capture_replaced(self):
        self.web['m07-844-D3.png'] += b'changed'
        self.rejects('browser screenshot hash mismatch')

    def test_native_capture_replaced(self):
        self.native['fixture-0.png'] += b'changed'
        self.rejects('native frame hash mismatch')

    def test_duplicate_browser_case(self):
        self.report[-1] = dict(self.report[0])
        self.rejects('unexpected browser case')

    def test_missing_browser_error_report(self):
        self.report[0].pop('errors')
        self.rejects('not the exact shared model')

    def test_missing_bundle_hash(self):
        self.manifest.pop('bundle_sha256')
        for row in self.report:
            row.pop('bundle_sha256')
        self.rejects('invalid WebGL bundle hash')

    def test_boolean_native_damage_state(self):
        self.rows[0]['damage'] = False
        self.rejects('invalid native state inventory')

    def test_boolean_browser_damage_state(self):
        self.report[0]['stage'] = False
        self.rejects('unexpected browser case')

    def test_inconsistent_native_proof_state_count(self):
        self.proof['states'] = 134
        self.rejects('invalid native proof schema or state count')

    def test_rehashed_invalid_png(self):
        self.web['m07-1280-D0.png'] = b'not a PNG'
        self.report[0]['png_sha256'] = sha(self.web['m07-1280-D0.png'])
        self.rejects('invalid PNG header')

    def test_rehashed_wrong_dimensions(self):
        self.web['m07-1280-D0.png'] = fixture_png(32, 32, 0)
        self.report[0]['png_sha256'] = sha(self.web['m07-1280-D0.png'])
        self.rejects('browser screenshot dimensions mismatch')

    def test_rehashed_identical_damage(self):
        self.web['m07-1280-D3.png'] = self.web['m07-1280-D0.png']
        self.report[1]['png_sha256'] = self.report[0]['png_sha256']
        self.rejects('browser damage screenshots identical')

    def test_reencoded_identical_damage_pixels(self):
        self.web['m07-1280-D3.png'] = fixture_png(1280, 720, 0, level=1)
        self.report[1]['png_sha256'] = sha(self.web['m07-1280-D3.png'])
        self.assertNotEqual(self.report[0]['png_sha256'], self.report[1]['png_sha256'])
        self.rejects('browser damage pixels identical after decoding')

    def test_decoded_hash_ignores_filter_and_opaque_alpha(self):
        base = fixture_png(12, 8, 3)
        changed = fixture_png(12, 8, 3, level=1, filter_type=1, alpha=255)
        self.assertNotEqual(sha(base), sha(changed))
        self.assertEqual(opaque_rgb_sha(base), opaque_rgb_sha(changed))

    def test_uniform_browser_capture_rejected_even_with_valid_hash(self):
        self.web['m07-1280-D0.png'] = fixture_png(1280, 720, 0, uniform=True)
        self.report[0]['png_sha256'] = sha(self.web['m07-1280-D0.png'])
        self.rejects('uniform browser framebuffer')

    def test_uniform_decoded_rgba_sub_rejected(self):
        with self.assertRaisesRegex(ValueError, 'uniform browser framebuffer'):
            opaque_rgb_sha(fixture_png(12, 8, 3, filter_type=1, alpha=255, uniform=True))

    def test_public_uniform_capture_rejected(self):
        def change(report, frames):
            frames['m07-844-D3.png'] = fixture_png(844, 390, 3, uniform=True)
            report[3]['png_sha256'] = sha(frames['m07-844-D3.png'])
        self.rejects_public('uniform browser framebuffer', change)

    def test_nonopaque_browser_capture_rejected(self):
        self.web['m07-1280-D0.png'] = fixture_png(1280, 720, 0, alpha=0)
        self.report[0]['png_sha256'] = sha(self.web['m07-1280-D0.png'])
        self.rejects('browser framebuffer is not opaque')

    def test_decoded_hash_reports_real_change(self):
        self.assertNotEqual(opaque_rgb_sha(fixture_png(12, 8, 0)),
                            opaque_rgb_sha(fixture_png(12, 8, 3)))
        result = self.run_audit()
        self.assertTrue(all(len(row['rgb_sha256']) == 64 for row in result['browser_cases']))

    def add_rgb_receipts(self):
        for row in self.report:
            name = f"m07-{row['width']}-D{row['stage']}.png"
            row['rgb_sha256'] = opaque_rgb_sha(self.web[name])

    def test_historical_rgb_receipts_optional(self):
        self.assertFalse(self.run_audit()['browser_rgb_receipts'])

    def test_required_rgb_receipts_reject_historical(self):
        self.rejects('browser decoded RGB receipt coverage incomplete', require_rgb=True)

    def test_required_rgb_receipts_accept_complete(self):
        self.add_rgb_receipts()
        self.assertTrue(self.run_audit(require_rgb=True)['browser_rgb_receipts'])

    def test_diagnostic_cannot_require_rgb(self):
        self.rejects('decoded RGB proof requires strict mode', diagnostic=True, require_rgb=True)

    def test_required_public_rgb_receipts(self):
        with self.assertRaisesRegex(ValueError, 'browser decoded RGB receipt coverage incomplete'):
            self.run_public(require_rgb=True)
        self.add_rgb_receipts()
        self.assertTrue(self.run_public(require_rgb=True)['public_rgb_receipts'])

    def test_complete_rgb_receipts(self):
        self.add_rgb_receipts()
        self.assertTrue(self.run_audit()['browser_rgb_receipts'])

    def test_partial_rgb_receipts_rejected(self):
        self.add_rgb_receipts()
        self.report[2].pop('rgb_sha256')
        self.rejects('browser decoded RGB receipt coverage incomplete')

    def test_recomputed_receipt_mismatch(self):
        self.add_rgb_receipts()
        self.report[0]['rgb_sha256'] = 'a' * 64
        self.rejects('browser decoded RGB receipt mismatch')

    def test_wrong_alias(self):
        self.report[2]['url'] = self.report[2]['url'].replace('landing_ship', 'm07')
        self.rejects('browser entry URL mismatch')

    def test_duplicate_url_stage(self):
        self.report[0]['url'] += '&dano=0'
        self.rejects('browser entry URL mismatch')

    def test_small_touch_target(self):
        self.report[0]['info']['compact_panel']['min_touch_height'] = 43
        self.rejects('browser touch target or visibility mismatch')

    def test_invisible_control(self):
        self.report[0]['info']['controls_visible'] = False
        self.rejects('browser controls not mounted')

    def test_wrong_smoke_state(self):
        self.report[1]['info']['visible_smoke'] = False
        self.rejects('browser damage effect mismatch')

    def test_clipped_frame(self):
        self.report[0]['info']['center_y'] = 0.95
        self.rejects('browser framing clipped or undersized')

    def test_nonfinite_frame(self):
        self.report[0]['info']['width_ratio'] = float('nan')
        self.rejects('browser framing clipped or undersized')

    def test_oversized_viewport(self):
        self.report[0]['info']['viewport_width'] = 1281
        self.rejects('browser viewport or frame points mismatch')

    def test_wrong_alpha(self):
        self.report[0]['info']['unexpected_alpha'] = 1
        self.rejects('browser selector inventory or alpha mismatch')

    def run_public(self, mutate=None, require_manual=False, require_rgb=False):
        self.run_audit(require_manual=require_manual, require_rgb=require_rgb)
        report = json.loads(encoded(self.report))
        frames = {n: data for n, data in self.web.items() if n.endswith('.png')}
        for row in report:
            row['url'] = row['url'].replace('http://127.0.0.1:8127/', 'https://edwinrodri12.github.io/Tarvoka/')
        if mutate:
            mutate(report, frames)
        path = self.web_path.with_name('public.zip')
        with ZipFile(path, 'w') as archive:
            archive.writestr('report.json', encoded(report))
            for name, data in frames.items():
                archive.writestr(name, data)
        return audit_public(self.native_path, self.web_path, path, HEAD, require_manual=require_manual, require_rgb=require_rgb)

    def rejects_public(self, message, mutate):
        with self.assertRaisesRegex(ValueError, message):
            self.run_public(mutate)

    def test_public_valid(self):
        result = self.run_public()
        self.assertEqual(result['mode'], 'public-cross-proof')
        self.assertEqual(len(result['public_cases']), 4)

    def test_public_animation_can_differ(self):
        def change(report, frames):
            frames['m07-1280-D3.png'] = fixture_png(1280, 720, 4)
            report[1]['png_sha256'] = sha(frames['m07-1280-D3.png'])
        result = self.run_public(change)
        self.assertFalse(result['public_cases'][1]['same_png_as_predeploy'])

    def test_public_reencoded_identical_damage_pixels(self):
        def change(report, frames):
            frames['m07-844-D3.png'] = fixture_png(844, 390, 0, level=1, filter_type=1)
            report[3]['png_sha256'] = sha(frames['m07-844-D3.png'])
        self.rejects_public('public damage pixels identical after decoding', change)

    def test_public_rgb_receipts_allow_real_animation_change(self):
        self.add_rgb_receipts()
        def change(report, frames):
            frames['m07-1280-D3.png'] = fixture_png(1280, 720, 4)
            report[1]['png_sha256'] = sha(frames['m07-1280-D3.png'])
            report[1]['rgb_sha256'] = opaque_rgb_sha(frames['m07-1280-D3.png'])
        result = self.run_public(change)
        self.assertTrue(result['public_rgb_receipts'])
        self.assertFalse(result['public_cases'][1]['same_png_as_predeploy'])

    def test_public_rgb_receipts_cannot_disappear(self):
        self.add_rgb_receipts()
        def change(report, frames):
            for row in report:
                row.pop('rgb_sha256')
        self.rejects_public('public decoded RGB receipt coverage incomplete', change)

    def test_public_rgb_receipt_mismatch(self):
        self.add_rgb_receipts()
        self.rejects_public('public decoded RGB receipt mismatch',
                            lambda r, f: r[0].update(rgb_sha256='b' * 64))

    def test_public_localhost_not_public(self):
        self.rejects_public('not the official public studio URL', lambda r, f: r[0].update(url=self.report[0]['url']))

    def test_public_wrong_path(self):
        self.rejects_public('not the official public studio URL', lambda r, f: r[0].update(url=r[0]['url'].replace('/Tarvoka/', '/other/')))

    def test_public_stale_bundle(self):
        self.rejects_public('public replay identity mismatch', lambda r, f: r[0].update(bundle_sha256='c'*64))

    def test_public_bad_geometry(self):
        self.rejects_public('public replay model parity mismatch', lambda r, f: r[0]['info'].update(triangles=1))

    def test_public_errors(self):
        self.rejects_public('public replay browser errors', lambda r, f: r[0].update(errors=['error']))

    def test_public_corrupt_frame(self):
        self.rejects_public('public screenshot hash mismatch', lambda r, f: f.update({'m07-1280-D0.png': b'changed'}))

    def test_public_missing_frame(self):
        self.rejects_public('invalid public archive inventory', lambda r, f: f.pop('m07-1280-D0.png'))

    def test_public_duplicate_case(self):
        self.rejects_public('unexpected public browser case', lambda r, f: r.__setitem__(3, dict(r[0])))

    def add_manual_proof(self):
        for row in self.report:
            if row['stage'] == 0:
                row['manual_selection'] = dict(
                    route=['m07_landing', 'apc', 'm07_landing'],
                    viewport_id='10', initial_model='11', bastion_model='12',
                    returned_model='13', bastion_focus=[-1, 0, 1, 2],
                    m07_focus=list(range(25)),
                    input='canvas mouse click, arrow keys, Enter', passed=True)
            else:
                row['manual_selection'] = None

    def test_historical_proof_without_manual_selection(self):
        self.assertEqual(self.run_audit()['manual_selector_cases'], 0)

    def test_required_manual_selector_proof(self):
        self.rejects('missing manual selector proof', require_manual=True)
        self.add_manual_proof()
        self.assertEqual(self.run_audit(require_manual=True)['manual_selector_cases'], 2)

    def test_incomplete_manual_coverage(self):
        self.add_manual_proof()
        self.report[2].pop('manual_selection')
        self.rejects('incomplete manual selector coverage')

    def test_manual_proof_on_damaged_case(self):
        self.add_manual_proof()
        self.report[1]['manual_selection'] = dict(self.report[0]['manual_selection'])
        self.rejects('manual selection on nonhealthy case')

    def test_manual_route_incorrect(self):
        self.add_manual_proof()
        self.report[0]['manual_selection']['route'] = ['apc', 'm07_landing']
        self.rejects('invalid manual selector route or input')

    def test_manual_pass_is_boolean(self):
        self.add_manual_proof()
        self.report[0]['manual_selection']['passed'] = 1
        self.rejects('invalid manual selector route or input')

    def test_manual_reused_model(self):
        self.add_manual_proof()
        self.report[0]['manual_selection']['returned_model'] = '11'
        self.rejects('invalid or reused manual selector instance identity')

    def test_manual_invalid_instance_id(self):
        self.add_manual_proof()
        self.report[0]['manual_selection']['viewport_id'] = 10
        self.rejects('invalid or reused manual selector instance identity')

    def test_manual_stalled_focus(self):
        self.add_manual_proof()
        self.report[0]['manual_selection']['bastion_focus'] = [-1, 0, 0, 2]
        self.rejects('invalid manual selector focus path')

    def test_manual_focus_same_target(self):
        self.add_manual_proof()
        self.report[0]['manual_selection']['m07_focus'] = [-1, 0, 1, 2]
        self.rejects('manual selector targets coincide')

    def test_public_manual_ids_are_session_local(self):
        self.add_manual_proof()
        def change(report, frames):
            report[0]['manual_selection'].update(viewport_id='20', initial_model='21',
                                                 bastion_model='22', returned_model='23')
        result = self.run_public(change, require_manual=True)
        self.assertEqual(result['public_manual_selector_cases'], 2)

    def test_public_manual_evidence_cannot_disappear(self):
        self.add_manual_proof()
        self.rejects_public('missing manual selector proof',
                            lambda r, f: r[0].pop('manual_selection'))

    def test_diagnostic_cannot_require_manual(self):
        self.rejects('manual selector proof requires strict mode',
                     diagnostic=True, require_manual=True)

    def test_workload_hash(self):
        self.proof['workload_sha256'] = '0'*64
        self.rejects('native workload hash mismatch', refresh_workload_hash=False)


if __name__ == '__main__':
    unittest.main()
