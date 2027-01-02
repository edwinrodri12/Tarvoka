extends RefCounted

const Rules = preload("res://scripts/core/Rules.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")

static func unit(field: Dictionary, id: String) -> Dictionary:
    for item in field["units"]:
        if item["id"] == id:
            return item
    return {}

static func reachable(field: Dictionary, id: String, side: int, terrain: Array) -> Dictionary:
    var actor: Dictionary = unit(field,id)
    if not Turns.can_move(actor,side):
        return {}
    var blocked: Array[Vector2i] = []
    var friendly: Array[Vector2i] = []
    for other in field["units"]:
        if other["id"] == id or other["hp"] <= 0 or Domains.layer(other) != Domains.layer(actor):
            continue
        if other["faction"] == side:
            friendly.append(other["pos"])
        else:
            blocked.append(other["pos"])
    var cells: Dictionary = Rules.reachable(actor["pos"],Logistics.movement_budget(actor),terrain,
        blocked,Domains.domain(actor),Logistics.road_fast(actor),friendly,Weather.from_state(field),Weather.traction(actor))
    cells.erase(actor["pos"])
    return cells

static func fire(field: Dictionary, source: String, target: String, side: int,
        allow_counter: bool = true) -> bool:
    var terrain: Array = field["terrain"]
    var shot: Dictionary = Combat.attack(field["units"],source,target,side,allow_counter,
        Rules.map_size(terrain),terrain)
    if not shot["valid"]:
        return false
    if Tape.listening():
        Tape.fired(field["units"],shot,source,target)
    field["units"] = shot["units"]
    return true

# Whom the rival fires at, in the order of its plan. At the highest level it
# finishes off first whoever it can (CampaignLevel).
static func targets(field: Dictionary, source: String, plan: Array) -> Array:
    if not field.get("finishes",false):
        return plan
    var terrain: Array = field["terrain"]
    var doomed: Array = plan.filter(func(id):
        var shot: Dictionary = Combat.attack(field["units"],source,id,1,false,Rules.map_size(terrain),terrain)
        return shot["valid"] and unit({"units":shot["units"]},id)["hp"] <= 0)
    return doomed+plan.filter(func(id): return id not in doomed)

static func occupy(field: Dictionary, ownership: Dictionary, side: int) -> void:
    for actor in field["units"]:
        if actor["faction"] == side and Economy.can_capture(actor) and ownership.has(actor["pos"]):
            ownership[actor["pos"]] = side

static func distance(a: Vector2i, b: Vector2i) -> int:
    return absi(a.x-b.x)+absi(a.y-b.y)

static func approach(field: Dictionary, id: String, side: int, goal: Vector2i) -> void:
    var actor: Dictionary = unit(field,id)
    if actor["hp"] <= 0:
        return
    var terrain: Array = field["terrain"]
    var candidates: Dictionary = reachable(field,id,side,terrain)
    var target: Vector2i = actor["pos"]
    var remaining: int = distance(target,goal)
    for cell in candidates:
        var score: int = distance(cell,goal)
        if score < remaining or (score == remaining and target != actor["pos"] and cell.y < target.y):
            target = cell
            remaining = score
    if target == actor["pos"]:
        return
    var result: Dictionary = Move.move(field["units"],id,target,side,terrain,Weather.from_state(field))
    if result["valid"]:
        field["units"] = result["units"]
