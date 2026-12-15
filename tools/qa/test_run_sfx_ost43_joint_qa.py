#!/usr/bin/env python3
"""Synthetic harness tests only; never a Godot or native-audio result."""
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

RUNNER = Path(__file__).with_name("run_sfx_ost43_joint_qa.sh")
SOURCE = RUNNER.read_text(encoding="utf-8")
FINISH = "finish() {" + SOURCE.split("finish() {", 1)[1].split("\ntrap finish EXIT", 1)[0]
STRICT_LOG = "strict_log() {" + SOURCE.split("strict_log() {", 1)[1].split("\nnew_profile\ntimeout", 1)[0]


class JointRunner(unittest.TestCase):
    def test_syntax_and_inventory(self):
        subprocess.run(["bash", "-n", str(RUNNER)], check=True)
        code = SOURCE.split("<<'PY' | tee \"$out/sfx-reference.log\"\n", 1)[1].split("\nPY\n", 1)[0]
        compile(code, "embedded_pcm_gate", "exec")
        suites = re.findall(r"^run_suite (\w+) (?:display|headless) ", SOURCE, re.M)
        self.assertEqual(len(suites), 17)
        self.assertEqual(len(set(suites)), 17)
        for suite in ("test_sfx_ost43_joint_reentry", "test_sfx_a03_native", "test_sfx_isolated_core"):
            self.assertIn(suite, suites)

    def test_invalid_invocations(self):
        with tempfile.TemporaryDirectory() as tmp:
            output = Path(tmp) / "not-created"
            for args in ([], [str(Path(tmp) / "missing-engine"), tmp, str(output)]):
                with self.subTest(args=args):
                    run = subprocess.run(["bash", str(RUNNER), *args], capture_output=True)
                    self.assertNotEqual(run.returncode, 0)
                    self.assertFalse(output.exists())

    def test_strict_log(self):
        cases = (("clean", "PASS fixture\n", 0),
                 ("leak", "WARNING: ObjectDB instances leaked at exit\n", 1),
                 ("resource", "ERROR: 5 resources still in use at exit\n", 1),
                 ("parse", "SCRIPT ERROR: Parse Error: test\n", 1),
                 ("empty", "", 1), ("missing", None, 1))
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            def inspect(path, env=None):
                return subprocess.run(["bash", "-c", STRICT_LOG + '\nstrict_log "$1"', "fixture", str(path)], env=env, capture_output=True).returncode
            for name, content, expected in cases:
                with self.subTest(name=name):
                    f = root / (name + ".log")
                    if content is not None:
                        f.write_text(content, encoding="utf-8")
                    self.assertEqual(inspect(f), expected)
            link = root / "linked.log"
            link.symlink_to(root / "clean.log")
            self.assertNotEqual(inspect(link), 0)
            fake = root / "bin"
            fake.mkdir()
            grep = fake / "grep"
            grep.write_text("#!/bin/sh\nexit 2\n", encoding="utf-8")
            grep.chmod(0o755)
            env = dict(os.environ, PATH=str(fake) + ":" + os.environ["PATH"])
            self.assertNotEqual(inspect(root / "clean.log", env), 0)

    def test_finalizer(self):
        cases = (("clean", 1, 0, False), ("incomplete", 0, 0, False),
                 ("failure", 1, 7, False), ("hash_failure", 1, 0, True))
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name, complete, exitcode, fail_hash in cases:
                with self.subTest(name=name):
                    out = root / name
                    out.mkdir()
                    (out / "fixture.log").write_text("synthetic harness input\n", encoding="utf-8")
                    env = os.environ.copy()
                    if fail_hash:
                        fake = root / "bin"
                        fake.mkdir(exist_ok=True)
                        exe = fake / "sha256sum"
                        exe.write_text("#!/bin/sh\nexit 17\n", encoding="utf-8")
                        exe.chmod(0o755)
                        env["PATH"] = str(fake) + ":" + env["PATH"]
                    command = 'set -euo pipefail\nout="$1"\nwork=""\ncomplete=' + str(complete) + "\n" + FINISH + "\ntrap finish EXIT\nexit " + str(exitcode)
                    run = subprocess.run(["bash", "-c", command, "fixture", str(out)], env=env, capture_output=True)
                    status = (out / "status.txt").read_text(encoding="utf-8")
                    if name == "clean":
                        self.assertEqual(run.returncode, 0)
                        self.assertEqual(status, "PASS_FOCUSED_LINUX_NATIVE_ONLY\n")
                    else:
                        self.assertNotEqual(run.returncode, 0)
                        self.assertTrue(status.startswith("FAIL_OR_INCOMPLETE"))
                        if name == "incomplete":
                            self.assertEqual(status, "FAIL_OR_INCOMPLETE exit=1\n")
                    if fail_hash:
                        self.assertFalse((out / "SHA256SUMS").exists())
                    else:
                        subprocess.run(["sha256sum", "-c", "SHA256SUMS"], cwd=out, check=True, capture_output=True)


if __name__ == "__main__":
    unittest.main()
