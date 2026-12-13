"""Host fixtures; no emulator required."""
import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from android_qa_startup import PACKAGE, STAGES, audit_startup, launch, settle_install, validate_startup


class Device:
    def __init__(self, fault=None):
        self.fault = fault
        self.calls = []
        self.samples = 0

    def __call__(self, *args, timeout=30):
        self.calls.append((args, timeout))
        if args == ("shell", "am", "wait-for-broadcast-idle"):
            return b"Waiting...\nAll broadcast queues are idle!\n" if self.fault != "busy" else b"Waiting..."
        if args == ("shell", "pidof", PACKAGE):
            if self.fault == "already-running":
                return b"111"
            if self.fault == "adb-error":
                raise subprocess.CalledProcessError(1, args, stderr=b"device offline")
            raise subprocess.CalledProcessError(1, args)
        if args == ("shell", "getprop", "sys.boot_completed"):
            return b"1" if self.fault != "boot" else b"0"
        if args == ("shell", "getprop", "init.svc.bootanim"):
            return b"stopped"
        if args == ("shell", "dumpsys", "window", "displays"):
            self.samples += 1
            if self.fault == "unstable":
                return f"mCurrentFocus=Window{{{self.samples} launcher/.Home}}".encode()
            if self.fault == "dialog":
                return b"mCurrentFocus=Window{Application Not Responding: launcher}"
            if self.fault == "transient" and self.samples == 1:
                return b"mCurrentFocus=null"
            return b"mCurrentFocus=Window{123 launcher/.Home}"
        if args[:4] == ("shell", "am", "start", "-W"):
            if self.fault == "launch-error":
                raise subprocess.CalledProcessError(1, args, output=b"Status: timeout", stderr=b"failure")
            return b"Status: ok\nActivity: " + PACKAGE.encode() + b"/.Game\n"
        raise AssertionError(args)


class StartupTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_stable_and_transient(self):
        for fault, count in [(None, 3), ("transient", 4)]:
            with self.subTest(fault=fault):
                root = self.root / str(fault)
                root.mkdir()
                d = Device(fault)
                settle_install(root, d, lambda _: None)
                proof = json.loads((root / "startup-preflight.json").read_text())
                self.assertEqual(validate_startup(proof)["samples"], count)
                self.assertEqual(d.calls[0], (("shell", "am", "wait-for-broadcast-idle"), 60))
                self.assertFalse(any(c[0][:3] == ("shell", "am", "start") for c in d.calls))

    def test_invalid_preflight_never_launches(self):
        for fault in ("busy", "already-running", "boot", "unstable", "dialog", "adb-error"):
            with self.subTest(fault=fault):
                root = self.root / fault
                root.mkdir()
                d = Device(fault)
                with self.assertRaises((ValueError, subprocess.CalledProcessError)):
                    settle_install(root, d, lambda _: None)
                self.assertFalse(any(c[0][:3] == ("shell", "am", "start") for c in d.calls))
                self.assertTrue((root / "startup-preflight.json").is_file())

    def test_stale_proof_refused(self):
        (self.root / "startup-preflight.json").write_text("{}")
        d = Device()
        with self.assertRaisesRegex(ValueError, "stale startup"):
            settle_install(self.root, d, lambda _: None)
        self.assertFalse(d.calls)

    def test_failed_pid_preserves_launch_output_and_no_retry(self):
        d = Device()
        def absent():
            raise subprocess.CalledProcessError(1, ["pidof"])
        with self.assertRaises(subprocess.CalledProcessError):
            launch(self.root, "initial", PACKAGE + "/.Game", d, lambda _: None, absent)
        self.assertIn("Status: ok", (self.root / "launch-initial-start.txt").read_text())
        self.assertFalse((self.root / "launch-initial-pid.txt").exists())
        self.assertEqual(len(d.calls), 1)

    def test_failed_launch_preserves_stdout_and_stderr(self):
        d = Device("launch-error")
        with self.assertRaises(subprocess.CalledProcessError):
            launch(self.root, "initial", PACKAGE + "/.Game", d, lambda _: None, lambda: "111")
        self.assertEqual((self.root / "launch-initial-start.txt").read_bytes(), b"Status: timeout")
        self.assertEqual((self.root / "launch-initial-stderr.txt").read_bytes(), b"failure")
        self.assertEqual(len(d.calls), 1)

    def test_audit_binds_all_three_launches(self):
        d = Device()
        settle_install(self.root, d, lambda _: None)
        for stage, pid in zip(STAGES, ("111", "111", "333")):
            launch(self.root, stage, PACKAGE + "/.Game", d, lambda _: None, lambda: pid)
        result = audit_startup(self.root, "111", "333")
        self.assertEqual(set(result["launches"]), set(STAGES))
        for filename, raw in [("launch-resume-pid.txt", b"222"), ("launch-cold-start.txt", b"Status: okay"),
                              ("startup-preflight.json", b"{}")]:
            path = self.root / filename
            prior = path.read_bytes()
            path.write_bytes(raw)
            try:
                with self.subTest(filename=filename), self.assertRaises(ValueError):
                    audit_startup(self.root, "111", "333")
            finally:
                path.write_bytes(prior)
        self.assertEqual(audit_startup(self.root, "111", "333"), result)

    def test_earlier_pid_cannot_be_erased_by_later_stable_samples(self):
        settle_install(self.root, Device(), lambda _: None)
        proof = json.loads((self.root / "startup-preflight.json").read_text())
        proof["samples"].insert(0, dict(proof["samples"][0], game_pid="111"))
        with self.assertRaisesRegex(ValueError, "started before"):
            validate_startup(proof)


if __name__ == "__main__":
    unittest.main(verbosity=2)
