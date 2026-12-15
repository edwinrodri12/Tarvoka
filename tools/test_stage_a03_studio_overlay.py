"""Synthetic historical Studio overlay fixtures, not a Pages build."""
import tempfile
import unittest
from pathlib import Path

import a03_distribution_contract as c
import stage_a03_studio_overlay as o


class OverlayTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.source = Path(tmp.name) / 'source'
        self.target = Path(tmp.name) / 'target'
        self.commit = 'a' * 40
        for root in (self.source, self.target):
            self.put(root, o.SHARED[0], '"loitering" A03Art.build(faction,art_level)')
            self.put(root, o.SHARED[1], 'A03PreviewArt A03Playback "a03","loitering","municion_merodeadora" func _a03_rebuild(')
            self.put(root, o.SHARED[2], 'A03Actions')
        for name in o.FILES:
            self.put(self.source, name, name)
        self.put(self.source, o.FILES[0], 'const REVISION:String="1.6.0"')
        self.put(self.source, 'scripts/ui/Battle3DMapView.gd', 'A03Actions')
        self.put(self.target, 'scripts/ui/Battle3DMapView.gd', 'historical map')

    def put(self, root, path, text):
        p = root / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)

    def stage(self):
        return o.stage(self.source, self.target, self.commit)

    def test_exact_overlay(self):
        result = self.stage()
        self.assertEqual(set(result['files']), set(o.FILES))
        self.assertEqual((self.target / 'scripts/ui/Battle3DMapView.gd').read_text(), 'historical map')
        identity = o.verify(self.target, result, self.commit)
        self.assertEqual(identity['a03_source_scope'], 'assembled_studio')
        self.assertNotIn('a03_map_sha256', identity)
        with self.assertRaisesRegex(ValueError, 'tactical wiring'):
            c.source_identity(self.target)

    def test_partial_source_fails_before_copy(self):
        (self.source / o.FILES[-1]).unlink()
        with self.assertRaises(FileNotFoundError):
            self.stage()
        self.assertFalse((self.target / o.FILES[0]).exists())

    def test_mismatched_shared_fails_before_copy(self):
        for path in o.SHARED:
            with self.subTest(path=path):
                self.put(self.target, path, 'wrong')
                with self.assertRaisesRegex(ValueError, 'shared source differs'):
                    self.stage()
                self.assertFalse((self.target / o.FILES[0]).exists())
                self.put(self.target, path, (self.source / path).read_text())

    def test_missing_tactical_wiring(self):
        self.put(self.source, 'scripts/ui/Battle3DMapView.gd', 'old')
        with self.assertRaisesRegex(ValueError, 'tactical wiring'):
            self.stage()

    def test_mutated_overlay(self):
        result = self.stage()
        for path in o.FILES:
            with self.subTest(path=path):
                self.put(self.target, path, 'wrong')
                with self.assertRaisesRegex(ValueError, 'overlay changed'):
                    o.verify(self.target, result, self.commit)
                self.put(self.target, path, (self.source / path).read_text())

    def test_wrong_commit_or_incomplete_receipt(self):
        result = self.stage()
        with self.assertRaisesRegex(ValueError, 'source mismatch'):
            o.verify(self.target, result, 'b' * 40)
        del result['files'][o.FILES[0]]
        with self.assertRaisesRegex(ValueError, 'Incomplete'):
            o.verify(self.target, result, self.commit)

    def test_preserve_other_units_overlay(self):
        result = self.stage()
        path = o.SHARED[1]
        old = (self.target / path).read_text()
        self.put(self.target, path, old + '\nA06 changes')
        new = o.verify(self.target, result, self.commit)
        self.assertNotEqual(new['a03_adapter_sha256'], result['original_identity']['a03_adapter_sha256'])
        self.put(self.target, path, 'removed A03')
        with self.assertRaisesRegex(ValueError, 'Studio entry'):
            o.verify(self.target, result, self.commit)


if __name__ == '__main__':
    unittest.main(verbosity=2)
