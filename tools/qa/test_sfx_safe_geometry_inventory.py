#!/usr/bin/env python3
"""Validate exact handoff suite inventory and prelaunch isolation, not engine behavior."""
import csv
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
SOURCE = Path(sys.argv.pop(1)).resolve()
RUNNER = (HERE / "run_sfx_ost43_joint_qa.sh").read_text()
EXPECTED = ["test_safe_geometry_receipts","test_mobile_safe_command_content","test_sfx_unified_actual_main","test_sfx_populated_save_state","test_sfx_ost43_joint_reentry","test_ost43_director_reentry_isolation"]

class HandoffGate(unittest.TestCase):
    def test_exact_inventory(self):
        with (HERE / "sfx_safe_geometry_suites.tsv").open(newline="") as f:
            rows = list(csv.reader(f, delimiter="\t"))
        self.assertEqual([r[0] for r in rows], EXPECTED)
        for row in rows:
            self.assertIn(len(row), (3, 4))
            name, kind, marker = row[:3]
            self.assertEqual(kind, "display")
            self.assertTrue(marker.startswith("^") and marker.endswith("$"))
            re.compile(marker)
            self.assertTrue((SOURCE / "tests" / (name + ".gd")).is_file(), name)
            if len(row) == 4:
                self.assertTrue(row[3])
        self.assertEqual(len(set(EXPECTED)), 6)
        self.assertIn("original_masters=true$", rows[-1][2])

    def test_profile_contract(self):
        fn = "new_profile() {" + RUNNER.split("new_profile() {", 1)[1].split("\nstrict_log() {", 1)[0]
        with tempfile.TemporaryDirectory() as tmp:
            for fail in (False, True):
                with self.subTest(fail=fail):
                    body = 'set -euo pipefail\nwork="$1"\nexport TARVOKA_QA_PROFILE=stale TARVOKA_QA_USER_ROOT=stale\n'
                    if fail:
                        body += 'mkdir() { return 17; }\n'
                    body += fn + '\nif new_profile; then [[ "$XDG_DATA_HOME" == "$TARVOKA_QA_PROFILE/data" && "$TARVOKA_QA_USER_ROOT" == "$XDG_DATA_HOME" && -d "$XDG_DATA_HOME" ]]; echo admitted; else [[ -z "${TARVOKA_QA_PROFILE+x}" && -z "${TARVOKA_QA_USER_ROOT+x}" ]]; echo rejected; fi\n'
                    run = subprocess.run(["bash", "-c", body, "fixture", tmp], text=True, capture_output=True)
                    self.assertEqual(run.returncode, 0, run.stderr)
                    self.assertEqual(run.stdout.strip(), "rejected" if fail else "admitted")

if __name__ == "__main__":
    unittest.main()
