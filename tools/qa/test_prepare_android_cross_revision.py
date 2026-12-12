"""Real local Git fixtures; no Godot or Android execution is claimed."""
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import prepare_android_cross_revision as migration


class MigrationFixtures(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.previous = self.root / "previous"
        self.candidate = self.root / "candidate"
        self.receipt = self.root / "source-revisions.json"
        self._create(self.previous, "historical")
        self._create(self.candidate, "current")
        self.old = migration.source_identity(self.previous)
        self.new = migration.source_identity(self.candidate)
        baseline = patch.object(migration, "BASELINE", self.old["commit"])
        blobs = patch.object(migration, "BASELINE_BLOBS", {
            name: data["git_blob"] for name, data in self.old["files"].items()})
        baseline.start()
        blobs.start()
        self.addCleanup(baseline.stop)
        self.addCleanup(blobs.stop)

    def _git(self, root, *args):
        subprocess.run(["git", "-C", str(root), *args], check=True,
                       capture_output=True, text=True)

    def _create(self, root, label):
        root.mkdir()
        self._git(root, "init", "-q")
        self._git(root, "config", "user.email", "qa@example.invalid")
        self._git(root, "config", "user.name", "TARVOKA QA fixture")
        for index, name in enumerate(migration.CORE):
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(f"{index} {label if index < 3 else 'shared'}\n")
        project = '[application]\nrun/main_scene="res://scenes/Main.tscn"\n'
        if label == "current":
            project += 'config/icon="res://' + migration.ICON + '"\n'
        (root / "project.godot").write_text(project)
        icon = root / migration.ICON
        icon.parent.mkdir(parents=True, exist_ok=True)
        icon.write_bytes(b"fixture icon")
        (root / "export_presets.cfg").write_text('''architectures/x86_64=false
architectures/arm64-v8a=true
package/unique_name="com.edwinrodri12.tarvoka"
package/name="TARVOKA"
version/code=1
version/name="0.1.0"
''')
        harness = root / "tests/android_update_persistence"
        harness.mkdir(parents=True)
        (harness / "runner.gd").write_text('const BUILD_PHASE := 1\nconst SOURCE_COMMIT := "same-revision-qa"\n')
        (harness / "runner.tscn").write_text('fixture scene\n')
        self._git(root, "add", ".")
        self._git(root, "commit", "-qm", label)

    def prepare(self):
        migration.prepare(self.previous, self.candidate, self.receipt)
        return json.loads(self.receipt.read_text())

    def receipts(self, identity):
        for stage, role, phase in (("seed", "previous", 1), ("upgrade", "candidate", 2),
                                   ("relaunch", "candidate", 2)):
            data = {"schema": 1, "stage": stage, "build_phase": phase, "status": "PASS",
                    "source_commit": identity[role]["commit"], "runtime_os": "Android",
                    "android_feature": True, "physical_phone": False, "failures": []}
            (self.root / f"{stage}-receipt.json").write_text(json.dumps(data))

    def test_prepare_preserves_actual_git_sources(self):
        result = self.prepare()
        self.assertEqual(result["previous"]["commit"], self.old["commit"])
        self.assertEqual(result["candidate"]["commit"], self.new["commit"])
        self.assertEqual(result["changed_core_files"], list(migration.CORE[:3]))
        for phase, root, role in ((1, self.previous, "previous"), (2, self.candidate, "candidate")):
            source = result[role]
            runner = root / "qa_android_update/runner.gd"
            self.assertIn(f"const BUILD_PHASE := {phase}", runner.read_text())
            self.assertIn(source["commit"], runner.read_text())
            self.assertEqual(source["runner_sha256"], migration.sha256(runner))
            self.assertEqual((root / migration.QA_ICON).read_bytes(), (self.candidate / migration.ICON).read_bytes())
            self.assertEqual(source["qa_icon_sha256"], migration.sha256(root / migration.QA_ICON))
            self.assertEqual((root / "project.godot").read_text().count("config/icon="), 1)
            self.assertIn('config/icon="res://qa_android_update/icon.webp"', (root / "project.godot").read_text())
            self.assertIn(f"version/code={phase}", (root / "export_presets.cfg").read_text())
            self.assertIn('architectures/x86_64=true', (root / "export_presets.cfg").read_text())
            self.assertIn('com.edwinrodri12.tarvoka.updateqa', (root / "export_presets.cfg").read_text())
            for name, evidence in source["files"].items():
                self.assertEqual(migration.sha256(root / name), evidence["sha256"])

    def test_refuse_same_directory(self):
        with self.assertRaisesRegex(ValueError, "separate"):
            migration.prepare(self.previous, self.previous, self.receipt)
        self.assertFalse(self.receipt.exists())

    def test_refuse_wrong_historical_commit(self):
        with self.assertRaisesRegex(ValueError, "historical revision"):
            migration.prepare(self.candidate, self.previous, self.receipt)

    def test_refuse_dirty_source(self):
        (self.candidate / migration.CORE[0]).write_text("dirty")
        with self.assertRaisesRegex(ValueError, "clean tracked"):
            self.prepare()

    def test_refuse_changed_historical_blob_contract(self):
        with patch.object(migration, "BASELINE_BLOBS", {}), self.assertRaisesRegex(ValueError, "Historical storage"):
            self.prepare()

    def test_refuse_unchanged_core(self):
        for name in migration.CORE[:3]:
            (self.candidate / name).write_bytes((self.previous / name).read_bytes())
        self._git(self.candidate, "add", ".")
        self._git(self.candidate, "commit", "-qm", "same core, different revision")
        with self.assertRaisesRegex(ValueError, "historical differences"):
            self.prepare()

    def test_runtime_source_identity(self):
        identity = self.prepare()
        self.receipts(identity)
        migration.verify(self.receipt, self.root, self.previous, self.candidate)

    def test_recheck_rejects_modified_core_or_harness_after_preparation(self):
        identity = self.prepare()
        self.receipts(identity)
        for root, relative in ((self.previous, migration.CORE[0]),
                               (self.candidate, migration.CORE[1]),
                               (self.candidate, "qa_android_update/runner.gd"),
                               (self.previous, migration.QA_ICON)):
            path = root / relative
            original = path.read_bytes()
            path.write_bytes(original + b"changed")
            with self.subTest(path=relative), self.assertRaises(ValueError):
                migration.verify(self.receipt, self.root, self.previous, self.candidate)
            path.write_bytes(original)
        migration.verify(self.receipt, self.root, self.previous, self.candidate)

    def test_recheck_rejects_forged_source_manifest(self):
        identity = self.prepare()
        self.receipts(identity)
        for key in ("commit", "runner_sha256", "files", "changed_core_files"):
            data = json.loads(json.dumps(identity))
            if key == "commit":
                data["candidate"][key] = "1" * 40
            elif key == "runner_sha256":
                data["candidate"][key] = "2" * 64
            elif key == "files":
                data["candidate"][key][migration.CORE[0]]["sha256"] = "3" * 64
            else:
                data[key] = []
            self.receipt.write_text(json.dumps(data))
            with self.subTest(key=key), self.assertRaises(ValueError):
                migration.verify(self.receipt, self.root, self.previous, self.candidate)

    def test_runtime_rejects_wrong_revision_or_status(self):
        identity = self.prepare()
        for stage, field, value in (("seed", "source_commit", self.new["commit"]),
                                     ("upgrade", "source_commit", self.old["commit"]),
                                     ("relaunch", "source_commit", "same-revision-qa"),
                                     ("upgrade", "build_phase", 1),
                                     ("seed", "status", "FAIL"),
                                     ("relaunch", "runtime_os", "Linux"),
                                     ("seed", "android_feature", False),
                                     ("relaunch", "physical_phone", True),
                                     ("upgrade", "failures", ["error"]),
                                     ("seed", "schema", True),
                                     ("seed", "build_phase", True),
                                     ("upgrade", "stage", "relaunch")):
            self.receipts(identity)
            path = self.root / f"{stage}-receipt.json"
            row = json.loads(path.read_text())
            row[field] = value
            path.write_text(json.dumps(row))
            with self.subTest(stage=stage, field=field), self.assertRaises(ValueError):
                migration.verify(self.receipt, self.root, self.previous, self.candidate)


if __name__ == "__main__":
    unittest.main(verbosity=2)
