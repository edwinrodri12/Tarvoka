extends RefCounted

const Combat = preload("res://scripts/core/BattleActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")

# Immediate exposure, not a simulated enemy turn. Accept only observed state.
# Each enemy is evaluated independently; summed damage is an upper-bound
# heuristic, not a promise that all attacks can occur in sequence.
static func assess(knowledge: Dictionary, unit: Dictionary, destination: Vector2i) -> Dictionary:
    var result := {"attackers":0,"potential_damage":0,"single_lethal":false,"combined_lethal":false,"support":0,"penalty":0}
    var terrain: Array = knowledge.get("terrain",[])
    if not Rules.inside(destination,terrain):
        return result
    var moved: Dictionary = unit.duplicate(true)
    moved["pos"] = destination
    var side: int = int(unit.get("faction",-1))
    var hp: int = int(unit.get("hp",0))
    if side not in [0,1] or hp <= 0:
        return result
    var positioned: Array = []
    for entry in knowledge.get("units",[]):
        if not entry is Dictionary:
            continue
        positioned.append(moved if str(entry.get("id","")) == str(unit.get("id","")) else entry)
    for entry in positioned:
        if int(entry.get("hp",0)) <= 0 or str(entry.get("id","")) == str(unit.get("id","")):
            continue
        if int(entry.get("faction",-1)) == side:
            var ally_pos: Vector2i = entry["pos"]
            if absi(ally_pos.x-destination.x)+absi(ally_pos.y-destination.y) <= 2:
                result["support"] += 1
            continue
        if not Turns.in_attack_range(entry,moved):
            continue
        # Enemy readiness and exact ammunition are private. Assume a shot
        # is available; never reward moving into range of a secretly dry gun.
        var threat: Dictionary = entry.duplicate(true)
        if threat.has("ammo"):
            threat["ammo"] = 1
        threat.erase("reacted")
        var strike: Dictionary = Combat.preview_exchange(threat,moved,false,terrain,knowledge.get("economy",{}),positioned,knowledge.get("camps",[]))
        if not strike.get("valid",false):
            continue
        var damage: int = int(strike.get("damage",0))
        if damage <= 0:
            continue
        result["attackers"] += 1
        result["potential_damage"] += damage
        result["single_lethal"] = bool(result["single_lethal"]) or damage >= hp
    result["combined_lethal"] = int(result["potential_damage"]) >= hp
    # Modest support preference; lethal exposure is substantially more
    # expensive but never vetoes an otherwise legal mandatory advance.
    result["penalty"] = mini(6000,int(result["potential_damage"])*180)
    if result["combined_lethal"]:
        result["penalty"] += 8500
    result["penalty"] -= mini(3,int(result["support"]))*35
    return result

# Public convenience entry point for tests/diagnostics; production AI has
# already created its redacted knowledge snapshot and calls assess directly.
static func for_faction(state: Dictionary, unit_id: String, destination: Vector2i, side: int) -> Dictionary:
    if side not in [0,1]:
        return {}
    var knowledge: Dictionary = Observation.for_faction(state,side)
    for unit in knowledge.get("units",[]):
        if int(unit.get("faction",-1)) == side and str(unit.get("id","")) == unit_id:
            return assess(knowledge,unit,destination)
    return {}
