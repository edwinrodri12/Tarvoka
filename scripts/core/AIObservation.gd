extends RefCounted

const Visibility = preload("res://scripts/core/Visibility.gd")

# Planning projection, not a save or an authoritative battle state.
# Missing stock fields mean the threat model assumes availability; real
# Session actions always resolve using the original authoritative state.
const PRIVATE_STOCK := ["ammo","fuel","supply_ammo","supply_fuel","supply_used","reacted"]

static func for_faction(state: Dictionary, side: int) -> Dictionary:
    if side not in [0,1]:
        return {}
    var observed: Dictionary = Visibility.observed_state(state,side)
    for unit in observed.get("units",[]):
        if not unit is Dictionary or not unit.get("faction") is int or unit["faction"] not in [0,1]:
            return {}
        if unit["faction"]==side:
            continue
        for key in PRIVATE_STOCK:
            unit.erase(key)
    return observed
