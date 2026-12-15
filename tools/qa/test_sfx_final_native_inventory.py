#!/usr/bin/env python3
"""Validate the final candidate inventory and batch failure semantics; no engine substitute."""
import csv
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
SOURCE = Path(sys.argv.pop(1)).resolve()
RUNNER = (HERE / "run_sfx_ost43_joint_qa.sh").read_text(encoding="utf-8")
PIN = "5caaaa4cb04d31fba1d6a561660bb32b899a159e"

def read_plan(name):
    with (HERE / name).open(newline="", encoding="utf-8") as handle:
        return list(csv.reader(handle, delimiter="\t"))

def final_plan():
    return read_plan("sfx_final_native_suites.tsv")

class FinalNativeGate(unittest.TestCase):
    def test_exact_source_and_inventory(self):
        subprocess.run(["bash", "-n", str(HERE / "run_sfx_ost43_joint_qa.sh")], check=True)
        self.assertEqual(subprocess.check_output(["git", "-C", str(SOURCE), "rev-parse", "HEAD"], text=True).strip(), PIN)
        base = [shlex.split(line)[1:] for line in RUNNER.splitlines()
                if re.match(r"^\s*run_suite test_\w+ (display|headless) ", line)]
        extended = read_plan("sfx_extended_suites.tsv")
        self.assertEqual(len(base), 19)
        self.assertEqual(len(extended), 38)
        self.assertFalse({r[0] for r in base} & {r[0] for r in extended})
        expected = {row[0]: row for row in base + extended}
        for plan in ("sfx_safe_geometry_suites.tsv", "sfx_retirement_a06_suites.tsv",
                     "sfx_native_retirement_suites.tsv", "sfx_wreck_retirement_suites.tsv"):
            for row in read_plan(plan):
                expected[row[0]] = row
        rows = final_plan()
        self.assertEqual(len(rows), 59)
        self.assertEqual(len({r[0] for r in rows}), 59)
        self.assertEqual(rows, list(expected.values()))
        for name, kind, marker, *extras in rows:
            self.assertRegex(name, r"^test_[a-z0-9_]+$")
            self.assertIn(kind, ("display", "headless"))
            self.assertTrue(marker and len(extras) <= 2 and all(extras))
            self.assertTrue((SOURCE / "tests" / (name + ".gd")).is_file(), name)
            re.compile(marker)
        sfx = {p.stem for p in (SOURCE / "tests").glob("test_sfx_*.gd")}
        self.assertEqual(sfx - expected.keys(), {"test_sfx_shared_naval_studio"})
        self.assertIn("original_masters=true$", expected["test_ost43_director_reentry_isolation"][2])

    def test_batch_strict_rejections(self):
        strict = "strict_log() {" + RUNNER.split("strict_log() {", 1)[1].split("\nnew_profile\ntimeout", 1)[0]
        batch = "run_suite() {" + RUNNER.split("run_suite() {", 1)[1]
        rows = final_plan()
        for scenario in ("clean", "missing_m04_marker", "a06_mismatch", "wreck_mismatch", "m08_zero", "mixed_missing", "leak", "bad_profile", "pcm_audit"):
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as tmp:
                out = Path(tmp) / "out"
                out.mkdir()
                project = Path(tmp) / "project"
                project.mkdir()
                (project / "tests").symlink_to(SOURCE / "tests", target_is_directory=True)
                fake = ["timeout() {", '  local arg script=""', '  for arg in "$@"; do [[ "$arg" == res://tests/* ]] && script=$arg; done', '  case "$script" in']
                for name, kind, marker, *extras in rows:
                    message = marker.removeprefix("^").removesuffix("$")
                    message = message.replace("[1-9][0-9]*", "11").replace("[0-9]+", "12")
                    if name == "test_a06_live_map":
                        message = "A06_NATIVE_RETIREMENT observed=11 released=" + ("10" if scenario == "a06_mismatch" else "11")
                    tags = {"test_sfx_native_wrecks":"WRECK", "test_m08_live_map_v1":"M08", "test_m04_m08_mixed_live":"M04_M08"}
                    if name in tags:
                        count = "0" if name == "test_m08_live_map_v1" and scenario == "m08_zero" else "11"
                        released = "10" if name == "test_sfx_native_wrecks" and scenario == "wreck_mismatch" else count
                        message = f"{tags[name]}_NATIVE_RETIREMENT observed={count} released={released}"
                        if name == "test_m04_m08_mixed_live" and scenario == "mixed_missing":
                            extras = []
                    if name == "test_m04_studio_v1" and scenario == "missing_m04_marker":
                        extras = []
                    if name == "test_sfx_baked_bank" and scenario == "leak":
                        extras = [*extras, "WARNING: ObjectDB instances leaked at exit"]
                    fake.append("    " + shlex.quote("res://tests/" + name + ".gd") + ")")
                    fake.extend("      printf '%s\\n' " + shlex.quote(line) for line in [message, *extras])
                    fake.append("      return 0;;")
                fake.extend(["    *) return 126;;", "  esac", "}"])
                profile = 'new_profile() { return 0; }'
                if scenario == "bad_profile":
                    profile = 'new_profile() { [[ "$1" != test_sfx_native_controls ]]; }'
                audit = 'python3() { return 0; }'
                if scenario == "pcm_audit":
                    audit = 'python3() { [[ "$1" != */audit_sfx_baked_pcm.py ]]; }'
                command = ('set -euo pipefail\nout="$1"\nproject="$2"\nharness_dir="$3"\nengine=unused\ncomplete=0\nmode=final-native\nexpected_suites=59\npin=fixture\n'
                           + strict + "\n" + profile + "\n" + audit + "\n" + "\n".join(fake) + "\n" + batch)
                run = subprocess.run(["bash", "-c", command, "fixture", str(out), str(project), str(HERE)], capture_output=True, text=True)
                self.assertEqual(run.returncode, int(scenario != "clean"), run.stderr)
                names = [r[0] for r in rows]
                self.assertEqual((out / "attempted_suites.txt").read_text().splitlines(), names)
                self.assertEqual(len((out / "suite_results.tsv").read_text().splitlines()), 59)
                self.assertTrue((out / (names[-1] + ".log")).is_file())
                expected_count = 59 if scenario in ("clean", "pcm_audit") else 58
                self.assertEqual(len((out / "completed_suites.txt").read_text().splitlines()), expected_count)

if __name__ == "__main__":
    unittest.main()
