extends SceneTree

const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var comparisons := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = Scenarios.seeded_terrain(14321,dims)
        var target := Vector2i(dims.x/2,dims.y/2)
        var blocked: Array[Vector2i] = [Vector2i(2,2),target+Vector2i.RIGHT]
        var enemies: Array = [
            {"pos":Vector2i(1,1),"faction":0,"hp":10,"domain":"ground"},
            {"pos":Vector2i(dims.x-2,dims.y-2),"faction":0,"hp":10,"domain":"air"},
            {"pos":target,"faction":0,"hp":10,"domain":"naval"}
        ]
        for weather in ["clear","rain","snow"]:
            for motorized in [false,true]:
                var expected: Dictionary = reference_relay(terrain,target,blocked,weather,"foot",motorized)
                var actual: Dictionary = AI._route_to_relay(terrain,target,blocked,weather,"foot",motorized)
                assert(actual == expected and actual.keys() == expected.keys())
                comparisons += 1
            for domain in ["ground","air","naval"]:
                for limits in [Vector2i(1,1),Vector2i(2,3),Vector2i(1,8),Vector2i(0,3),Vector2i(1,9)]:
                    var attacker := {"pos":Vector2i(0,0),"faction":1,"hp":10,
                        "domain":domain,"target_domains":["ground","air","naval"],
                        "attack_min_range":limits.x,"attack_range":limits.y}
                    var expected: Dictionary = reference_approach(terrain,enemies,blocked,attacker,weather)
                    var actual: Dictionary = AI._approach_costs(terrain,enemies,blocked,attacker,weather)
                    assert(actual == expected and actual.keys() == expected.keys())
                    comparisons += 1
    assert(comparisons == 153)
    print("PASS P0-10 route parity: %d exact legacy comparisons including insertion order" % comparisons)
    quit(0)

# Frozen pre-optimization reference, commit 51e9469321242bf882c187e57ce2a36b44a055d1.
# Do not update alongside the production algorithm.
static func reference_relay(terrain: Array, target: Vector2i, blocked: Array[Vector2i], weather: String = "clear", traction: String = "foot", motorized: bool = false) -> Dictionary:
    var distances: Dictionary = {}
    if not Rules.valid_terrain(terrain) or not Rules.inside(target,terrain) or target in blocked:
        return distances
    if Rules.entry_cost_half(str(terrain[target.y][target.x]),"ground",motorized,weather,traction) < 0:
        return distances
    distances[target] = 0
    var queue: Array[Vector2i] = [target]
    var cursor := 0
    while cursor < queue.size():
        var current: Vector2i = queue[cursor]
        cursor += 1
        var enter_cost: int = Rules.entry_cost_half(str(terrain[current.y][current.x]),"ground",motorized,weather,traction)
        for direction in Rules.DIRECTIONS:
            var previous: Vector2i = current + direction
            if not Rules.inside(previous,terrain) or previous in blocked:
                continue
            if Rules.entry_cost_half(str(terrain[previous.y][previous.x]),"ground",motorized,weather,traction) < 0:
                continue
            var proposed: int = int(distances[current]) + enter_cost
            if not distances.has(previous) or proposed < int(distances[previous]):
                distances[previous] = proposed
                queue.append(previous)
    # Expose whole-points, retaining the legacy scale while keeping exact
    # half-point path preferences for motorized road routing internally.
    for cell in distances:
        distances[cell] = ceili(float(distances[cell]) / 2.0)
    return distances

static func reference_approach(terrain: Array, enemies: Array, blocked: Array[Vector2i], attacker: Dictionary, weather: String = "clear") -> Dictionary:
    var distances: Dictionary = {}
    if not Rules.valid_terrain(terrain):
        return distances
    var queue: Array[Vector2i] = []
    var melee: bool = int(attacker.get("attack_min_range", 1)) == 1 and int(attacker.get("attack_range", 1)) == 1
    var domain: String = Domains.domain(attacker)
    var road_fast: bool = Logistics.road_fast(attacker)
    var traction: String = Weather.traction(attacker)
    if domain.is_empty():
        return distances
    for enemy in enemies:
        if not Domains.can_attack(attacker, enemy):
            continue
        var candidates: Array[Vector2i] = []
        if melee:
            # Preserve established melee tie-breaking and existing AI tests.
            var center: Vector2i = enemy["pos"]
            for direction in Rules.DIRECTIONS:
                candidates.append(center + direction)
        else:
            # Build actual ranged firing cells instead of trying to approach
            # an enemy until adjacent (illegal for min-range 2 artillery).
            var shooter: Dictionary = attacker.duplicate(true)
            for y in range(Rules.map_size(terrain).y):
                for x in range(Rules.map_size(terrain).x):
                    var cell := Vector2i(x, y)
                    shooter["pos"] = cell
                    if Turns.in_attack_range(shooter, enemy):
                        candidates.append(cell)
        for goal in candidates:
            if not Rules.inside(goal,terrain) or goal in blocked:
                continue
            if Rules.entry_cost_half(str(terrain[goal.y][goal.x]),domain,road_fast,weather,traction) < 0:
                continue
            if not distances.has(goal):
                distances[goal] = 0
                queue.append(goal)
    var cursor := 0
    while cursor < queue.size():
        var current: Vector2i = queue[cursor]
        cursor += 1
        var enter_cost: int = Rules.entry_cost_half(str(terrain[current.y][current.x]),domain,road_fast,weather,traction)
        for direction in Rules.DIRECTIONS:
            var previous: Vector2i = current + direction
            if not Rules.inside(previous,terrain) or previous in blocked:
                continue
            if Rules.entry_cost_half(str(terrain[previous.y][previous.x]),domain,road_fast,weather,traction) < 0:
                continue
            var proposed: int = int(distances[current]) + enter_cost
            if not distances.has(previous) or proposed < int(distances[previous]):
                distances[previous] = proposed
                queue.append(previous)
    # Expose whole-points, retaining the legacy scale while keeping exact
    # half-point path preferences for motorized road routing internally.
    for cell in distances:
        distances[cell] = ceili(float(distances[cell]) / 2.0)
    return distances

