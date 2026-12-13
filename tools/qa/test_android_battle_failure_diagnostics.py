"""Read-only failure collection controls, not Android execution."""
import hashlib
import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from android_battle_failure_diagnostics import COMMANDS, MAX_BYTES, collect


class FailureDiagnosticsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.calls = []

    def run_capture(self, *args, timeout):
        self.calls.append((args, timeout))
        if args == COMMANDS["pid.txt"]:
            return b"1234\n"
        return b"evidence"

    def test_successful_collection_preserves_original_failure(self):
        report = collect(self.root, ValueError("Surface did not recover"), self.run_capture)
        self.assertEqual(report["original_failure"], "Surface did not recover")
        self.assertEqual(report["status"], "FAILURE_DIAGNOSTICS")
        self.assertEqual([args for args, _ in self.calls], list(COMMANDS.values()) +
                         [("logcat", "-d", "--pid=1234", "-v", "brief")])
        self.assertTrue(all(t == 8 for _, t in self.calls))
        folder = self.root / "failure-diagnostics"
        self.assertEqual(json.loads((folder / "receipt.json").read_text()), report)
        for name, row in report["commands"].items():
            self.assertEqual(row["sha256"], hashlib.sha256((folder / name).read_bytes()).hexdigest())

    def test_independent_command_failures_preserve_remaining_evidence(self):
        def bad(*args, timeout):
            if args == COMMANDS["surface-list.txt"]:
                raise subprocess.TimeoutExpired(args, timeout, output=b"partial")
            if args == COMMANDS["gfxinfo.txt"]:
                raise subprocess.CalledProcessError(1, args, stderr=b"denied")
            return self.run_capture(*args, timeout=timeout)
        rows = collect(self.root, RuntimeError("first error"), bad)["commands"]
        self.assertEqual(rows["surface-list.txt"]["status"], "ERROR")
        self.assertEqual(rows["gfxinfo.txt"]["status"], "ERROR")
        self.assertEqual(rows["screen.png"]["status"], "OK")
        self.assertEqual(rows["process-logcat.txt"]["status"], "OK")
        self.assertEqual(rows["surface-list.txt"]["stdout"]["size"], 7)
        self.assertEqual(rows["gfxinfo.txt"]["stderr"]["size"], 6)

    def test_invalid_pid_cannot_form_logcat_argument(self):
        for raw in (b"", b"12 34", b"abc", b"0", b"--help"):
            with self.subTest(raw=raw):
                def bad(*args, timeout):
                    return raw if args == COMMANDS["pid.txt"] else b"evidence"
                rows = collect(self.root, ValueError("fail"), bad)["commands"]
                self.assertNotIn("process-logcat.txt", rows)

    def test_save_comparison_is_read_only_and_uses_latest_observation(self):
        first = b'{"turn":1}'
        second = b'{"turn":2}'
        (self.root / "first-auto.json").write_bytes(first)
        (self.root / "second-auto.json").write_bytes(second)
        (self.root / "first-manual.json").write_bytes(first)
        def saves(*args, timeout):
            if args == COMMANDS["save-auto.json"]:
                return second
            if args == COMMANDS["save-manual.json"]:
                return b'{"turn":3}'
            return self.run_capture(*args, timeout=timeout)
        rows = collect(self.root, ValueError("fail"), saves)["save_comparison"]
        self.assertEqual(rows["auto"]["status"], "SAME_AS_LAST_OBSERVED")
        self.assertEqual(rows["auto"]["checkpoint"], "second-auto")
        self.assertEqual(rows["manual"]["status"], "DIFFERENT_FROM_LAST_OBSERVED")
        self.assertEqual((self.root / "first-manual.json").read_bytes(), first)

    def test_dead_pid_preserves_global_crash_and_distinguishes_missing_saves(self):
        def dead(*args, timeout):
            if args == COMMANDS["pid.txt"] or args == COMMANDS["save-manual.json"]:
                raise subprocess.CalledProcessError(1, args)
            if args == COMMANDS["save-auto.json"]:
                return b"cat: file not found"
            return self.run_capture(*args, timeout=timeout)
        report = collect(self.root, ValueError("pidof failed"), dead)
        rows = report["commands"]
        self.assertEqual(rows["crash-logcat.txt"]["status"], "OK")
        self.assertNotIn("process-logcat.txt", rows)
        self.assertEqual(report["save_comparison"]["auto"]["status"], "INVALID_JSON")
        self.assertEqual(report["save_comparison"]["manual"]["status"], "UNREADABLE")
        self.assertFalse(report["classification"]["certifies_recovery"])

    def test_valid_slot_without_prior_sample_is_not_claimed_preserved(self):
        def saves(*args, timeout):
            if args in (COMMANDS["save-auto.json"], COMMANDS["save-manual.json"]):
                return b'{"turn":1}'
            return self.run_capture(*args, timeout=timeout)
        result = collect(self.root, ValueError("fail"), saves)
        self.assertEqual(result["save_comparison"]["auto"]["status"], "NO_PRIOR_SAMPLE")
        self.assertEqual(result["save_comparison"]["manual"]["status"], "NO_PRIOR_SAMPLE")

    def test_large_output_is_bounded_and_explicit(self):
        def large(*args, timeout):
            return b"x" * (MAX_BYTES + 1) if args == COMMANDS["surface-flinger.txt"] else b"0"
        row = collect(self.root, ValueError("fail"), large)["commands"]["surface-flinger.txt"]
        self.assertEqual(row["size"], MAX_BYTES)
        self.assertTrue(row["truncated"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
