extends RefCounted
class_name TarvokaUnitRosterContract

# Shared public unit field contract. This deliberately does not validate
# map occupancy, turn ownership or private treasury; callers own those.
# Missing optional stock and reaction fields remain valid on legacy saves
# and masked AI observations. Never infer or reconstruct private fields.
const Domains=preload("res://scripts/core/Domains.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const MAX_UNITS:=256
const MAX_STAT:=10000
const MAX_VISION:=8
const MAX_RANGE:=8

static func valid_profile(unit:Dictionary)->bool:
    if unit.has("role") and (not unit["role"] is String or not Roles.valid(unit["role"])):
        return false
    if unit.has("domain") and not Domains.valid_domain(unit["domain"]):
        return false
    if unit.has("target_domains") and not Domains.valid_targets(unit["target_domains"]):
        return false
    var role:String=str(unit.get("role",""))
    if Arsenal.valid(role):
        var profile:Dictionary=Arsenal.profile(role)
        return unit.get("domain")==profile["domain"] and unit.get("target_domains")==profile["target_domains"]
    return true

# Mirrors the portable field checks, without needing a full state or map.
static func valid_fields(unit:Dictionary)->bool:
    if not unit.get("id") is String or unit["id"].is_empty() or unit["id"].length()>64:
        return false
    if not unit.get("pos") is Vector2i or not unit.get("faction") is int or unit["faction"] not in [0,1]:
        return false
    if not unit.get("hp") is int or unit["hp"]<0 or unit["hp"]>MAX_STAT:
        return false
    if not unit.get("acted") is bool or (unit.has("moved") and not unit["moved"] is bool) or (unit.has("reacted") and not unit["reacted"] is bool):
        return false
    if not valid_profile(unit) or not Logistics.valid_unit(unit):
        return false
    if unit.has("attack_range") and (not unit["attack_range"] is int or unit["attack_range"]<1 or unit["attack_range"]>MAX_RANGE):
        return false
    if unit.has("attack_min_range") and (not unit["attack_min_range"] is int or unit["attack_min_range"]<1 or unit["attack_min_range"]>int(unit.get("attack_range",1))):
        return false
    for stat in ["move_points","attack","defense","cover"]:
        if not unit.get(stat) is int or unit[stat]<0 or unit[stat]>MAX_STAT:
            return false
    return not unit.has("vision") or (unit["vision"] is int and unit["vision"]>=1 and unit["vision"]<=MAX_VISION)
