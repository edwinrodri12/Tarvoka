#!/usr/bin/env python3
import json
import unittest
from sfx_movie_contract import CONTRACTS, PREFIX, validate


def rows_for(contract):
    rows = []
    for name, cues in CONTRACTS[contract].items():
        # Only tests need to generate identity lines. Use the longest actual
        # role prefix to avoid splitting underscores inside the unit name.
        roles = ("logistics_mobile", "missile_boat", "attack_heli", "landing_ship", "aa_mobile", "uav_recon")
        role = next((r for r in roles if name.startswith(r + "_")), name.split("_", 1)[0])
        action = name[len(role) + 1:]
        rows.append({"name": name, "markers": [{"cue": c} for c in cues],
                     "native_pass_lines": [PREFIX + role + " " + action + " " + json.dumps(cues)],
                     "errors": []})
    return rows


class NativeMovieContract(unittest.TestCase):
    def test_exact_inventories(self):
        self.assertEqual([len(CONTRACTS[x]) for x in CONTRACTS], [18, 6, 2, 5])
        for contract in CONTRACTS:
            rows = rows_for(contract)
            self.assertEqual(validate(rows, contract), [])
            self.assertTrue(all(not r["errors"] for r in rows))

    def test_same_count_wrong_inventory(self):
        rows = rows_for("a08-payload")
        rows[0]["name"] = "other_clip"
        errors = validate(rows, "a08-payload")
        self.assertEqual(len(errors), 2)
        self.assertTrue(any("missing native clips" in e for e in errors))
        self.assertTrue(any("unexpected native clips" in e for e in errors))

    def test_duplicate_clip(self):
        rows = rows_for("wreck")
        rows.append(rows[0].copy())
        self.assertIn("duplicate native clip names", validate(rows, "wreck"))

    def test_cue_order_and_count(self):
        rows = rows_for("wreck")
        rows[0]["markers"].reverse()
        self.assertEqual(validate(rows, "wreck"), [])
        self.assertIn("native cue order differs from contract", rows[0]["errors"])
        self.assertIn("native completion cues differ from marker record", rows[0]["errors"])
        rows = rows_for("studio")
        rows[0]["markers"].pop()
        validate(rows, "studio")
        self.assertTrue(rows[0]["errors"])

    def test_wrong_or_duplicate_completion(self):
        rows = rows_for("a08-payload")
        rows[0]["native_pass_lines"] = rows[1]["native_pass_lines"][:]
        validate(rows, "a08-payload")
        self.assertIn("native completion role/action differs from clip name", rows[0]["errors"])
        rows = rows_for("a08-payload")
        rows[0]["native_pass_lines"] *= 2
        validate(rows, "a08-payload")
        self.assertIn("missing unique native completion identity", rows[0]["errors"])

    def test_invalid_report_and_apc_exception(self):
        rows = rows_for("a08-payload")
        rows[0]["native_pass_lines"][0] = PREFIX + "bomber player_payload invalid"
        validate(rows, "a08-payload")
        self.assertIn("native completion cues differ from marker record", rows[0]["errors"])
        rows = rows_for("studio")
        apc = next(r for r in rows if r["name"] == "apc_attack")
        self.assertEqual(apc["markers"], [])
        apc["markers"].append({"cue": "rifle"})
        validate(rows, "studio")
        self.assertTrue(apc["errors"])


if __name__ == "__main__":
    unittest.main()
