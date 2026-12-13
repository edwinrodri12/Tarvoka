"""Synthetic resource archives, not evidence of a Godot APK export."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile

from audit_android_studio_boundary import inspect, resource_names, remap_targets, verify_apk_remaps


class BoundaryFixtures(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name) / "fixture.zip"

    def pack(self, apk=False):
        names = ["scenes/Main.tscn.remap", "project.binary", "scripts/ui/Main.gdc"]
        names += [f".godot/imported/hq_{faction}.png-deadbeef.ctex"
                  for faction in [str(i) for i in range(8)] + ["neutral"]]
        if apk:
            names.append(".godot/exported/133200997/export-" + "b" * 32 + "-Main.scn")
            return ["AndroidManifest.xml", "lib/arm64-v8a/libgodot_android.so"] + ["assets/" + n for n in names]
        return ["res://" + n for n in names]

    def archive(self, names):
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(self.path, "w", compression=zipfile.ZIP_DEFLATED) as output:
                for name in names:
                    raw = b"fixture"
                    if name == "assets/scenes/Main.tscn.remap":
                        raw = ('[remap]\npath="res://.godot/exported/133200997/export-' + "b" * 32 + '-Main.scn"\n').encode()
                    output.writestr(name, raw)
        return self.path

    def test_valid_export_pack_and_apk(self):
        for apk in (False, True):
            with self.subTest(apk=apk):
                names = inspect(self.archive(self.pack(apk)), apk)
                self.assertIn("project.binary", names)
                self.assertIn("scenes/Main.tscn.remap", names)
                self.assertNotIn("AndroidManifest.xml", names)

    def test_forbidden_authoring_and_qa_resources(self):
        bad = ("scripts/ui/CombinedArtStudioWeb.gdc",
               "scripts/ui/Headquarters3D.gd.remap",
               "scenes/UnitArtStudio.tscn.remap",
               "tests/android_update_persistence/runner.gdc",
               "assets/tests/legacy.gdc",
               "qa_android_update/runner.tscn.remap",
               "qa_android_engineer/runner.gdc",
               "lifecycle-input/battle-reference.json",
               "battle-reference.sha256",
               "pending-reference.json",
               "pending-reference.sha256",
               "artifacts/android_playable/frame-receipt.json")
        for apk in (False, True):
            for name in bad:
                prefix = "assets/" if apk else "res://"
                with self.subTest(apk=apk, name=name), self.assertRaisesRegex(ValueError, "leaked"):
                    inspect(self.archive(self.pack(apk) + [prefix + name]), apk)

    def test_dedicated_lab_and_compiled_scenes(self):
        exported = ".godot/exported/133200997/export-" + "a" * 32 + "-"
        bad = ("scenes/G11AndroidStressLab.tscn", "scenes/G11AndroidStressLab.tscn.remap",
               "scripts/ui/G11AndroidPerfLab.gd", "scripts/ui/G11AndroidPerfLab.gdc",
               "scripts/ui/G11AndroidPerfLab.gd.remap", exported + "G11AndroidStressLab.scn",
               exported + "UnitArtStudio.scn")
        allowed = (exported + "Main.scn", exported + "CampaignChapter50.scn",
                   "scripts/ui/G11MobileLOD.gdc", "scripts/ui/G11FinalAuditV33.gdc")
        for apk in (False, True):
            prefix = "assets/" if apk else "res://"
            good = self.pack(apk) + [prefix + n for n in allowed]
            self.assertTrue(inspect(self.archive(good), apk))
            for name in bad:
                with self.subTest(apk=apk, name=name), self.assertRaisesRegex(ValueError, "leaked"):
                    inspect(self.archive(good + [prefix + name]), apk)

    def test_missing_playable_scene_and_sprites(self):
        for token, error in (("scenes/Main", "Missing playable scene"),
                             ("hq_neutral", "Missing baked HQ sprite"),
                             ("project.binary", "Missing compiled"),
                             ("AndroidManifest", "Missing APK manifest")):
            with self.subTest(token=token), self.assertRaisesRegex(ValueError, error):
                inspect(self.archive([n for n in self.pack(True) if token not in n]), True)

    def test_reject_duplicate_and_alias_paths(self):
        names = self.pack(True)
        with self.assertRaisesRegex(ValueError, "Duplicate archive"):
            inspect(self.archive(names + [names[-1]]), True)
        with self.assertRaisesRegex(ValueError, "Duplicate normalized"):
            resource_names(["res://scenes/Main.tscn", "scenes/Main.tscn"], False)
        for path in ("assets/../tests/a.gdc", "assets/scenes//Main.tscn",
                     "assets/scenes/./Main.tscn", "assets/qa_android_update\\runner.gdc"):
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, "Ambiguous"):
                inspect(self.archive(names + [path]), True)

    def test_apk_remap_integrity(self):
        names = self.pack(True)
        with self.assertRaisesRegex(ValueError, "Missing or empty remap target"):
            inspect(self.archive([n for n in names if not n.endswith("-Main.scn")]), True)
        with zipfile.ZipFile(self.path, "w") as output:
            output.writestr("assets/texture.png.import", b'[remap]\npath="res://.godot/imported/texture.ctex"\n\0')
            output.writestr("assets/.godot/imported/texture.ctex", b"")
        with zipfile.ZipFile(self.path) as z, self.assertRaisesRegex(ValueError, "Missing or empty remap target"):
            verify_apk_remaps(z)
        with zipfile.ZipFile(self.path, "w") as output:
            output.writestr("assets/texture.png.import", b'[remap]\npath.etc2="res://.godot/imported/texture.ctex"\n\0')
            output.writestr("assets/.godot/imported/texture.ctex", b"texture")
        with zipfile.ZipFile(self.path) as z:
            self.assertEqual(verify_apk_remaps(z), 1)

    def test_remap_paths_reject_ambiguity(self):
        good = b'[remap]\npath="res://scenes/Main.scn"\n'
        self.assertEqual(remap_targets(good, "main.remap"), ("scenes/Main.scn",))
        for raw in (b"", good + b'[remap]\n', good + b'path="res://other.scn"\n',
                    b'[remap]\npath="res://../other.scn"\n',
                    b'[remap]\npath="res://scenes/Main.tscn.remap"\n',
                    b'[remap]\npath="res://scripts/ui/G11AndroidPerfLab.gdc"\n',
                    b'[remap]\npath="file:///tmp/other.scn"\n', good + b'\0\0', b'\xff'):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                remap_targets(raw, "main.remap")
        self.assertEqual(remap_targets(b'[remap]\npath.etc2="res://a.ctex"\npath.astc="res://b.ctex"\n\0', "texture.import"),
                         ("a.ctex", "b.ctex"))

    def test_cli_failure_even_with_optimized_python(self):
        script = Path(__file__).with_name("audit_android_studio_boundary.py")
        for names, expected in ((self.pack(True), 0), (self.pack(True) + ["assets/tests/a.gdc"], 1)):
            self.archive(names)
            result = subprocess.run([sys.executable, "-O", str(script), str(self.path), "--apk"],
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, expected, result.stderr)
            if expected:
                self.assertNotIn("PASS", result.stdout)
                self.assertIn("leaked", result.stderr)
            else:
                self.assertIn("PASS Android playable APK boundary", result.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
