from pathlib import Path
from tempfile import TemporaryDirectory
import shutil
import unittest
from stage_guard_studio_dependencies import ADAPTER, UI, stage

SOURCE = Path(__file__).resolve().parents[1]


class GuardSourceClosureTests(unittest.TestCase):
    def setUp(self):
        self.temp = TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        self.source = root / "source"
        self.staged = root / "stage"
        for folder in (self.source, self.staged):
            (folder / UI).mkdir(parents=True)
        self.put(self.source, ADAPTER, 'const Root=preload("res://scripts/ui/InfantryGuardIntegralReview.gd")')
        shutil.copyfile(self.source / ADAPTER, self.staged / ADAPTER)
        self.put(self.source, UI / "InfantryGuardIntegralReview.gd", 'const Next=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")')
        self.put(self.source, UI / "InfantryGuardBodyPreset.gd", 'const Back=preload("res://scripts/ui/InfantryGuardIntegralReview.gd")')
        self.put(self.source, UI / "InfantryGuardUnrelated.gd", "extends RefCounted")

    @staticmethod
    def put(root, path, value):
        (root / path).write_text(value + "\n")

    def test_transitive_cycle_and_stale_target(self):
        self.put(self.staged, UI / "InfantryGuardBodyPreset.gd", "stale")
        receipt = stage(self.source, self.staged)
        self.assertEqual(len(receipt), 2)
        self.assertEqual(stage(self.source, self.staged, True), receipt)
        self.assertFalse((self.staged / UI / "InfantryGuardUnrelated.gd").exists())
        self.put(self.staged, UI / "InfantryGuardBodyPreset.gd", "changed")
        with self.assertRaises(ValueError):
            stage(self.source, self.staged, True)

    def test_missing_dependency_is_transactional(self):
        (self.source / UI / "InfantryGuardBodyPreset.gd").unlink()
        with self.assertRaises(ValueError):
            stage(self.source, self.staged)
        self.assertFalse((self.staged / UI / "InfantryGuardIntegralReview.gd").exists())

    def test_wrong_root_rejected(self):
        self.put(self.staged, ADAPTER, "historical adapter")
        with self.assertRaises(ValueError):
            stage(self.source, self.staged)

    def test_redirect_rejected(self):
        (self.staged / UI / "InfantryGuardBodyPreset.gd").symlink_to(self.source / UI / "InfantryGuardBodyPreset.gd")
        with self.assertRaises(ValueError):
            stage(self.source, self.staged)

    def test_actual_current_source(self):
        shutil.copyfile(SOURCE / ADAPTER, self.staged / ADAPTER)
        receipt = stage(SOURCE, self.staged)
        self.assertIn("scripts/ui/InfantryGuardIntegralReview.gd", receipt)
        self.assertGreaterEqual(len(receipt), 32)
        self.assertEqual(stage(SOURCE, self.staged, True), receipt)
        for path in receipt:
            self.assertEqual((SOURCE / path).read_bytes(), (self.staged / path).read_bytes())
        print(f"PASS actual Guard Studio closure: {len(receipt)} modules")


if __name__ == "__main__":
    unittest.main()
