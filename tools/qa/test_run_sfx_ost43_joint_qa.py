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
        suites = re.findall(r"^ *run_suite (\w+) (?:display|headless) ", SOURCE, re.M)
        self.assertEqual(len(suites), 19)
        self.assertEqual(len(set(suites)), 19)
        for suite in ("test_sfx_ost43_joint_reentry", "test_sfx_a03_native", "test_sfx_isolated_core", "test_m08_studio_controls_v1", "test_ost43_director_reentry_isolation"):
            self.assertIn(suite, suites)

    def test_prelaunch_profile_admission(self):
        profile = "new_profile() {" + SOURCE.split("new_profile() {", 1)[1].split("\nstrict_log() {", 1)[0]
        with tempfile.TemporaryDirectory() as tmp:
            for fail in (False, True):
                with self.subTest(fail=fail):
                    command = ('set -euo pipefail\nwork="$1"\nexport TARVOKA_QA_USER_ROOT=stale\n'
                               + ('mkdir() { return 17; }\n' if fail else '') + profile
                               + '\nif new_profile; then '
                               + '[[ "$TARVOKA_QA_USER_ROOT" == "$XDG_DATA_HOME" && -d "$HOME" && -d "$XDG_DATA_HOME" && -d "$XDG_CONFIG_HOME" && -d "$XDG_CACHE_HOME" ]] || exit 18; '
                               + 'echo admitted; else [[ -z "${TARVOKA_QA_USER_ROOT+x}" ]] || exit 19; echo rejected; fi')
                    run = subprocess.run(["bash", "-c", command, "fixture", tmp], capture_output=True, text=True)
                    self.assertEqual(run.returncode, 0, run.stderr)
                    self.assertEqual(run.stdout.strip(), "rejected" if fail else "admitted")

    def test_composed_master_admission_without_overlay(self):
        prepare = "prepare_masters() {" + SOURCE.split("prepare_masters() {", 1)[1].split("\nprepare_masters | tee", 1)[0]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            masters = root / "masters"
            masters.mkdir()
            for i in range(43):
                (masters / f"track_{i:02}.ogg").write_bytes(f"fixture-{i}".encode())
            (masters / "soundtrack_manifest.json").write_text("fixture manifest")
            for mode in ("focused", "composed", "missing", "altered", "extra", "symlink", "manifest"):
                with self.subTest(mode=mode):
                    project = root / mode
                    project.mkdir()
                    destination = project / "assets/audio/music"
                    if mode != "focused":
                        destination.mkdir(parents=True)
                        for item in masters.iterdir():
                            (destination / item.name).write_bytes(item.read_bytes())
                    if mode == "missing":
                        (destination / "track_00.ogg").unlink()
                    elif mode == "altered":
                        (destination / "track_00.ogg").write_bytes(b"changed")
                    elif mode == "extra":
                        (destination / "extra.ogg").write_bytes(b"extra")
                    elif mode == "symlink":
                        (destination / "track_00.ogg").unlink()
                        (destination / "track_00.ogg").symlink_to(masters / "track_00.ogg")
                    elif mode == "manifest":
                        (destination / "soundtrack_manifest.json").write_text("changed manifest")
                    before = {p.name: (p.is_symlink(), p.read_bytes()) for p in destination.iterdir()} if destination.exists() else {}
                    command = ('set -euo pipefail\nshopt -s nullglob\nmasters="$1"\nproject="$2"\nmode="$3"\n'
                               + 'ogg=("$masters"/*.ogg)\n' + prepare + '\nprepare_masters')
                    run = subprocess.run(["bash", "-c", command, "fixture", str(masters), str(project),
                                          "focused" if mode == "focused" else "composed"], capture_output=True, text=True)
                    self.assertEqual(run.returncode == 0, mode in ("focused", "composed"), run.stderr)
                    after = {p.name: (p.is_symlink(), p.read_bytes()) for p in destination.iterdir()}
                    if mode == "focused":
                        self.assertEqual(after, {p.name: (False, p.read_bytes()) for p in masters.iterdir()})
                    else:
                        self.assertEqual(after, before, "composed mode must never overwrite its assets")

    def test_composed_original_marker_contract(self):
        line = next(line for line in SOURCE.splitlines()
                    if line.lstrip().startswith("run_suite test_ost43_director_reentry_isolation "))
        import shlex
        marker = shlex.split(line)[3]
        self.assertIsNotNone(re.fullmatch(marker, "OST43_REENTRY_CONTRACT checks=24 failures=0 original_masters=true"))
        self.assertIsNone(re.fullmatch(marker, "OST43_REENTRY_CONTRACT checks=24 failures=0 original_masters=false"))
        self.assertIsNone(re.fullmatch(marker, "OST43_REENTRY_CONTRACT checks=24 failures=1 original_masters=true"))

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


    def test_batch_retains_late_diagnostics(self):
        import shlex
        calls = [shlex.split(line)[1:] for line in SOURCE.splitlines()
                 if line.lstrip().startswith("run_suite test_")]
        names = [call[0] for call in calls]
        self.assertEqual(len(names), 19)
        batch = SOURCE.split("run_suite() {", 1)[1]
        batch = "run_suite() {" + batch
        for contaminated in (False, True):
            with self.subTest(contaminated=contaminated), tempfile.TemporaryDirectory() as tmp:
                out = Path(tmp)
                fake = ["timeout() {", '  case "${@: -1}" in']
                for index, (name, mode, pattern, *extras) in enumerate(calls):
                    marker = pattern.removeprefix("^").removesuffix("$").replace("[0-9]+", "12")
                    lines = [marker, *extras]
                    code = 0
                    if contaminated:
                        if index == 0:
                            code = 124
                        elif index == 1:
                            lines = [marker]  # Missing supplementary marker.
                        elif index == 2:
                            lines.append("ERROR: 5 resources still in use at exit")
                        elif index == 3:
                            lines = ["No positive marker"]
                        elif index == 4:
                            lines.append("WARNING: ObjectDB instances leaked at exit")
                        elif name == "test_m08_studio_controls_v1":
                            # Historical positive marker with a resource leak must fail.
                            lines.append("ERROR: 5 resources still in use at exit")
                    fake.append('    ' + shlex.quote("res://tests/" + name + ".gd") + ')')
                    fake.extend("      printf '%s\\n' " + shlex.quote(line) for line in lines)
                    fake.append(f"      return {code};;")
                fake.extend(["    *) return 126;;", "  esac", "}"])
                profile = 'n=0\nnew_profile() { n=$((n+1)); return 0; }'
                if contaminated:
                    profile = 'n=0\nnew_profile() { n=$((n+1)); [[ $n != 6 ]]; }'
                command = ('set -euo pipefail\nout="$1"\nengine=unused\nproject=unused\ncomplete=0\nmode=composed\nexpected_suites=19\n'
                           + STRICT_LOG + "\n" + profile + "\n" + "\n".join(fake) + "\n" + batch)
                run = subprocess.run(["bash", "-c", command, "fixture", str(out)], capture_output=True, text=True)
                self.assertEqual(run.returncode, int(contaminated), run.stderr)
                self.assertEqual((out / "attempted_suites.txt").read_text().splitlines(), names)
                rows = [line.split("\t") for line in (out / "suite_results.tsv").read_text().splitlines()]
                self.assertEqual([row[0] for row in rows], names)
                self.assertTrue((out / (names[-1] + ".log")).is_file())
                if contaminated:
                    self.assertEqual([row[2] for row in rows[:6]],
                                     ["process", "extra-marker", "diagnostics", "marker,extra-marker,extra-marker", "diagnostics", "profile"])
                    self.assertEqual(rows[0][1], "124")
                    self.assertEqual(rows[5][1], "125")
                    self.assertEqual(rows[names.index("test_m08_studio_controls_v1")][1:], ["0", "diagnostics"])
                    self.assertEqual((out / "completed_suites.txt").read_text().splitlines(),
                                     [name for name in names[6:] if name != "test_m08_studio_controls_v1"])
                else:
                    self.assertTrue(all(row[1:] == ["0", "pass"] for row in rows))
                    self.assertEqual((out / "completed_suites.txt").read_text().splitlines(), names)

if __name__ == "__main__":
    unittest.main()
