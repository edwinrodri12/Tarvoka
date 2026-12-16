import tempfile
import unittest
from pathlib import Path

from export_native_studio import ROOT, SCENE, dependencies


class StudioPackTests(unittest.TestCase):
    def test_shipped_inspector(self):
        paths = dependencies(ROOT)
        self.assertIn("scripts/ui/CombinedArtStudioWeb.gd", paths)
        self.assertIn("scripts/ui/TankTrackAlignmentV31.gd", paths)
        self.assertIn("scripts/ui/BastionStudioAdapter.gd", paths)
        self.assertNotIn("scripts/ui/Main.gd", paths)
        self.assertFalse(any(k.startswith("scripts/online/") for k in paths))

    def test_inheritance_and_load_cycle(self):
        with tempfile.TemporaryDirectory() as directory:
            project = Path(directory)
            (project/"scenes").mkdir()
            (project/"scripts").mkdir()
            (project/SCENE).write_text('path="res://scripts/view.gd"')
            (project/"scripts/view.gd").write_text('extends "res://scripts/base.gd"')
            (project/"scripts/base.gd").write_text("load('res://scripts/view.gd')")
            self.assertEqual(dependencies(project), [SCENE, "scripts/base.gd", "scripts/view.gd"])

    def test_no_other_scene_or_outside_path(self):
        with tempfile.TemporaryDirectory() as directory:
            project = Path(directory)
            (project/"scenes").mkdir()
            (project/"scenes/other.tscn").touch()
            for path in ["scenes/other.tscn", "scripts/../../unrelated.gd"]:
                (project/SCENE).write_text(f'path="res://{path}"')
                with self.assertRaises(ValueError):
                    dependencies(project)
