extends RefCounted
class_name TarvokaCampaignEscort

# Scenario-only convoy marker for C04/C05. It is not an army unit, cannot
# attack or be targeted, and must use the actual weighted ground routes.
# Prototype rule: one escorted movement per player turn, two movement
# points, escort adjacent at departure and within two cells on arrival.
# The selected escort spends its ordinary action, not an extra free action.
const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const CONVOY_POINTS := 2

static func _distance(a: Vector2i,b: Vector2i) -> int:
    return absi(a.x-b.x)+absi(a.y-b.y)

static func start(id: String, position: Vector2i, exit: Vector2i, terrain: Array) -> Dictionary:
    if id.is_empty() or id.length() > 64 or position == exit or not Rules.valid_terrain(terrain):
        return {}
    if not Rules.inside(position,terrain) or not Rules.inside(exit,terrain):
        return {}
    if Rules.movement_cost_for(terrain[position.y][position.x]) < 0 or Rules.movement_cost_for(terrain[exit.y][exit.x]) < 0:
        return {}
    return {"id":id,"pos":position,"moved":false,"arrived":false}

static func valid(convoy: Dictionary, exit: Vector2i, terrain: Array) -> bool:
    if convoy.size() != 4 or not convoy.get("id") is String or str(convoy["id"]).is_empty() or str(convoy["id"]).length() > 64:
        return false
    if not convoy.get("pos") is Vector2i or not convoy.get("moved") is bool or not convoy.get("arrived") is bool:
        return false
    if not Rules.valid_terrain(terrain) or not Rules.inside(exit,terrain) or not Rules.inside(convoy["pos"],terrain):
        return false
    var position: Vector2i = convoy["pos"]
    if Rules.movement_cost_for(terrain[position.y][position.x]) < 0 or Rules.movement_cost_for(terrain[exit.y][exit.x]) < 0:
        return false
    return convoy["arrived"] == (position == exit) and (not convoy["arrived"] or convoy["moved"])

static func begin_turn(convoy: Dictionary) -> Dictionary:
    var next: Dictionary = convoy.duplicate(true)
    if next.get("arrived") == false and next.get("moved") is bool:
        next["moved"] = false
    return next

# The convoy may not pass through an occupied ground cell, even when that
# unit is friendly; ordinary soldier movement is not modified by this helper.
static func quote(convoy: Dictionary, units: Array, escort_id: String, faction: int,
        exit: Vector2i, terrain: Array, obstructions: Array[Vector2i] = [], weather: String = "clear") -> Dictionary:
    if faction not in [0,1] or escort_id.is_empty() or not valid(convoy,exit,terrain):
        return {}
    if convoy["arrived"] or convoy["moved"]:
        return {}
    var origin: Vector2i = convoy["pos"]
    var escort: Dictionary = {}
    var occupied := {}
    var seen := {}
    var blocked: Array[Vector2i] = []
    for cell in obstructions:
        if not Rules.inside(cell,terrain) or cell == origin or cell == exit:
            return {}
        if not cell in blocked:
            blocked.append(cell)
    for unit in units:
        if not unit is Dictionary or not unit.get("id") is String or str(unit["id"]).is_empty() or seen.has(unit["id"]) or unit["id"] == convoy["id"]:
            return {}
        seen[unit["id"]] = true
        if int(unit.get("hp",0)) <= 0:
            continue
        var domain: String = Domains.domain(unit)
        if domain.is_empty() or not unit.get("pos") is Vector2i or not Rules.inside(unit["pos"],terrain):
            return {}
        if domain != Domains.GROUND:
            continue
        var pos: Vector2i = unit["pos"]
        if pos == origin or occupied.has(pos) or pos in obstructions or Rules.movement_cost_for(terrain[pos.y][pos.x]) < 0:
            return {}
        occupied[pos] = true
        blocked.append(pos)
        if unit["id"] == escort_id:
            escort = unit
    if escort.is_empty() or not Turns.can_act(escort,faction) or _distance(escort["pos"],origin) != 1:
        return {}
    var result: Dictionary = Rules.reachable(origin,CONVOY_POINTS,terrain,blocked,"ground",false,[],weather)
    result.erase(origin)
    for cell in result.keys():
        if _distance(escort["pos"],cell) > 2:
            result.erase(cell)
    return result

static func advance(convoy: Dictionary, units: Array, escort_id: String, faction: int,
        destination: Vector2i, exit: Vector2i, terrain: Array,
        obstructions: Array[Vector2i] = [], weather: String = "clear") -> Dictionary:
    var next: Dictionary = convoy.duplicate(true)
    var army: Array = units.duplicate(true)
    var denied := {"valid":false,"convoy":next,"units":army,"cost":0}
    var legal: Dictionary = quote(convoy,units,escort_id,faction,exit,terrain,obstructions,weather)
    if not legal.has(destination):
        return denied
    for unit in army:
        if unit["id"] == escort_id:
            unit["acted"] = true
            unit["moved"] = true
            break
    next["pos"] = destination
    next["moved"] = true
    next["arrived"] = destination == exit
    return {"valid":true,"convoy":next,"units":army,"cost":legal[destination]}
