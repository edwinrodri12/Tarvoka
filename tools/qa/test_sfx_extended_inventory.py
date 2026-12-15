#!/usr/bin/env python3
"""Static inventory contract for additional, real native regression suites."""
import csv
from pathlib import Path
import re
import sys
import unittest

HERE = Path(__file__).resolve().parent
SOURCE = Path(sys.argv.pop(1)).resolve() if len(sys.argv) > 1 else HERE.parents[1]

class ExtendedInventory(unittest.TestCase):
    def test_exact_disjoint_coverage(self):
        with (HERE / "sfx_extended_suites.tsv").open(newline="", encoding="utf-8") as f:
            rows = list(csv.reader(f, delimiter="\t"))
        self.assertEqual(len(rows), 38)
        names = [r[0] for r in rows]
        self.assertEqual(len(set(names)), 38)
        focused = set(re.findall(r"^\s*run_suite (test_\w+) ", (HERE / "run_sfx_ost43_joint_qa.sh").read_text(), re.M))
        self.assertEqual(len(focused), 19)
        self.assertFalse(focused.intersection(names))
        for name, kind, marker in rows:
            self.assertRegex(name, r"^test_[a-z0-9_]+$")
            self.assertIn(kind, ("headless", "display"))
            self.assertTrue(marker)
            self.assertTrue((SOURCE / "tests" / (name + ".gd")).is_file(), name)
        native_sfx = {p.stem for p in (SOURCE / "tests").glob("test_sfx_*.gd")}
        self.assertEqual(native_sfx - focused - set(names), {"test_sfx_shared_naval_studio"})
        self.assertIn("test_sfx_mix_headroom", names)
        self.assertIn("test_a03_loitering_art_v1", names)
        self.assertIn("test_sfx_foundation_v1", names)

if __name__ == "__main__":
    unittest.main()
