extends RefCounted

# Editor advisory for new V1 elimination maps only. Ignore temporary occupancy,
# visibility, supplies and action limits. If each army still has a permanent
# survivor in this optimistic projection, neither can eliminate the other.
const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Actions = preload("res://scripts/core/BattleActions.gd")

var _regions := {}
var _cells: Array[Dictionary] = []
var _ranges := {}

static func warning(battle: Dictionary) -> String:
    if battle.is_empty() or battle.has("control") or battle.has("economy"):
        return ""
    return new()._inspect(battle["units"], battle["terrain"])

func _inspect(units: Array, terrain: Array) -> String:
    var can_fall := {}
    var armed := false
    var compatible := false
    for source in units:
        if int(source["attack"]) <= 0 or Domains.targets(source).is_empty():
            continue
        armed = true
        var consumed: bool = source["role"] in Actions.ONE_WAY_ROLES
        for target in units:
            if target["faction"] == source["faction"] or not Domains.can_attack(source,target):
                continue
            compatible = true
            if can_fall.has(target["id"]) and (not consumed or can_fall.has(source["id"])):
                continue
            if _can_meet(source,target,terrain):
                can_fall[target["id"]] = true
                if consumed:
                    can_fall[source["id"]] = true
    var survivors := [false,false]
    for unit in units:
        if not can_fall.has(unit["id"]):
            survivors[unit["faction"]] = true
    if not survivors[0] or not survivors[1]:
        return ""
    if not armed:
        return "Sin victoria posible. Añade unidades de combate."
    if not compatible:
        return "Sin victoria posible. Añade unidades que puedan atacar al rival."
    return "Sin victoria posible. Revisa las rutas, el alcance y los tipos de unidad."

# Label only regions containing deployed units. Every domain has its own
# traversal map, including aircraft sharing coordinates with surface units.
func _region(unit: Dictionary, terrain: Array) -> int:
    var domain := Domains.domain(unit)
    if not _regions.has(domain):
        _regions[domain] = {}
    var labels: Dictionary = _regions[domain]
    var start: Vector2i = unit["pos"]
    if labels.has(start):
        return labels[start]
    var index := _cells.size()
    var bounds := Rect2i(Vector2i.ZERO,Rules.map_size(terrain))
    var queue: Array[Vector2i] = [start]
    var cells := {start:true}
    labels[start] = index
    var cursor := 0
    while cursor < queue.size():
        var current := queue[cursor]
        cursor += 1
        for step in Rules.DIRECTIONS:
            var neighbor: Vector2i = current + step
            if labels.has(neighbor) or not bounds.has_point(neighbor):
                continue
            if Rules.movement_cost_for(terrain[neighbor.y][neighbor.x],domain) > 0:
                labels[neighbor] = index
                cells[neighbor] = true
                queue.append(neighbor)
    _cells.append(cells)
    return index

# Both sides may move over multiple turns. Match region pairs using the
# same Manhattan range interval as Turns.in_attack_range after domain checks.
func _can_meet(source: Dictionary, target: Dictionary, terrain: Array) -> bool:
    var a := _region(source,terrain)
    var b := _region(target,terrain)
    var low: int = source["attack_min_range"]
    var high: int = source["attack_range"]
    var key := Vector4i(mini(a,b),maxi(a,b),low,high)
    if not _ranges.has(key):
        _ranges[key] = _in_range(_cells[a],_cells[b],low,high)
    return _ranges[key]

func _in_range(a: Dictionary, b: Dictionary, low: int, high: int) -> bool:
    if a.size() > b.size():
        return _in_range(b,a,low,high)
    for cell in a:
        for dx in range(-high,high+1):
            var dy_limit := high-absi(dx)
            for dy in range(-dy_limit,dy_limit+1):
                if absi(dx)+absi(dy) >= low and b.has(cell + Vector2i(dx,dy)):
                    return true
    return false
