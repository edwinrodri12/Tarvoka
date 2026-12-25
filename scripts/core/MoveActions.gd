extends RefCounted
class_name TarvokaMoveActions

const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")

# Immutable movement action. Relocation is once per turn; it does NOT consume a subsequent attack.
static func move(units: Array, unit_id: String, destination: Vector2i, faction: int, terrain: Array, weather: String = "clear", planned: Array[Vector2i] = []) -> Dictionary:
    # All validation is read-only until the final successful movement.
    # A single detached army serves both success and every rejection.
    var result: Array = units.duplicate(true)
    var rejected := {"valid": false, "units": result}
    if not Rules.inside(destination,terrain) or unit_id.is_empty():
        return rejected
    var seen_ids := {}
    var occupied_layers: Dictionary = {}
    var moving_index := -1
    for i in range(result.size()):
        var unit = result[i]
        if not (unit is Dictionary):
            return rejected
        var uid = unit.get("id", null)
        if not (uid is String) or uid.is_empty() or seen_ids.has(uid):
            return rejected
        seen_ids[uid] = true
        if Domains.domain(unit).is_empty():
            return rejected
        if int(unit.get("hp", 0)) > 0:
            var position = unit.get("pos", null)
            if not (position is Vector2i) or not Rules.inside(position,terrain):
                return rejected
            var layer: String = Domains.layer(unit)
            if not occupied_layers.has(layer):
                occupied_layers[layer] = {}
            if occupied_layers[layer].has(position):
                return rejected
            occupied_layers[layer][position] = true
        if uid == unit_id:
            moving_index = i
    if moving_index < 0:
        return rejected
    var mover: Dictionary = result[moving_index]
    if not Turns.can_move(mover, faction) or destination == mover.get("pos"):
        return rejected
    if not planned.is_empty():
        if planned[0] != mover["pos"] or planned.back() != destination:
            return rejected
        var step := _last_planned_cell(units,mover,terrain,weather,planned)
        if step["cell"] == mover["pos"]:
            return rejected
        Logistics.consume_move(mover,step["cost"])
        mover["pos"] = step["cell"]
        mover["moved"] = true
        return {"valid":true,"units":result,"cost":step["cost"],"interrupted":step["cell"]!=destination,"move_route":step["route"]}
    var links: Variant = {} if Tape.listening() else null
    var reachable := movement_field(units,mover,terrain,weather,links)
    if not reachable.has(destination):
        return rejected
    if links != null:
        Tape.moved(unit_id,mover["pos"],destination,links)
    Logistics.consume_move(mover, int(reachable[destination]))
    mover["pos"] = destination
    mover["moved"] = true
    return {"valid": true, "units": result, "cost": reachable[destination]}

# Both the order and its optional visual reconstruction use this same
# occupancy, budget and weighted search. Parent links never enter a save.
static func movement_field(units: Array, mover: Dictionary, terrain: Array, weather: String, parents: Variant = null) -> Dictionary:
    var unit_id: String = mover["id"]
    var faction: int = mover["faction"]
    var mover_domain: String = Domains.domain(mover)
    var mover_layer: String = Domains.layer(mover)
    var blockers: Array[Vector2i] = []
    var transit_only: Array[Vector2i] = []
    for other in units:
        if int(other.get("hp", 0)) <= 0 or str(other.get("id", "")) == unit_id or Domains.layer(other) != mover_layer:
            continue
        if int(other.get("faction", -1)) == faction:
            transit_only.append(other["pos"])
        else:
            blockers.append(other["pos"])
    var points := Logistics.movement_budget(mover)
    var origin: Vector2i = mover["pos"]
    return Rules.reachable(origin, points, terrain, blockers, mover_domain, Logistics.road_fast(mover), transit_only, weather, Weather.traction(mover), parents)

# Walk consecutive cells of the disclosed route, never search a detour around
# information hidden before confirmation. Allies allow transit, not landing.
static func _last_planned_cell(units: Array,mover: Dictionary,terrain: Array,
        weather: String,planned: Array[Vector2i]) -> Dictionary:
    var origin: Vector2i = mover["pos"]
    var last: Vector2i = origin
    var spent := 0
    var legal_cost := 0
    var last_index := 0
    var domain: String = Domains.domain(mover)
    var speed: bool = Logistics.road_fast(mover)
    var traction: String = Weather.traction(mover)
    var budget: int = Logistics.movement_budget(mover)*2
    var occupancy: Dictionary = {}
    for unit in units:
        if unit["id"]!=mover["id"] and int(unit.get("hp",0))>0 and Domains.layer(unit)==Domains.layer(mover):
            occupancy[unit["pos"]] = unit["faction"]
    for i in range(1,planned.size()):
        var point: Vector2i = planned[i]
        var delta: Vector2i = point-planned[i-1]
        if absi(delta.x)+absi(delta.y)!=1 or not Rules.inside(point,terrain):
            break
        if occupancy.has(point) and occupancy[point]!=mover["faction"]:
            break
        var kind: String = terrain[point.y][point.x]
        var cost: int = Rules.entry_cost_half(kind,domain,speed,weather,traction)
        if cost<0:
            break
        if i==1 and kind=="mountain" and domain==Domains.GROUND and budget>0 and cost>budget:
            cost=budget
        spent+=cost
        if spent>budget:
            break
        if not occupancy.has(point):
            last=point
            last_index=i
            legal_cost=ceili(float(spent)/2.0)
    return {"cell":last,"cost":legal_cost,"route":planned.slice(0,last_index+1)}
