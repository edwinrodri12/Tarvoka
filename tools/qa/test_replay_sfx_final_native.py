#!/usr/bin/env python3
"""Synthetic inventory and strict marker regressions, not native audio results."""
import unittest
from replay_sfx_extended import PREFIX, validate_suite_inventory

class FinalReplay(unittest.TestCase):
    def fixture(self, mode="final-native"):
        count = 59 if mode == "final-native" else 38
        names = ["test_case_%02d" % i for i in range(count)]
        plan = "".join(name + "\tdisplay\t^count=([1-9][0-9]*) released=\\1$\tPASS native\n" for name in names).encode()
        files = {name + ".log": b"count=11 released=11\nPASS native\n" for name in names}
        files.update({"scope.txt": ("ORIGINALS_ONLY; mode=" + mode + "; Linux Dummy audio; no Android, Web or release approval\n").encode(),
                      "planned_extended.tsv": plan,
                      "suite_results.tsv": "".join(name + "\t0\tpass\n" for name in names).encode(),
                      "attempted_suites.txt": ("\n".join(names)+"\n").encode(),
                      "completed_suites.txt": ("\n".join(names)+"\n").encode(),
                      "status.txt": b"PASS_FOCUSED_LINUX_NATIVE_ONLY\n"})
        return files, plan

    def inspect(self, files, plan, mode="final-native"):
        return validate_suite_inventory(files.__getitem__, lambda name: files[name].decode().splitlines(),
                                        {PREFIX + name for name in files}, mode, plan)

    def test_valid_final(self):
        files, plan = self.fixture()
        rows, passed, success = self.inspect(files, plan)
        self.assertEqual((len(rows), len(passed), success), (59, 59, True))

    def test_valid_failed_final(self):
        files, plan = self.fixture()
        files["suite_results.tsv"] = files["suite_results.tsv"].replace(b"test_case_00\t0\tpass", b"test_case_00\t1\tprocess")
        files["completed_suites.txt"] = files["completed_suites.txt"].replace(b"test_case_00\n", b"")
        files["status.txt"] = b"FAIL_OR_INCOMPLETE exit=1\n"
        files["test_case_00.log"] = b"ERROR: fixture\n"
        rows, passed, success = self.inspect(files, plan)
        self.assertEqual((len(rows), len(passed), success), (59, 58, False))

    def test_rejects_tampered_receipts(self):
        for key, value, message in (
            ("test_case_00.log", b"count=11 released=10\nPASS native\n", "primary marker"),
            ("test_case_00.log", b"count=11 released=11\n", "supplementary marker"),
            ("test_case_00.log", b"count=11 released=11\nPASS native\nWARNING: ObjectDB instances leaked at exit\n", "rejected diagnostic"),
            ("completed_suites.txt", b"", "completed inventory"),
            ("status.txt", b"FAIL_OR_INCOMPLETE exit=1\n", "contradictory final status"),
            ("scope.txt", b"wrong\n", "wrong scope"),
        ):
            with self.subTest(key=key, message=message):
                files, plan = self.fixture()
                files[key] = value
                with self.assertRaisesRegex(ValueError, message):
                    self.inspect(files, plan)

    def test_external_plan_required(self):
        files, plan = self.fixture()
        for reference in (None, plan + b"\n"):
            with self.assertRaisesRegex(ValueError, "plan"):
                self.inspect(files, reference)

    def test_legacy_extended_remains_valid(self):
        files, _ = self.fixture("extended")
        rows, passed, success = self.inspect(files, None, "extended")
        self.assertEqual((len(rows), len(passed), success), (38, 38, True))

if __name__ == "__main__":
    unittest.main()
