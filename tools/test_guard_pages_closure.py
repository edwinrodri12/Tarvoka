import copy
import tempfile
import unittest
from pathlib import Path

import guard_pages_closure as guard

SHA = 'a' * 40


class ClosureTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.src = Path(self.tmp.name) / 'source'
        self.dst = Path(self.tmp.name) / 'target'
        for root in (self.src, self.dst):
            for name in guard.ROOTS:
                self.write(root, name, b'extends Node\n')

    def write(self, root, name, data):
        p = root / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data)

    def refs(self, names):
        return b'\n'.join(b'const X%d = preload("res://%s")' % (i, n.encode()) for i, n in enumerate(sorted(names)))

    def fixture(self):
        for root in (self.src, self.dst):
            self.write(root, guard.ROOTS[0], self.refs([guard.PRESET]))
        self.write(self.src, guard.PRESET, self.refs(guard.REQUIRED))
        nested = 'scripts/ui/InfantryGuardNested.gd'
        for name in guard.REQUIRED:
            self.write(self.src, name, self.refs([nested]))
        self.write(self.src, nested, self.refs([guard.PRESET]))
        self.write(self.src, 'scripts/ui/InfantryGuardUnused.gd', b'unused')
        self.write(self.dst, 'scripts/ui/Unrelated.gd', b'preserve')
        return nested

    def test_exact_transitive_cycle_and_stale_overlay(self):
        nested = self.fixture()
        self.write(self.dst, nested, b'stale')
        r = guard.capture(self.src, self.dst, SHA)
        self.assertEqual(set(r['files']), guard.REQUIRED | {guard.PRESET, nested})
        self.assertEqual(guard.verify(self.dst, r, SHA)['guard_dependency_count'], 14)
        self.assertFalse((self.dst / 'scripts/ui/InfantryGuardUnused.gd').exists())
        self.assertEqual((self.dst / 'scripts/ui/Unrelated.gd').read_bytes(), b'preserve')

    def test_legacy_without_guard(self):
        r = guard.capture(self.src, self.dst, SHA)
        self.assertEqual(guard.verify(self.dst, r, SHA)['guard_dependency_count'], 0)

    def test_missing_dependency_does_not_copy_partial_tree(self):
        nested = self.fixture()
        (self.src / nested).unlink()
        with self.assertRaisesRegex(ValueError, 'missing regular source'):
            guard.capture(self.src, self.dst, SHA)
        self.assertFalse((self.dst / guard.PRESET).exists())

    def test_missing_layer_reference(self):
        self.fixture()
        self.write(self.src, guard.PRESET, self.refs(guard.REQUIRED - {min(guard.REQUIRED)}))
        with self.assertRaisesRegex(ValueError, 'incomplete twelve-layer'):
            guard.capture(self.src, self.dst, SHA)

    def test_root_mismatch(self):
        self.fixture()
        self.write(self.dst, guard.ROOTS[1], b'changed')
        with self.assertRaisesRegex(ValueError, 'overlay root differs'):
            guard.capture(self.src, self.dst, SHA)

    def test_after_export_tampering(self):
        nested = self.fixture()
        r = guard.capture(self.src, self.dst, SHA)
        self.write(self.dst, nested, b'changed')
        with self.assertRaisesRegex(ValueError, 'inventory differs'):
            guard.verify(self.dst, r, SHA)

    def test_receipt_incomplete_or_wrong_commit(self):
        self.fixture()
        r = guard.capture(self.src, self.dst, SHA)
        bad = copy.deepcopy(r)
        del bad['files'][guard.PRESET]
        with self.assertRaises(ValueError): guard.verify(self.dst, bad, SHA)
        with self.assertRaises(ValueError): guard.verify(self.dst, r, 'b' * 40)

    def test_symlink_rejected_without_overwrite(self):
        self.fixture()
        external = Path(self.tmp.name) / 'outside.gd'
        external.write_bytes(b'outside')
        p = self.dst / guard.PRESET
        p.symlink_to(external)
        with self.assertRaisesRegex(ValueError, 'unsafe destination'):
            guard.capture(self.src, self.dst, SHA)
        self.assertEqual(external.read_bytes(), b'outside')

    def test_missing_root_reference_after_export(self):
        self.fixture()
        r = guard.capture(self.src, self.dst, SHA)
        self.write(self.dst, guard.ROOTS[0], b'extends Node\n')
        with self.assertRaisesRegex(ValueError, 'inventory differs'):
            guard.verify(self.dst, r, SHA)


if __name__ == '__main__':
    unittest.main()
