#!/usr/bin/env python3
"""Exact inventory, no substitute for native execution."""
import csv
import re
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCE = Path(sys.argv.pop(1)).resolve()
EXPECTED = ["test_a04_confirmed_actions","test_m04_studio_v1","test_a06_transport","test_sfx_a04_tactical","test_sfx_a06_m04_preview","test_sfx_a06_m04_tactical","test_a06_live_map"]
class RepairInventory(unittest.TestCase):
    def test_exact_source_inventory(self):
        with (HERE / "sfx_retirement_a06_suites.tsv").open(newline="") as f:
            rows = list(csv.reader(f, delimiter="\t"))
        self.assertEqual([r[0] for r in rows], EXPECTED)
        self.assertEqual(len(set(EXPECTED)), 7)
        for name, mode, marker in rows:
            self.assertEqual(mode, "display")
            self.assertTrue(marker.startswith("^"))
            re.compile(marker)
            self.assertTrue((SOURCE / "tests" / (name + ".gd")).is_file(), name)
if __name__ == "__main__":
    unittest.main()
