#!/usr/bin/env python3
"""Guard actual retirement count evidence; no synthetic native claims."""
import csv
from pathlib import Path
import re
import subprocess
import sys
import unittest

HERE = Path(__file__).resolve().parent
SOURCE = Path(sys.argv.pop(1)).resolve()

class RetirementInventory(unittest.TestCase):
    def test_exact_inventory_and_counts(self):
        with (HERE / "sfx_native_retirement_suites.tsv").open(newline="") as f:
            rows = list(csv.reader(f, delimiter="\t"))
        self.assertEqual([r[0] for r in rows], ["test_m04_studio_v1", "test_a06_live_map", "test_sfx_a06_m04_preview"])
        for r in rows:
            self.assertEqual(r[1], "display")
            self.assertTrue((SOURCE / "tests" / (r[0] + ".gd")).is_file())
            re.compile(r[2])
        self.assertTrue((SOURCE / "tests/helpers/NativePlaybackRetirement.gd").is_file())
        cases = [(rows[0][2], "M04_NATIVE_RETIREMENT observed=218 released=218 timeouts=0", True),
                 (rows[0][2], "M04_NATIVE_RETIREMENT observed=218 released=217 timeouts=0", False),
                 (rows[0][2], "M04_NATIVE_RETIREMENT observed=218 released=218 timeouts=1", False),
                 (rows[1][2], "A06_NATIVE_RETIREMENT observed=12 released=12", True),
                 (rows[1][2], "A06_NATIVE_RETIREMENT observed=12 released=11", False),
                 (rows[1][2], "A06_NATIVE_RETIREMENT observed=0 released=0", False)]
        for pattern, text, expected in cases:
            with self.subTest(text=text):
                result = subprocess.run(["grep", "-E", pattern], input=text+"\n", text=True, capture_output=True)
                self.assertEqual(result.returncode, 0 if expected else 1)
if __name__ == "__main__":
    unittest.main()
