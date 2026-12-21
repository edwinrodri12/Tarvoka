"""Synthetic resource archives, not evidence of a Godot APK export."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile

from audit_android_studio_boundary import M04_COMPILED, inspect, resource_names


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
            return ["AndroidManifest.xml", "lib/arm64-v8a/libgodot_android.so"] + ["assets/" + n for n in names]
        return ["res://" + n for n in names]

    def archive(self, names, payloads=None):
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(self.path, "w", compression=zipfile.ZIP_DEFLATED) as output:
                for name in names:
                    output.writestr(name, (payloads or {}).get(name, b"fixture"))
        return self.path

    def test_compiled_campaign_routes(self):
        root = Path(self.tmp.name)
        payloads = {}
        scripts = ["scripts/ui/Main.gd", "scripts/ui/OrderPractice.gd",
                   "scripts/audio/CampaignAudioRouter.gd"]
        for path in scripts:
            source = root / path
            source.parent.mkdir(parents=True, exist_ok=True)
            source.write_text("extends Node\n")
            payloads["assets/" + path + ".remap"] = f'[remap]\npath="res://{path}c"\n'.encode()
            payloads["assets/" + path + "c"] = b"GDSC" + bytes(16)
        (root / "scenes").mkdir()
        for name in ["Main"] + [f"CampaignChapter{i:02d}" for i in range(1, 51)]:
            scene = f"scenes/{name}.tscn"
            (root / scene).write_text('[ext_resource type="Script" path="res://scripts/ui/Main.gd"]')
            binary = f".godot/exported/1/export-{'a'*32}-{name}.scn"
            payloads["assets/" + scene + ".remap"] = f'[remap]\npath="res://{binary}"\n'.encode()
            payloads["assets/" + binary] = b"RSRC" + bytes(16)
        names = set(self.pack(True)) | set(payloads)
        inspect(self.archive(names, payloads), apk=True, project=root)
        for omitted in ["assets/scenes/CampaignChapter50.tscn.remap", "assets/scripts/ui/Main.gdc"]:
            with self.assertRaisesRegex(ValueError, "Android remap"):
                inspect(self.archive(names - {omitted}, payloads), apk=True, project=root)
        (root / scripts[0]).write_text('const HUD = preload("res://scripts/ui/Lost.gd")')
        with self.assertRaisesRegex(ValueError, "Missing packaged dependencies"):
            inspect(self.archive(names, payloads), apk=True, project=root)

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
               "scripts/ui/M04StudioControlsV1.gdc",
               "scripts/ui/M04StudioFrameV1.gd.remap",
               "scenes/UnitArtStudio.tscn.remap",
               "tests/android_update_persistence/runner.gdc",
               "assets/tests/legacy.gdc",
               "backend/postgres/settings.json",
               "scripts/online/OnlineNavigation.gdc",
               "scenes/OnlineLobbyPrototype.tscn.remap",
               "scenes/WorkshopNavigation.tscn",
               ".godot/exported/123/export-17ab01-CommunityMapEditorPrototype.scn",
               "scenes/G11AndroidStressLab.tscn.remap",
               ".godot/exported/123/export-aef120-G11AndroidStressLab.scn",
               "scripts/ui/G11AndroidPerfLab.gdc",
               "scripts/ui/G11PerfSamples.gdc",
               "scripts/ui/G11PerfSamples.gd.remap",
               "docs/sfx_pcm_v32_reference.json",
               "assets/generated/sfx_pcm_v32/bake-timing.json",
               "scripts/ui/M07StudioFrameV16.gdc",
               "scripts/ui/M08StudioControlsV1.gd.remap",
               "scripts/ui/G13InspectionStudio.gdc",
               "tools/export_unit_atlas.gdc",
               "tools/bake_sfx_bank.gd.remap",
               "tools/music/ost43_sources/borrador.mid",
               "qa_sfx_audition/clip.wav.import",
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

    def naval_payloads(self):
        result = {}
        for stem in M04_COMPILED:
            path = "scripts/ui/" + stem
            result["assets/" + path + ".gdc"] = b"GDSC" + bytes(16)
            result["assets/" + path + ".gd.remap"] = (
                '[remap]\n\npath="res://' + path + '.gdc"\n').encode()
        return result

    def test_m04_required_compiled_modules(self):
        payloads = self.naval_payloads()
        names = self.pack(True) + list(payloads)
        self.assertIn("scripts/ui/M04BattleMotionV1.gdc",
                      inspect(self.archive(names, payloads), True, True))
        for missing in payloads:
            with self.subTest(missing=missing), self.assertRaisesRegex(ValueError, "Missing compiled naval module"):
                inspect(self.archive([n for n in names if n != missing], payloads), True, True)
        for name in payloads:
            for broken in (b"GDSC", b"wrong" + bytes(16)) if name.endswith(".gdc") else (b"", b'[remap]\npath="res://wrong.gdc"\n'):
                with self.subTest(name=name, broken=broken), self.assertRaisesRegex(ValueError, "Invalid"):
                    inspect(self.archive(names, dict(payloads, **{name:broken})), True, True)
        with self.assertRaisesRegex(ValueError, "requires APK"):
            inspect(self.archive(self.pack(False)), False, True)

    def test_m04_flag_fails_closed_with_optimized_python(self):
        script = Path(__file__).with_name("audit_android_studio_boundary.py")
        payloads = self.naval_payloads()
        for names, expected in ((self.pack(True) + list(payloads), 0),
                                (self.pack(True), 1)):
            self.archive(names, payloads)
            result = subprocess.run([sys.executable, "-O", str(script), str(self.path),
                                     "--apk", "--require-m04-motion"],
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, expected, result.stderr)
            if expected:
                self.assertNotIn("PASS", result.stdout)
                self.assertIn("Missing compiled naval module", result.stderr)
            else:
                self.assertIn("8 GDSC/remap pairs", result.stdout)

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
