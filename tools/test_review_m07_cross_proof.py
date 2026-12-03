"""Regression fixtures for the M07 cross-proof gate, not render evidence."""
import itertools
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from review_m07_cross_proof import audit, sha

HEAD = 'a' * 40
ART = 'M07LandingShipV1.gd'
CONTROLS = 'M07StudioControlsV1.gd'


def encoded(value):
    return json.dumps(value, sort_keys=True).encode()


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
            self.web[name] = name.encode()
            self.report.append(dict(width=w, height=h, stage=d, source_commit=HEAD,
                                    art_sha256=self.proof['art_sha256'], controls_sha256=self.proof['controls_sha256'],
                                    bundle_sha256=self.manifest['bundle_sha256'], png_sha256=sha(self.web[name]), errors=[],
                                    info=dict(role='m07_landing', revision='1.4', stage=d, lod=13,
                                              same_selector=True, same_viewport=True, triangles=1364+d*100,
                                              visible_meshes=74+d)))

    def run_audit(self, *, diagnostic=False, omit_proof=False, refresh_workload_hash=True):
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
        return audit(self.native_path, self.web_path, HEAD, diagnostic=diagnostic)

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

    def test_workload_hash(self):
        self.proof['workload_sha256'] = '0'*64
        self.rejects('native workload hash mismatch', refresh_workload_hash=False)


if __name__ == '__main__':
    unittest.main()
