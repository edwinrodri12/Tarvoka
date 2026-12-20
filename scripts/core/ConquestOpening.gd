extends RefCounted

# Opt-in skirmish pilot for the fixed compact scenarios. No change to
# campaign, shared map codes, standard deployment, or classic save fields.
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const ROSTER_ID := 3
const START_CREDITS := 400

static func available(scenario: int, dimensions: Vector2i) -> bool:
    return scenario >= 0 and scenario < Scenarios.LABELS.size() and dimensions == Vector2i(10,8)

static func units() -> Array:
    var result: Array = []
    for faction in [0,1]:
        for y in [2,4]:
            result.append(Roles.make_unit("P%d_%d" % [faction,y],faction,Vector2i(1 if faction == 0 else 8,y),"line"))
    return result

static func economy(terrain: Array) -> Dictionary:
    if Rules.map_size(terrain) != Vector2i(10,8):
        return {}
    var result: Dictionary = Economy.create(terrain,true)
    if result.is_empty():
        return {}
    result["credits"] = [START_CREDITS,START_CREDITS]
    result[Economy.CONQUEST_FIELD] = true
    result[Economy.PROFILE_FIELD] = Economy.DISTRICT_PROFILE
    result["sites"] = result["sites"].filter(func(site): return site["kind"] == "factory")
    # Each capital pairs its city with an adjacent factory. Surrounding
    # neutral suburbs supply income; a central pair rewards expansion.
    _pair(result,Vector2i(1,3),"city",true)
    for cell in [Vector2i(2,3),Vector2i(3,1),Vector2i(3,4),Vector2i(3,6),Vector2i(4,5)]:
        _pair(result,cell,"city")
    _pair(result,Vector2i(3,2),"artillery_depot")
    _pair(result,Vector2i(3,5),"armor_plant")
    return result if Economy.valid(result,terrain) else {}

static func _pair(economy_data: Dictionary, cell: Vector2i, kind: String, home: bool = false) -> void:
    for side in [0,1]:
        var x: int = cell.x if side == 0 else 9-cell.x
        var site := {"kind":kind,"pos":Vector2i(x,cell.y),"owner":side if home else -1}
        if kind != "city":
            site["produced_turn"] = -1
        economy_data["sites"].append(site)
