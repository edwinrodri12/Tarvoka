import unittest
from review_naval_base_lifecycle import audit, MARKERS


class NavalLifecycleEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.report = {
            "engine": "Godot 4.3 native Mesa GL Compat",
            "android_hardware_fps_measured": False, "battle_state_unchanged": True,
            "variants": 120, "real_coastal_producers": 2, "land_producers": 0,
            "m07_production_lifecycle": [
                {"side": side, "role": "landing_ship", "cost": 900, "save_roundtrip": True,
                 "rendered_at_dock": True, "rendered_after_move": True} for side in (0, 1)],
            "m07_supply_lifecycle": [
                {"side": side, "fuel_capacity": 72, "partial_fuel": 5, "stranding_damage": 2,
                 "dock_upkeep_protected": True, "field_supply_rejected": True,
                 "critical_damage_rendered": True, "defeated_model_removed": True,
                 "defeat_save_roundtrip": True} for side in (0, 1)],
        }
        self.log = "\n".join(marker + " fixture" for marker in MARKERS)

    def test_complete(self):
        self.assertEqual(audit(self.report, self.log)["supply_cases"], 2)

    def test_missing_supply(self):
        del self.report["m07_supply_lifecycle"]
        with self.assertRaisesRegex(ValueError, "expected two cases"):
            audit(self.report, self.log)

    def test_missing_marker(self):
        with self.assertRaisesRegex(ValueError, "native marker"):
            audit(self.report, self.log.replace(MARKERS[2], "MISSING"))

    def test_duplicate_marker(self):
        with self.assertRaisesRegex(ValueError, "native marker"):
            audit(self.report, self.log + "\n" + MARKERS[2])

    def test_duplicate_faction(self):
        self.report["m07_production_lifecycle"][1]["side"] = 0
        with self.assertRaisesRegex(ValueError, "repeated faction"):
            audit(self.report, self.log)

    def test_truthy_is_not_boolean(self):
        self.report["m07_production_lifecycle"][0]["rendered_at_dock"] = 1
        with self.assertRaisesRegex(ValueError, "incomplete M07 production"):
            audit(self.report, self.log)

    def test_boolean_is_not_number(self):
        self.report["m07_supply_lifecycle"][0]["partial_fuel"] = True
        with self.assertRaisesRegex(ValueError, "invalid M07 fuel"):
            audit(self.report, self.log)

    def test_invalid_capacity(self):
        self.report["m07_supply_lifecycle"][0]["partial_fuel"] = 72
        with self.assertRaisesRegex(ValueError, "invalid M07 fuel"):
            audit(self.report, self.log)

    def test_missing_defeat_evidence(self):
        del self.report["m07_supply_lifecycle"][1]["defeated_model_removed"]
        with self.assertRaisesRegex(ValueError, "incomplete M07 supply"):
            audit(self.report, self.log)

    def test_no_unmeasured_android_claim(self):
        self.report["android_hardware_fps_measured"] = True
        with self.assertRaisesRegex(ValueError, "physical Android claim"):
            audit(self.report, self.log)


if __name__ == "__main__":
    unittest.main()
