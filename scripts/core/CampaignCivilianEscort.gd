extends RefCounted
class_name TarvokaCampaignCivilianEscort

# C05 scenario helper, not army units or new global movement rules.
# Two civilian markers share an evacuation exit. Once arrived, a group
# leaves the active grid so a later group can use the same exit.
const Escort = preload("res://scripts/core/CampaignEscort.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const IDS := ["C05_CIV1","C05_CIV2"]

static func start(first: Vector2i,second: Vector2i,exit: Vector2i,terrain: Array) -> Array:
    if first == second:
        return []
    var groups: Array = [Escort.start(IDS[0],first,exit,terrain),Escort.start(IDS[1],second,exit,terrain)]
    return groups if valid(groups,exit,terrain) else []

static func valid(groups: Array,exit: Vector2i,terrain: Array) -> bool:
    if groups.size() != IDS.size():
        return false
    var active := {}
    for i in range(groups.size()):
        var group = groups[i]
        if not group is Dictionary or not Escort.valid(group,exit,terrain) or group["id"] != IDS[i]:
            return false
        if not group["arrived"]:
            if active.has(group["pos"]):
                return false
            active[group["pos"]] = true
    return true

static func active_cells(groups: Array,exit: Vector2i,terrain: Array) -> Array[Vector2i]:
    var cells: Array[Vector2i] = []
    if not valid(groups,exit,terrain):
        return cells
    for group in groups:
        if not group["arrived"]:
            cells.append(group["pos"])
    return cells

static func evacuated_count(groups: Array,exit: Vector2i,terrain: Array) -> int:
    if not valid(groups,exit,terrain):
        return 0
    var count := 0
    for group in groups:
        if group["arrived"]:
            count += 1
    return count

static func begin_turn(groups: Array,exit: Vector2i,terrain: Array) -> Array:
    if not valid(groups,exit,terrain):
        return []
    var next: Array = []
    for group in groups:
        next.append(Escort.begin_turn(group))
    return next

static func _index(group_id: String) -> int:
    return IDS.find(group_id)

static func _obstacles(groups: Array,index: int,obstructions: Array[Vector2i]) -> Array[Vector2i]:
    var result: Array[Vector2i] = obstructions.duplicate()
    for i in range(groups.size()):
        if i != index and not groups[i]["arrived"]:
            result.append(groups[i]["pos"])
    return result

static func quote(groups: Array,group_id: String,units: Array,escort_id: String,faction: int,
        exit: Vector2i,terrain: Array,obstructions: Array[Vector2i] = []) -> Dictionary:
    var index: int = _index(group_id)
    if index < 0 or not valid(groups,exit,terrain):
        return {}
    return Escort.quote(groups[index],units,escort_id,faction,exit,terrain,_obstacles(groups,index,obstructions))

static func advance(groups: Array,group_id: String,units: Array,escort_id: String,faction: int,
        destination: Vector2i,exit: Vector2i,terrain: Array,
        obstructions: Array[Vector2i] = []) -> Dictionary:
    var denied := {"valid":false,"groups":groups.duplicate(true),"units":units.duplicate(true),"cost":0}
    var index: int = _index(group_id)
    if index < 0 or not valid(groups,exit,terrain):
        return denied
    var moved: Dictionary = Escort.advance(groups[index],units,escort_id,faction,destination,exit,terrain,_obstacles(groups,index,obstructions))
    if not moved["valid"]:
        return denied
    var next: Array = groups.duplicate(true)
    next[index] = moved["convoy"]
    if not valid(next,exit,terrain):
        return denied
    return {"valid":true,"groups":next,"units":moved["units"],"cost":moved["cost"]}
