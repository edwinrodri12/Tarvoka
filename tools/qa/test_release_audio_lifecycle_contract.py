"""Source contract for the combined audio/credits Android QA workflow.

Checks the explicit expected layout in both capture and independent replay,
and that the exported APK's source receipt covers the new integration.
Not an emulator or runtime test.
"""
from pathlib import Path
import fnmatch
import re
import shlex
import unittest

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ".github/workflows/android-playable-smoke-qa.yml"
WAVS = {"attack", "battle_loop", "campaign_loop", "defeat", "impact",
        "menu_loop", "move", "turn", "ui_accept", "ui_cancel", "ui_denied", "victory"}
SCRIPTS = {"AudioDirector", "AudioPreferences", "AudioSettingsPanel",
           "CampaignAudioRouter", "MainAudioBridge"}
EXACT = {
    "project.godot", "scenes/Main.tscn",
    "scripts/ui/SettingsHomeScreen.gd", "scripts/ui/CreditsHomeScreen.gd",
    "scripts/ui/EngineLegalNotices.gd",
    "tests/test_audio_foundation_v1.gd", "tests/test_campaign_audio_v2.gd",
    "tests/test_engine_legal_notices.gd",
    "tools/qa/check_android_menu_identity.py",
    "tools/qa/test_check_android_menu_identity.py",
    "tools/qa/check_android_menu_hud_clear.py",
    "tools/qa/test_check_android_menu_hud_clear.py",
    "tools/qa/test_release_audio_lifecycle_contract.py", WORKFLOW,
}


class IntegrationContract(unittest.TestCase):
    def setUp(self):
        self.source = (ROOT / WORKFLOW).read_text(encoding="utf-8")
        self.lines = [line.strip() for line in self.source.splitlines()]

    def test_both_menu_gates_use_the_same_explicit_layout(self):
        commands = [line for line in self.lines
                    if re.match(r"python3? tools/qa/check_android_menu_identity\.py ", line)]
        self.assertEqual(commands, [
            "python3 tools/qa/check_android_menu_identity.py artifacts/android_playable --settings-layout audio-v1 | tee artifacts/android_playable/menu-identity.json",
            'python tools/qa/check_android_menu_identity.py "archive/$mode" --settings-layout audio-v1 > "evidence/$mode-menu-identity.json"',
        ])
        self.assertIn('cmp "evidence/$mode-menu-identity.json" "archive/$mode/menu-identity.json"', self.lines)

    def test_both_hud_clearance_gates_use_the_same_explicit_layout(self):
        commands = [line for line in self.lines
                    if re.match(r"python3? tools/qa/check_android_menu_hud_clear\.py ", line)]
        self.assertEqual(commands, [
            "python3 tools/qa/check_android_menu_hud_clear.py artifacts/android_playable --settings-layout audio-v1 | tee artifacts/android_playable/menu-hud-clear.json",
            'python tools/qa/check_android_menu_hud_clear.py "archive/$mode" --settings-layout audio-v1 > "evidence/$mode-menu-hud-clear.json"',
        ])
        self.assertIn('cmp "evidence/$mode-menu-hud-clear.json" "archive/$mode/menu-hud-clear.json"', self.lines)

    def test_receipt_pins_all_integrated_sources(self):
        receipt = [line for line in self.lines if line.startswith("sha256sum ")
                   and line.endswith("artifacts/android_playable/main-source.sha256")
                   and " >" in line]
        self.assertEqual(len(receipt), 2)
        self.assertIn(" > ", receipt[0])
        self.assertIn(" >> ", receipt[1])
        paths = []
        for line in receipt:
            tokens = shlex.split(line)
            for pattern in tokens[1:-2]:
                matches = sorted(ROOT.glob(pattern))
                self.assertTrue(matches, pattern)
                self.assertTrue(all(p.is_file() for p in matches), pattern)
                paths.extend(p.relative_to(ROOT).as_posix() for p in matches)
        self.assertEqual(len(paths), len(set(paths)), "duplicate source receipt entry")
        self.assertTrue(EXACT.issubset(paths), EXACT - set(paths))
        self.assertEqual({Path(p).stem for p in paths if p.startswith("assets/audio/v1/")}, WAVS)
        self.assertEqual({Path(p).stem for p in paths if p.startswith("scripts/audio/")}, SCRIPTS)
        self.assertIn("sha256sum --check artifacts/android_playable/main-source.sha256", self.lines)
        self.assertIn("sha256sum --check archive/apk/main-source.sha256", self.lines)
        self.assertIn('cmp archive/apk/main-source.sha256 "archive/$scope/main-source.sha256"', self.lines)

    def test_changes_trigger_the_workflow(self):
        section = self.source.split("    paths:\n", 1)[1].split("  workflow_dispatch:", 1)[0]
        patterns = re.findall(r"^\s+- '([^']+)'\s*$", section, re.M)
        paths = EXACT | {f"assets/audio/v1/{name}.wav" for name in WAVS} | {
            f"scripts/audio/{name}.gd" for name in SCRIPTS}
        for path in paths:
            with self.subTest(path=path):
                self.assertTrue(any(fnmatch.fnmatchcase(path, p) for p in patterns))

    def test_fixture_runs_before_apk_export(self):
        check = "python3 tools/qa/test_release_audio_lifecycle_contract.py"
        self.assertEqual(self.lines.count(check), 1)
        self.assertLess(self.source.index(check), self.source.index("Export actual playable Main scene"))
        self.assertLess(self.source.index("python3 tools/qa/test_check_android_menu_hud_clear.py"), self.source.index("Export actual playable Main scene"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
