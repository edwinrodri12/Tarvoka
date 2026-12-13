#!/usr/bin/env python3
"""Exact native capture inventory and cue-order contract (not waveform identification)."""
import json


STUDIO = {
    "mlrs_attack": ["rocket_pulse"] * 12 + ["bay_servo"],
    "attack_heli_fire_missiles": ["rocket", "rocket"],
    "apc_attack": [],  # P06 has its original independent six-shot player.
    "fighter_fighter_attack": ["missile"],
    "bomber_a08_attack": ["bay_servo", "bay_servo"],
    "aa_mobile_g13_attack_air": ["autocannon_pulse"] * 10,
    "corvette_attack": ["naval_cannon"],
    "landing_ship_deploy": ["ramp"],
    "attack_heli_hit_bullet": ["impact_airframe"] * 3,
    "attack_heli_heli_destroy_slow": ["explosion_heavy", "explosion_light", "fire_loop", "debris"],
    "uav_recon_damage_4": ["airframe_crash"],
    "fpv_a02_d4": ["airframe_crash"],
    "logistics_mobile_g16_v4_wreck": ["impact_metal", "debris", "explosion_heavy", "fire_loop"],
    "tank_attack": ["tank_cannon"],
    "missile_boat_m02_move": ["boat_light"],
    "missile_boat_m02_attack": ["missile"],
    "missile_boat_m02_impact": ["impact_metal", "fire_loop"],
    "missile_boat_m02_sink": ["fire_loop", "sinking_hull"],
}
WRECK = {
    "patrol_tactical_wreck": ["fire_loop", "sinking_hull"],
    "corvette_tactical_wreck": ["sinking_hull"],
    "landing_ship_tactical_wreck": ["sinking_hull"],
    "fighter_tactical_wreck": ["fire_loop", "airframe_crash"],
    "bomber_tactical_wreck": ["fire_loop", "airframe_crash"],
    "missile_boat_tactical_wreck": ["fire_loop", "sinking_hull"],
}
PAYLOAD = {
    "bomber_player_payload": ["explosion_light"],
    "bomber_ai_payload": ["explosion_light"],
}
# Focused successor runs reuse the same canonical rows, not a second list.
M02_DELTA = {name: cues for name, cues in STUDIO.items() if name.startswith("missile_boat_")}
M02_DELTA["missile_boat_tactical_wreck"] = WRECK["missile_boat_tactical_wreck"]
CONTRACTS = {"studio": STUDIO, "wreck": WRECK, "a08-payload": PAYLOAD, "m02-delta": M02_DELTA}
PREFIX = "PASS native SFX capture: "


def validate(rows, contract):
    """Return inventory errors; append per-clip identity errors to audit rows."""
    expected = CONTRACTS[contract]
    names = [r["name"] for r in rows]
    errors = []
    if len(names) != len(set(names)):
        errors.append("duplicate native clip names")
    missing = sorted(set(expected) - set(names))
    extra = sorted(set(names) - set(expected))
    if missing:
        errors.append("missing native clips: " + ", ".join(missing))
    if extra:
        errors.append("unexpected native clips: " + ", ".join(extra))
    for row in rows:
        name = row["name"]
        if name not in expected:
            continue
        wanted = expected[name]
        actual = [m["cue"] for m in row["markers"]]
        if actual != wanted:
            row["errors"].append("native cue order differs from contract")
        lines = row.get("native_pass_lines", [])
        if len(lines) != 1 or not lines[0].startswith(PREFIX):
            row["errors"].append("missing unique native completion identity")
            continue
        parts = lines[0][len(PREFIX):].split(" ", 2)
        if len(parts) != 3 or parts[0] + "_" + parts[1] != name:
            row["errors"].append("native completion role/action differs from clip name")
            continue
        try:
            reported = json.loads(parts[2])
        except (ValueError, TypeError):
            reported = None
        if reported != wanted or reported != actual:
            row["errors"].append("native completion cues differ from marker record")
    return errors
