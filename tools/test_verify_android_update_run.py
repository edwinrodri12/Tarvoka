import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from verify_android_update_run import validate_run, validate_receipt, read_object

REPO = "edwinrodri12/Tarvoka"
RUN_ID = "123456"
RUN = {
    "id": int(RUN_ID), "path": ".github/workflows/android-debug-apk.yml",
    "event": "workflow_dispatch", "head_branch": "main",
    "status": "completed", "conclusion": "success",
    "repository": {"full_name": REPO}, "head_repository": {"full_name": REPO},
    "run_attempt": 2, "head_sha": "a" * 40,
}
IDENTITY = {"run_id": RUN_ID, "run_attempt": "2", "source_commit": "a" * 40,
            "event": "workflow_dispatch"}
RECEIPT = {"schema": 2, **IDENTITY}


class ProvenanceTests(unittest.TestCase):
    def test_successful_main_run(self):
        self.assertEqual(validate_run(RUN, RUN_ID, REPO), IDENTITY)
        validate_receipt(RECEIPT, IDENTITY)

    def test_invalid_run_matrix(self):
        cases = [
            {"id": 123}, {"id": RUN_ID}, {"path": ".github/workflows/other.yml"},
            {"event": "pull_request"}, {"head_branch": "release"},
            {"status": "in_progress"}, {"conclusion": "failure"},
            {"conclusion": None}, {"repository": {"full_name": "other/repo"}},
            {"head_repository": {"full_name": "other/repo"}},
            {"head_repository": None}, {"run_attempt": 0}, {"run_attempt": True},
            {"head_sha": "bad"}, {"head_sha": None},
        ]
        for changes in cases:
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                validate_run({**RUN, **changes}, RUN_ID, REPO)

    def test_wrong_expected_id(self):
        for run_id in ("0", "0123456", "../123", "123457", ""):
            with self.subTest(run_id=run_id), self.assertRaises(ValueError):
                validate_run(RUN, run_id, REPO)

    def test_reject_mismatched_receipt_matrix(self):
        for changes in ({"schema": 1}, {"schema": True}, {"run_id": "123457"},
                        {"run_attempt": "1"}, {"run_attempt": 2}, {"source_commit": "b" * 40},
                        {"event": "pull_request"}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                validate_receipt({**RECEIPT, **changes}, IDENTITY)

    def test_reject_duplicate_or_nonobject_json(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / "run.json"
            for raw in ('{"id": 1, "id": 2}', '[]', 'null'):
                path.write_text(raw)
                with self.subTest(raw=raw), self.assertRaises(ValueError):
                    read_object(path)

    def test_cli_pre_and_post_download(self):
        with tempfile.TemporaryDirectory() as root:
            run = Path(root) / "run.json"
            receipt = Path(root) / "receipt.json"
            run.write_text(json.dumps(RUN))
            receipt.write_text(json.dumps(RECEIPT))
            cmd = [sys.executable, str(Path(__file__).with_name("verify_android_update_run.py")),
                   "--run", str(run), "--expected-id", RUN_ID, "--repository", REPO]
            for extra in ([], ["--receipt", str(receipt)]):
                result = subprocess.run(cmd + extra, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("PASS Android artifact provenance", result.stdout)
            receipt.write_text(json.dumps({**RECEIPT, "run_attempt": "1"}))
            result = subprocess.run(cmd + ["--receipt", str(receipt)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 2)
            self.assertIn("run_attempt", result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
