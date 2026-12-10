import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

import test_verify_android_debug_identity as fixture
from verify_android_debug_identity import build_receipt
from verify_android_update_run import validate_run, validate_receipt, read_object, verify_downloaded_apk, validate_dispatch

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
    def test_dispatch_rejects_non_main_and_bad_ids(self):
        validate_dispatch("refs/heads/main", "123", "124")
        cases = [
            ("refs/heads/feature", "123", "124"), ("refs/tags/main", "123", "124"),
            (None, "123", "124"), ("refs/heads/main", "123", "123"),
            ("refs/heads/main", "0", "124"), ("refs/heads/main", "001", "124"),
            ("refs/heads/main", "123", "12 4"), ("refs/heads/main", "123", "../124"),
            ("refs/heads/main", None, "124"), ("refs/heads/main", "123", ""),
        ]
        for args in cases:
            with self.subTest(args=args), self.assertRaises(ValueError):
                validate_dispatch(*args)

    def test_dispatch_cli_refusal_and_success(self):
        cmd = [sys.executable, str(Path(__file__).with_name("verify_android_update_run.py")),
               "--validate-dispatch", "--previous-id", "123", "--candidate-id", "124"]
        for ref, status in (("refs/heads/main", 0), ("refs/heads/topic", 2)):
            result = subprocess.run(cmd + ["--ref", ref], capture_output=True, text=True)
            self.assertEqual(result.returncode, status, result.stderr)
            if status == 0:
                self.assertIn("PASS Android comparison dispatch", result.stdout)
            else:
                self.assertIn("refused", result.stderr)
                self.assertEqual(result.stdout, "")
        mixed = subprocess.run(cmd + ["--ref", "refs/heads/main", "--receipt", "fake.json"],
                               capture_output=True, text=True)
        self.assertEqual(mixed.returncode, 2)
        self.assertIn("cannot be combined", mixed.stderr)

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

    def native_fixture(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        apk = root / "fixture.apk"
        with zipfile.ZipFile(apk, "w") as archive:
            archive.writestr(fixture.MANIFEST, "synthetic")
            archive.writestr(fixture.LIB, "synthetic")
        preset = root / "export.cfg"
        preset.write_text(fixture.PRESET)
        env = {**fixture.ENV, "GITHUB_EVENT_NAME": "workflow_dispatch",
               "GITHUB_REF": "refs/heads/main", "GITHUB_RUN_ID": RUN_ID,
               "GITHUB_RUN_ATTEMPT": "2"}
        receipt = build_receipt(apk, preset, fixture.BADGING, fixture.XML, fixture.CERT,
                                env, IDENTITY["source_commit"])
        return apk, receipt

    def test_fresh_apk_evidence_matches(self):
        apk, receipt = self.native_fixture()
        actual = verify_downloaded_apk(apk, receipt, IDENTITY,
                                      fixture.BADGING, fixture.XML, fixture.CERT)
        self.assertEqual(actual, receipt)

    def test_fresh_apk_rejects_receipt_drift(self):
        apk, receipt = self.native_fixture()
        cases = [{"certificate_sha256": "b" * 64}, {"apk_sha256": "c" * 64},
                 {"apk_bytes": receipt["apk_bytes"] + 1}, {"version_code": 99},
                 {"package": "other.game"}, {"label": "Other"},
                 {"launch_activity": "other.Activity"}, {"launch_orientation": "portrait"},
                 {"abis": ["x86"]}, {"version_name": "other"}]
        for changes in cases:
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                verify_downloaded_apk(apk, {**receipt, **changes}, IDENTITY,
                                      fixture.BADGING, fixture.XML, fixture.CERT)

    def test_fresh_apk_rejects_other_or_additional_signer(self):
        apk, receipt = self.native_fixture()
        for cert in (fixture.CERT.replace("a" * 64, "b" * 64),
                     fixture.CERT + fixture.CERT.replace("#1", "#2")):
            with self.subTest(cert=cert), self.assertRaises(ValueError):
                verify_downloaded_apk(apk, receipt, IDENTITY, fixture.BADGING, fixture.XML, cert)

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
