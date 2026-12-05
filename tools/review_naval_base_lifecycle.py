"""Verify the existing Naval Base native report and both M07 lifecycle markers.

This validates report completeness and traceability, not rendered geometry or
physical Android performance. The Godot runner remains the test authority.
"""
import argparse
import json
from pathlib import Path

MARKERS = ("PASS NAVAL BASE PLAYABLE 3D:", "PASS M07 SHIPYARD LIFECYCLE:",
           "PASS M07 SUPPLY LIFECYCLE:")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def both_sides(report, key):
    rows = report.get(key)
    require(type(rows) is list and len(rows) == 2, key + ": expected two cases")
    require(all(type(row) is dict and type(row.get("side")) is int for row in rows),
            key + ": invalid faction")
    require({row["side"] for row in rows} == {0, 1}, key + ": missing or repeated faction")
    return rows


def exact_int(row, key, value):
    return type(row.get(key)) is int and row[key] == value


def audit(report, log):
    require(type(report) is dict, "invalid report")
    require(report.get("engine") == "Godot 4.3 native Mesa GL Compat", "wrong renderer")
    require(report.get("android_hardware_fps_measured") is False, "invalid physical Android claim")
    require(report.get("battle_state_unchanged") is True, "battle state changed")
    require(exact_int(report, "variants", 120) and exact_int(report, "real_coastal_producers", 2)
            and exact_int(report, "land_producers", 0), "incomplete naval base coverage")
    for marker in MARKERS:
        require(sum(line.startswith(marker) for line in log.splitlines()) == 1,
                "missing or repeated native marker: " + marker)
    for row in both_sides(report, "m07_production_lifecycle"):
        require(row.get("role") == "landing_ship" and exact_int(row, "cost", 900),
                "wrong M07 production identity")
        require(all(row.get(key) is True for key in ("save_roundtrip", "rendered_at_dock",
                                                    "rendered_after_move")), "incomplete M07 production")
    for row in both_sides(report, "m07_supply_lifecycle"):
        cap, partial, damage = (row.get(k) for k in ("fuel_capacity", "partial_fuel", "stranding_damage"))
        require(all(type(v) is int for v in (cap, partial, damage))
                and 0 < partial < cap and damage > 0, "invalid M07 fuel evidence")
        require(all(row.get(key) is True for key in ("dock_upkeep_protected", "field_supply_rejected",
                    "critical_damage_rendered", "defeated_model_removed", "defeat_save_roundtrip")),
                "incomplete M07 supply coverage")
    return {"variants": 120, "production_cases": 2, "supply_cases": 2,
            "android_hardware_fps_measured": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("log", type=Path)
    args = parser.parse_args()
    try:
        result = audit(json.loads(args.report.read_text()), args.log.read_text())
    except (ValueError, OSError) as error:
        parser.exit(1, "FAIL naval lifecycle evidence: " + str(error) + "\n")
    print("PASS naval lifecycle evidence: " + json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    main()
