extends RefCounted
class_name TarvokaTurns

const Domains = preload("res://scripts/core/Domains.gd")

# Pure turn bookkeeping, independent of scene nodes and Android input.
static func begin_turn(units: Array, faction: int) -> Array:
    return begin_turn_owned(units.duplicate(true),faction)

# Internal phase fast path: caller must exclusively own the array and its
# nested dictionaries. Public begin_turn remains detached.
static func begin_turn_owned(result: Array, faction: int) -> Array:
    for unit in result:
        if unit is Dictionary and int(unit.get("faction", -1)) == faction and int(unit.get("hp", 0)) > 0:
            unit["acted"] = false
            # The movement flag is optional in pre-upgrade JSON saves.
            if unit.has("moved"):
                unit["moved"] = false
            # Field logistics can transfer inventory only once each turn.
            if unit.has("supply_used"):
                unit["supply_used"] = false
            # Ready to defend once when the NEXT enemy turn begins.
            if unit.has("reacted"):
                unit["reacted"] = false
    return result

static func can_act(unit: Dictionary, faction: int) -> bool:
    return int(unit.get("hp", 0)) > 0 and int(unit.get("faction", -1)) == faction and not bool(unit.get("acted", true))

# A unit may move once and attack once on the SAME turn. Attack also
# works without moving; an attack ends its actions, including movement.
static func can_move(unit: Dictionary, faction: int) -> bool:
    return can_act(unit, faction) and not bool(unit.get("moved", false))

# Attack range is distinct from the number of movement points. Infantry
# currently defaults to 1..1, while future ranged roles can set min/max.
static func in_attack_range(attacker: Dictionary, defender: Dictionary) -> bool:
    var origin = attacker.get("pos", null)
    var target = defender.get("pos", null)
    if not origin is Vector2i or not target is Vector2i:
        return false
    var low: int = int(attacker.get("attack_min_range", 1))
    var high: int = int(attacker.get("attack_range", 1))
    if low < 1 or high < low or high > 8:
        return false
    # The geometry rejection is cheaper than inspecting target domains.
    # Both checks are pure; no out-of-range unit can be a legal target.
    var distance: int = absi(origin.x - target.x) + absi(origin.y - target.y)
    if distance < low or distance > high:
        return false
    return Domains.can_attack(attacker, defender)

static func mark_acted(units: Array, unit_id: String, faction: int) -> Dictionary:
    var result := units.duplicate(true)
    for unit in result:
        if unit is Dictionary and str(unit.get("id", "")) == unit_id:
            if not can_act(unit, faction):
                return {"valid": false, "units": result}
            unit["acted"] = true
            return {"valid": true, "units": result}
    return {"valid": false, "units": result}

static func winner(units: Array) -> int:
    # A second distinct living faction proves there is no sole winner.
    # Keep an explicit found flag rather than using -1 as a sentinel:
    # legacy records may themselves carry an arbitrary faction value.
    var found:bool=false
    var surviving_faction:int=-1
    for unit in units:
        if unit is Dictionary and int(unit.get("hp",0))>0:
            var side:int=int(unit.get("faction",-1))
            if found and side!=surviving_faction:
                return -1
            surviving_faction=side
            found=true
    return surviving_faction if found else -1
