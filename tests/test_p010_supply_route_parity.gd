extends SceneTree

const Supply = preload("res://scripts/core/SupplyNavigation.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    var comparisons := 0
    var reachable_cells := 0
    var profiles: Array = [
        ["ground","foot",false],["ground","wheeled",true],
        ["ground","tracked",true],["air","air",false],["naval","naval",false]]
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var baseline: Array[int] = []
        var optimized: Array[int] = []
        var terrain: Array = Scenarios.seeded_terrain(74223,dims)
        assert(Rules.valid_terrain(terrain))
        var original: Array = terrain.duplicate(true)
        for profile in profiles:
            var domain: String = profile[0]
            var traction: String = profile[1]
            var motorized: bool = profile[2]
            var target := Vector2i(dims.x-2,0 if domain == "naval" else Scenarios.scale_y(3,dims))
            for weather in ["clear","rain","snow"]:
                for fog in [false,true]:
                    var known: Dictionary = {}
                    for y in range(dims.y):
                        for x in range(int(dims.x/3),dims.x):
                            known[Vector2i(x,y)] = true
                    for variant in [0,1]:
                        var blocked: Array[Vector2i] = []
                        if variant == 1:
                            for y in range(0,dims.y,2):
                                blocked.append(Vector2i(int(dims.x/2),y))
                        var expected: Dictionary
                        var actual: Dictionary
                        var started: int = Time.get_ticks_usec()
                        if comparisons % 2 == 0:
                            expected = reference_distance(terrain,target,blocked,domain,known,fog,weather,traction,motorized)
                            baseline.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            actual = Supply._distance_to_target(terrain,target,blocked,domain,known,fog,weather,traction,motorized)
                            optimized.append(Time.get_ticks_usec()-started)
                        else:
                            actual = Supply._distance_to_target(terrain,target,blocked,domain,known,fog,weather,traction,motorized)
                            optimized.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            expected = reference_distance(terrain,target,blocked,domain,known,fog,weather,traction,motorized)
                            baseline.append(Time.get_ticks_usec()-started)
                        assert(actual == expected and actual.keys() == expected.keys())
                        assert(actual.has(target) and actual[target] == 0 and actual.size() > 1)
                        if fog:
                            for cell in actual:
                                assert(known.has(cell))
                        for cell in blocked:
                            assert(not actual.has(cell))
                        reachable_cells += actual.size()
                        comparisons += 1
        assert(terrain == original and baseline.size() == 60 and optimized.size() == 60)
        baseline.sort()
        optimized.sort()
        print("P010_SUPPLY_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":60,
            "baseline_median_us":(baseline[29]+baseline[30])/2.0,
            "optimized_median_us":(optimized[29]+optimized[30])/2.0,
            "baseline_p95_us":baseline[56],"optimized_p95_us":optimized[56]}))
    var empty: Array[Vector2i] = []
    assert(Supply._distance_to_target([],Vector2i.ZERO,empty,"ground",{},false).is_empty())
    var small: Array = Scenarios.terrain(0)
    assert(Supply._distance_to_target(small,Vector2i(-1,0),empty,"ground",{},false).is_empty())
    assert(Supply._distance_to_target(small,Vector2i.ZERO,empty,"ground",{},true).is_empty())
    assert(comparisons == 180)
    print("PASS P0-10 supply route parity: %d exact searches, %d total distance entries" % [comparisons,reachable_cells])
    quit(0)

# Frozen weighted reverse route from 78f2eadb1a40b83f5d3e7ad2172629b2c502ca60.
static func reference_distance(terrain: Array, target: Vector2i, blocked: Array[Vector2i], domain: String, known: Dictionary, fog: bool, weather: String = "clear", traction: String = "foot", motorized: bool = false) -> Dictionary:
    var distances := {}
    if not Rules.inside(target,terrain) or target in blocked:
        return distances
    if fog and not known.has(target):
        return distances
    distances[target] = 0
    var frontier: Array[Vector2i] = [target]
    var cursor := 0
    while cursor < frontier.size():
        var cell: Vector2i = frontier[cursor]
        cursor += 1
        # Reverse graph: moving from a neighbor into cell costs cell's terrain.
        var entry: int = Rules.entry_cost_half(str(terrain[cell.y][cell.x]), domain, motorized, weather, traction)
        if entry < 0:
            continue
        for direction in Rules.DIRECTIONS:
            var previous: Vector2i = cell + direction
            if not Rules.inside(previous,terrain) or previous in blocked or (fog and not known.has(previous)):
                continue
            if Rules.entry_cost_half(str(terrain[previous.y][previous.x]), domain, motorized, weather, traction) < 0:
                continue
            var distance: int = int(distances[cell]) + entry
            if distances.has(previous) and int(distances[previous]) <= distance:
                continue
            distances[previous] = distance
            frontier.append(previous)
    # Costs were accumulated at half-point precision (including icy roads).
    for cell in distances:
        distances[cell] = ceili(float(distances[cell]) / 2.0)
    return distances

