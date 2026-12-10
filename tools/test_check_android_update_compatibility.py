"""Synthetic fixtures only: no physical installation is claimed."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

import test_verify_android_debug_identity as producer_fixture
from verify_android_debug_identity import build_receipt

from check_android_update_compatibility import compare, verify_pair


class PreflightTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.apk = self.root / "old.apk"
        self.apk.write_bytes(b"synthetic-old-apk")
        self.receipt = self.root / "old.json"
        self.data = {
            "schema": 2, "source_commit": "a" * 40,
            "apk_sha256": hashlib.sha256(self.apk.read_bytes()).hexdigest(),
            "certificate_sha256": "b" * 64, "apk_bytes": self.apk.stat().st_size,
            "version_code": 7, "version_name": "0.1.7", "package": "com.edwinrodri12.tarvoka",
            "launch_activity": "com.edwinrodri12.tarvoka.GodotApp", "label": "TARVOKA",
            "abis": ["arm64-v8a"], "launch_orientation": "landscape",
            "launcher_verified_pngs": 12, "debug_signing_mode": "ephemeral",
            "event": "pull_request", "run_id": "123", "run_attempt": "1",
            "physical_android_validation": False,
        }
        self.write()

    def write(self, **changes):
        self.receipt.write_text(json.dumps({**self.data, **changes}), encoding="utf-8")

    def verify(self):
        return verify_pair(self.apk, self.receipt)

    def test_positive(self):
        self.assertEqual(self.verify(), self.data)

    def test_altered_bytes_same_size(self):
        self.apk.write_bytes(b"x" * self.data["apk_bytes"])
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            self.verify()

    def test_truncation(self):
        self.apk.write_bytes(b"x")
        with self.assertRaisesRegex(ValueError, "size"):
            self.verify()

    def test_duplicate_json_key(self):
        self.receipt.write_text('{"schema": 2, "schema": 2}')
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            self.verify()

    def test_invalid_metadata_matrix(self):
        cases = [
            {"schema": True}, {"schema": 3}, {"source_commit": "bad"},
            {"apk_sha256": "x" * 64}, {"certificate_sha256": None},
            {"apk_bytes": True}, {"version_code": True}, {"version_code": -1},
            {"package": ""}, {"label": 8}, {"launch_activity": None},
            {"version_name": ""}, {"abis": ["x86_64"]},
            {"launch_orientation": "portrait"}, {"launcher_verified_pngs": 0},
            {"debug_signing_mode": "unknown"}, {"debug_signing_mode": "persistent"},
            {"physical_android_validation": True}, {"launcher_verified_pngs": 12.0},
            {"run_id": "0"}, {"run_attempt": 1}, {"run_attempt": "01"}, {"event": ""},
        ]
        for changes in cases:
            with self.subTest(changes=changes):
                self.write(**changes)
                with self.assertRaises(ValueError):
                    self.verify()

    def test_persistent_dispatch(self):
        self.write(debug_signing_mode="persistent", event="workflow_dispatch")
        self.assertEqual(self.verify()["debug_signing_mode"], "persistent")

    def test_equal_version_is_metadata_compatible_not_install_proof(self):
        result = compare(self.data, self.data)
        self.assertTrue(result["metadata_compatible"])
        self.assertTrue(result["same_version_code"])
        self.assertTrue(result["same_apk_bytes"])
        self.assertFalse(result["physical_installation_verified"])
        self.assertFalse(result["save_migration_verified"])

    def test_higher_version(self):
        result = compare(self.data, {**self.data, "version_code": 8, "apk_sha256": "d" * 64})
        self.assertTrue(result["metadata_compatible"])
        self.assertFalse(result["same_version_code"])
        self.assertFalse(result["same_apk_bytes"])

    def test_independent_blockers(self):
        for changes, blocker in [
            ({"package": "other.game"}, "PACKAGE_CHANGED"),
            ({"certificate_sha256": "c" * 64}, "CERTIFICATE_CHANGED"),
            ({"version_code": 6}, "VERSION_DOWNGRADE"),
        ]:
            with self.subTest(blocker=blocker):
                result = compare(self.data, {**self.data, "apk_sha256": "d" * 64, **changes})
                self.assertFalse(result["metadata_compatible"])
                self.assertEqual(result["blockers"], [blocker])

    def test_all_blockers_reported(self):
        result = compare(self.data, {**self.data, "apk_sha256": "d" * 64, "package": "other.game",
                                     "certificate_sha256": "c" * 64, "version_code": 6})
        self.assertEqual(len(result["blockers"]), 3)

    def test_identical_bytes_conflicting_receipts(self):
        for changes in ({"certificate_sha256": "c" * 64}, {"version_code": 8},
                        {"package": "other.game"}, {"version_name": "different"}):
            with self.subTest(changes=changes):
                with self.assertRaisesRegex(ValueError, "contradictory"):
                    compare(self.data, {**self.data, **changes})

    def test_identical_bytes_different_ci_provenance(self):
        result = compare(self.data, {**self.data, "source_commit": "e" * 40, "run_id": "456"})
        self.assertTrue(result["metadata_compatible"])
        self.assertTrue(result["same_apk_bytes"])

    def test_real_receipt_producer_contract(self):
        """Exercise the existing CI receipt generator, not a parallel schema stub."""
        f = producer_fixture
        previous = self.root / "producer-old.apk"
        candidate = self.root / "producer-new.apk"
        previous_preset = self.root / "previous.cfg"
        candidate_preset = self.root / "candidate.cfg"
        previous_preset.write_text(f.PRESET)
        candidate_preset.write_text(f.PRESET.replace("version/code=1", "version/code=2"))
        for apk, payload in ((previous, "old"), (candidate, "new")):
            with zipfile.ZipFile(apk, "w") as archive:
                archive.writestr(f.MANIFEST, "synthetic-manifest")
                archive.writestr(f.LIB, payload)
        old = build_receipt(previous, previous_preset, f.BADGING, f.XML, f.CERT, f.ENV, f.SHA)
        new = build_receipt(candidate, candidate_preset,
                            f.BADGING.replace("versionCode='1'", "versionCode='2'"),
                            f.XML, f.CERT, {**f.ENV, "GITHUB_RUN_ID": "124"}, "c" * 40)
        old_path = self.root / "producer-old.json"
        new_path = self.root / "producer-new.json"
        old_path.write_text(json.dumps(old))
        new_path.write_text(json.dumps(new))
        result = compare(verify_pair(previous, old_path), verify_pair(candidate, new_path))
        self.assertTrue(result["metadata_compatible"])
        self.assertEqual(result["candidate_version_code"], 2)
        self.assertFalse(result["same_apk_bytes"])
        self.assertFalse(result["save_migration_verified"])
        self.assertFalse(result["physical_installation_verified"])

    def test_report_preserves_exact_public_evidence(self):
        candidate = {**self.data, "source_commit": "e" * 40, "run_id": "456",
                     "run_attempt": "2", "version_code": 8, "version_name": "0.1.8",
                     "apk_sha256": "d" * 64, "apk_bytes": 100}
        result = compare(self.data, candidate)
        fields = ("source_commit", "run_id", "run_attempt", "event", "package",
                  "version_code", "version_name", "label", "launch_activity",
                  "launch_orientation", "abis", "apk_bytes", "apk_sha256",
                  "certificate_sha256", "debug_signing_mode")
        self.assertEqual(result["previous_evidence"], {k: self.data[k] for k in fields})
        self.assertEqual(result["candidate_evidence"], {k: candidate[k] for k in fields})
        self.assertEqual(result["schema"], 1)
        self.assertEqual(result["candidate_source_commit"], candidate["source_commit"])
        self.assertEqual(result["previous_version_code"], self.data["version_code"])
        self.assertFalse(result["physical_installation_verified"])
        self.assertFalse(result["save_migration_verified"])

    def test_report_uses_allowlist_and_does_not_alias_input(self):
        previous = {**self.data, "unexpected_private_field": "must not appear",
                    "local_path": "/private/fixture.apk", "abis": ["arm64-v8a"]}
        candidate = {**self.data, "certificate_sha256": "c" * 64,
                     "apk_sha256": "d" * 64, "unknown": "must not appear"}
        result = compare(previous, candidate)
        self.assertFalse(result["metadata_compatible"])
        self.assertEqual(result["blockers"], ["CERTIFICATE_CHANGED"])
        encoded = json.dumps(result)
        self.assertNotIn("must not appear", encoded)
        self.assertNotIn("/private/", encoded)
        previous["abis"].append("x86")
        self.assertEqual(result["previous_evidence"]["abis"], ["arm64-v8a"])
        self.assertEqual(result["candidate_evidence"]["certificate_sha256"], "c" * 64)

    def test_cli_exit_codes(self):
        candidate = self.root / "new.json"
        new_apk = self.root / "new.apk"
        new_apk.write_bytes(b"synthetic-new-apk")
        new_data = {**self.data, "apk_bytes": new_apk.stat().st_size,
                    "apk_sha256": hashlib.sha256(new_apk.read_bytes()).hexdigest()}
        cmd = [sys.executable, str(Path(__file__).with_name("check_android_update_compatibility.py")),
               "--old-apk", str(self.apk), "--old-receipt", str(self.receipt),
               "--new-apk", str(new_apk), "--new-receipt", str(candidate)]
        for changes, expected in [({}, 0), ({"version_code": 6}, 1), ({"schema": 9}, 2)]:
            with self.subTest(expected=expected):
                candidate.write_text(json.dumps({**new_data, **changes}))
                proc = subprocess.run(cmd, capture_output=True, text=True)
                self.assertEqual(proc.returncode, expected, proc.stderr)
                if expected < 2:
                    report = json.loads(proc.stdout)
                    self.assertEqual(report["metadata_compatible"], expected == 0)
                    self.assertEqual(report["previous_evidence"]["apk_sha256"], self.data["apk_sha256"])
                    self.assertEqual(report["candidate_evidence"]["apk_sha256"], new_data["apk_sha256"])
                else:
                    self.assertEqual(proc.stdout, "")


if __name__ == "__main__":
    unittest.main(verbosity=2)
