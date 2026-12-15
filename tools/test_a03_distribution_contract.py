"""Synthetic archive and source fixtures, not real Android or Web exports."""
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

import a03_distribution_contract as c


class DistributionTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.ui = self.root / c.UI
        self.ui.mkdir(parents=True)
        self.apk = self.root / 'fixture.apk'
        self.write('UnitModels3D', '"loitering" A03Art.build(faction,art_level)')
        self.write('BastionStudioAdapter', 'A03PreviewArt A03Playback "a03","loitering","municion_merodeadora" func _a03_rebuild(')
        self.write(c.ART, 'const REVISION:String="1.6.0"')
        self.write(c.PLAYBACK, 'playback')
        self.write(c.ACTIONS, 'actions')
        self.write('BattleTerrain3D', 'A03Actions')
        self.write('Battle3DMapView', 'A03Actions')
        self.entries = {}
        for stem in c.APK_STEMS:
            base = 'scripts/ui/' + stem
            self.entries['assets/' + base + '.gdc'] = b'GDSC' + bytes(16)
            self.entries['assets/' + base + '.gd.remap'] = ('[remap]\n\npath="res://' + base + '.gdc"\n').encode()

    def write(self, stem, content):
        (self.ui / (stem + '.gd')).write_text(content)

    def audit(self, entries=None):
        with ZipFile(self.apk, 'w') as z:
            for name, data in (self.entries if entries is None else entries).items():
                z.writestr(name, data)
        return c.audit_apk(self.root, self.apk)

    def test_identity_and_hash_change(self):
        before = c.source_identity(self.root)
        self.assertEqual(before['a03'], 'V1.6.0 EN REVISION')
        self.assertEqual(before['a03_entry'], '?unidad=a03')
        self.write(c.PLAYBACK, 'changed')
        self.assertNotEqual(before['a03_playback_sha256'], c.source_identity(self.root)['a03_playback_sha256'])

    def test_partial_sources(self):
        (self.ui / (c.PLAYBACK + '.gd')).unlink()
        with self.assertRaisesRegex(ValueError, 'Incomplete'):
            c.source_identity(self.root)

    def test_absent_candidate(self):
        for stem in (c.ART, c.PLAYBACK, c.ACTIONS):
            (self.ui / (stem + '.gd')).unlink()
        self.write('UnitModels3D', 'legacy')
        self.write('BastionStudioAdapter', 'legacy')
        self.assertEqual(c.source_identity(self.root), {})

    def test_bad_revision(self):
        self.write(c.ART, 'const REVISION:String="bad"')
        with self.assertRaisesRegex(ValueError, 'revision'):
            c.source_identity(self.root)

    def test_missing_factory(self):
        self.write('UnitModels3D', '"loitering"')
        with self.assertRaisesRegex(ValueError, 'factory'):
            c.source_identity(self.root)

    def test_missing_alias(self):
        self.write('BastionStudioAdapter', 'A03PreviewArt A03Playback')
        with self.assertRaisesRegex(ValueError, 'Studio entry'):
            c.source_identity(self.root)

    def test_missing_tactical_wiring(self):
        self.write('Battle3DMapView', 'legacy')
        with self.assertRaisesRegex(ValueError, 'tactical wiring'):
            c.source_identity(self.root)

    def test_web_package_delegate(self):
        paths = ['res://scripts/ui/' + stem + suffix for stem in c.WEB_STEMS for suffix in ('.gdc', '.gd.remap')]
        module = types.SimpleNamespace(inspect_pack=lambda pack, finish, stems: {'resources': {p: {'bytes': 20} for p in paths}})
        with patch.dict(sys.modules, {'review_a08_pck': module}):
            self.assertEqual(len(c.web_identity(self.root, b'fixture')['a03_web_resources']), 8)
            paths.pop()
            with self.assertRaisesRegex(ValueError, 'Incomplete A03 compiled'):
                c.web_identity(self.root, b'fixture')

    def test_valid_apk(self):
        result = self.audit()
        self.assertEqual(len(result['compiled_resources']), 10)
        self.assertFalse(result['android_runtime_tested'])
        self.assertFalse(result['artistic_approval'])

    def test_missing_every_module_resource(self):
        for path in self.entries:
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, 'Missing'):
                self.audit({k:v for k,v in self.entries.items() if k != path})

    def test_invalid_every_module_resource(self):
        for path in self.entries:
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, 'Invalid'):
                self.audit(dict(self.entries, **{path: b'broken'}))

    def test_inspection_leak(self):
        for suffix in ('.gd', '.gdc', '.gd.remap'):
            with self.subTest(suffix=suffix), self.assertRaisesRegex(ValueError, 'leaked'):
                self.audit(dict(self.entries, **{'assets/scripts/ui/' + c.PLAYBACK + suffix: b'bad'}))

    def test_normalized_alias(self):
        path = next(iter(self.entries))
        with self.assertRaisesRegex(ValueError, 'Duplicate normalized'):
            self.audit(dict(self.entries, **{path.replace('assets/', 'assets/res://'): b'bad'}))

    def test_raw_source(self):
        with self.assertRaisesRegex(ValueError, 'raw'):
            self.audit(dict(self.entries, **{'assets/scripts/ui/' + c.ART + '.gd': b'bad'}))


if __name__ == '__main__':
    unittest.main(verbosity=2)
