import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import prepare_home_visibility_control as control


class VisibilityFixtures(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.path = self.root / control.MAIN
        self.path.parent.mkdir(parents=True)
        self.original = "func setup():\n" + control.ANCHOR + "\n    pass\n"
        self.path.write_text(self.original)
        self.git("init", "-q")
        self.git("config", "user.name", "QA")
        self.git("config", "user.email", "qa@example.invalid")
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")
        self.commit = self.git("rev-parse", "HEAD")
        self.blob = self.git("hash-object", control.MAIN)
        self.receipt = self.root / "receipt.json"

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.root), *args], text=True).strip()

    def prepare(self):
        with patch.object(control, "SNAPSHOT", self.commit), patch.object(control, "BLOB", self.blob):
            control.prepare(self.root, self.receipt)

    def test_exact_visibility_only_patch(self):
        self.prepare()
        text = self.path.read_text()
        self.assertEqual(text.replace(control.INSERT, control.ANCHOR), self.original)
        self.assertEqual(self.git("diff", "--name-only"), control.MAIN)
        row = json.loads(self.receipt.read_text())
        self.assertEqual(row["modified_main_sha256"], control.sha256(self.path.read_bytes()))

    def test_wrong_snapshot_refused(self):
        with self.assertRaisesRegex(ValueError, "Wrong historical"):
            control.prepare(self.root, self.receipt)
        self.assertEqual(self.path.read_text(), self.original)

    def test_dirty_source_refused(self):
        self.path.write_text(self.original + "# dirty\n")
        with self.assertRaisesRegex(ValueError, "clean tracked"):
            self.prepare()

    def test_wrong_blob_refused(self):
        with patch.object(control, "SNAPSHOT", self.commit):
            with self.assertRaisesRegex(ValueError, "original Main blob"):
                control.prepare(self.root, self.receipt)

    def test_missing_and_duplicate_anchor(self):
        for text in ("no anchor", self.original + self.original):
            with self.subTest(text=text), self.assertRaisesRegex(ValueError, "anchor"):
                control.patch_text(text)

    def test_repeated_patch_refused(self):
        with self.assertRaises(ValueError):
            control.patch_text(control.patch_text(self.original))


if __name__ == "__main__":
    unittest.main(verbosity=2)
