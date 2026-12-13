import subprocess
import tempfile
import unittest
from pathlib import Path

from android_source_manifest import REQUIRED, WORKFLOW, HELPERS, expected_paths, manifest, verify


class SourceManifestTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.patterns = sorted(REQUIRED | {'scripts/ui/Main.gd'})
        for name in (REQUIRED - {HELPERS, WORKFLOW}) | {'scripts/ui/Main.gd', 'tests/helpers/one.gd', 'tests/helpers/nested/two.gd'}:
            self.write(name, name+'\n')
        self.write_workflow()
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)
        subprocess.run(['git', 'add', '.'], cwd=self.root, check=True)
        self.path = self.root/'manifest.sha256'

    def write(self, name, value):
        path = self.root/name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(value, encoding='utf-8')

    def write_workflow(self):
        self.write(WORKFLOW, 'name: fixture\non:\n  pull_request:\n    paths:\n' +
                   ''.join(f"      - '{p}'\n" for p in self.patterns) + '  workflow_dispatch:\n')

    def receipt(self):
        result = manifest(self.root)
        self.path.write_bytes(result.encode())
        return result

    def test_exact_inventory_includes_nested_tracked_helpers_and_preset(self):
        self.write('tests/helpers/generated.gd.uid', 'untracked')
        paths = expected_paths(self.root)
        self.assertIn('tests/helpers/nested/two.gd', paths)
        self.assertIn('export_presets.cfg', paths)
        self.assertNotIn('tests/helpers/generated.gd.uid', paths)
        data = self.receipt()
        self.assertEqual(verify(self.root, self.path), len(paths))
        self.assertEqual(len(data.splitlines()), len(paths))

    def test_truncated_duplicate_reordered_or_foreign_manifest_refused(self):
        lines = self.receipt().splitlines(keepends=True)
        for altered in (lines[:-1], lines+[lines[0]], lines[::-1], lines+['0'*64+'  foreign.gd\n']):
            with self.subTest(altered=len(altered)):
                self.path.write_text(''.join(altered))
                with self.assertRaisesRegex(ValueError, 'inventory or SHA'):
                    verify(self.root, self.path)

    def test_content_tampering_and_preset_restore(self):
        self.receipt()
        for name in ('scripts/ui/Main.gd', 'tests/helpers/one.gd', 'export_presets.cfg'):
            with self.subTest(name=name):
                self.write(name, 'mutated')
                with self.assertRaisesRegex(ValueError, 'inventory or SHA'):
                    verify(self.root, self.path)
                self.write(name, name+'\n')
                verify(self.root, self.path)

    def test_unexpected_patterns_and_duplicate_triggers_refused(self):
        original = list(self.patterns)
        for extra in ('../outside', '/tmp/outside', 'foo/**', 'project.godot', 'scripts/./other.gd'):
            with self.subTest(extra=extra):
                self.patterns = original+[extra]
                self.write_workflow()
                with self.assertRaises(ValueError):
                    expected_paths(self.root)
        self.patterns = [p for p in original if p != 'project.godot']
        self.write_workflow()
        with self.assertRaises(ValueError):
            expected_paths(self.root)

    def test_missing_or_symlink_source_refused(self):
        path = self.root/'scripts/ui/Main.gd'
        path.unlink()
        with self.assertRaisesRegex(ValueError, 'Missing or unsafe source'):
            manifest(self.root)
        path.symlink_to(self.root/'project.godot')
        with self.assertRaisesRegex(ValueError, 'Missing or unsafe source'):
            manifest(self.root)

    def test_new_tracked_helper_invalidates_previous_manifest(self):
        self.receipt()
        self.write('tests/helpers/new.gd', 'new')
        subprocess.run(['git', 'add', 'tests/helpers/new.gd'], cwd=self.root, check=True)
        with self.assertRaisesRegex(ValueError, 'inventory or SHA'):
            verify(self.root, self.path)


if __name__ == '__main__':
    unittest.main(verbosity=2)
