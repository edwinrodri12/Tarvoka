extends SceneTree

const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")

func _initialize() -> void:
    var comparisons := 0
    var entries := 0
    var rng := RandomNumberGenerator.new()
    rng.seed = 291208
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var baseline: Array[int] = []
        var optimized: Array[int] = []
        for climate in ["clear","rain","snow"]:
            for domain in ["ground","air","naval"]:
                for chassis in ["foot","tracked","wheeled","air","naval"]:
                    for motorized in [false,true]:
                        for variant in range(4):
                            var terrain: Array = []
                            var tiles := ["plain","road","forest","mountain","water"]
                            for y in range(dims.y):
                                var row: Array = []
                                for x in range(dims.x):
                                    row.append(tiles[rng.randi_range(0,4)])
                                terrain.append(row)
                            var origin := Vector2i(rng.randi_range(1,dims.x-2),rng.randi_range(1,dims.y-2))
                            terrain[origin.y][origin.x] = "water" if domain == "naval" else "plain"
                            var blocked: Array[Vector2i] = []
                            var transit: Array[Vector2i] = []
                            for n in range(24):
                                var cell := Vector2i(rng.randi_range(0,dims.x-1),rng.randi_range(0,dims.y-1))
                                if cell != origin:
                                    if n%2 == 0:
                                        blocked.append(cell)
                                    else:
                                        transit.append(cell)
                            var points: int = [0,1,5,10][variant]
                            var original: Array = terrain.duplicate(true)
                            var original_blocked: Array = blocked.duplicate()
                            var original_transit: Array = transit.duplicate()
                            var expected: Dictionary
                            var actual: Dictionary
                            var started: int = Time.get_ticks_usec()
                            if comparisons%2 == 0:
                                expected = reference_reachable(origin,points,terrain,blocked,domain,motorized,transit,climate,chassis)
                                baseline.append(Time.get_ticks_usec()-started)
                                started = Time.get_ticks_usec()
                                actual = Rules.reachable(origin,points,terrain,blocked,domain,motorized,transit,climate,chassis)
                                optimized.append(Time.get_ticks_usec()-started)
                            else:
                                actual = Rules.reachable(origin,points,terrain,blocked,domain,motorized,transit,climate,chassis)
                                optimized.append(Time.get_ticks_usec()-started)
                                started = Time.get_ticks_usec()
                                expected = reference_reachable(origin,points,terrain,blocked,domain,motorized,transit,climate,chassis)
                                baseline.append(Time.get_ticks_usec()-started)
                            assert(actual == expected and actual.keys() == expected.keys())
                            assert(terrain == original and blocked == original_blocked and transit == original_transit)
                            assert(actual.get(origin,-1) == 0)
                            for cell in actual:
                                assert(int(actual[cell]) <= points and cell not in blocked)
                                assert(cell == origin or cell not in transit)
                            entries += actual.size()
                            comparisons += 1
        assert(baseline.size() == 360 and optimized.size() == 360)
        baseline.sort()
        optimized.sort()
        print("REACHABLE_LOOKUP_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":360,
            "baseline_median_us":(baseline[179]+baseline[180])/2.0,
            "optimized_median_us":(optimized[179]+optimized[180])/2.0,
            "baseline_p95_us":baseline[341],"optimized_p95_us":optimized[341]}))
    _edge_contract()
    assert(comparisons == 1080 and entries > comparisons)
    print("PASS reachable lookup parity: %d exact ordered maps, %d entries" % [comparisons,entries])
    quit(0)

func _edge_contract() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var origin := Vector2i(2,2)
    var empty: Array[Vector2i] = []
    var occupied: Array[Vector2i] = [origin]
    assert(Rules.reachable(origin,3,terrain,occupied).is_empty())
    assert(Rules.reachable(origin,-1,terrain,empty).is_empty())
    assert(Rules.reachable(Vector2i(-1,2),3,terrain,empty).is_empty())
    assert(Rules.reachable(origin,3,terrain,empty,"invalid").is_empty())
    assert(Rules.reachable(origin,3,terrain,empty,"ground",false,empty,"invalid").is_empty())
    terrain[2][3] = "mountain"
    terrain[2][4] = "mountain"
    var mountain: Dictionary = Rules.reachable(origin,1,terrain,empty)
    assert(mountain.get(Vector2i(3,2),-1) == 1 and not mountain.has(Vector2i(4,2)))
    terrain[2][3] = "road"
    terrain[2][4] = "road"
    var ally: Array[Vector2i] = [Vector2i(3,2),Vector2i(3,2)]
    var road: Dictionary = Rules.reachable(origin,1,terrain,empty,"ground",true,ally)
    assert(not road.has(Vector2i(3,2)) and road.get(Vector2i(4,2),-1) == 1)
    terrain[2][2] = "water"
    assert(Rules.reachable(origin,3,terrain,empty).is_empty())
    assert(Rules.reachable(origin,3,terrain,empty,"naval").has(origin))
    terrain[0].pop_back()
    assert(Rules.reachable(origin,3,terrain,empty).is_empty())
    print("PASS reachable edge contract: invalid input, half roads, allied transit and one mountain")

# Frozen implementation from b732f8f3796d3b4705da76d9a18e1aec4201422f.
static func reference_reachable(origin: Vector2i, points: int, terrain: Array, blocked: Array[Vector2i], domain: String = "ground", motorized: bool = false, transit_only: Array[Vector2i] = [], weather: String = "clear", traction: String = "foot") -> Dictionary:
    var distances := {}
    if not Rules.valid_terrain(terrain) or not Rules.inside(origin, terrain) or points < 0 or origin in blocked or not Domains.valid_domain(domain):
        return distances
    if Rules.movement_cost_for(terrain[origin.y][origin.x], domain) < 0:
        return {}
    if not Weather.valid(weather) or traction not in Weather.TRACTIONS:
        return {}
    var road_bonus: bool = motorized and domain == Domains.GROUND
    var scale: int = 2 if road_bonus else 1
    var budget: int = points * scale
    distances[origin] = 0
    var frontier: Array[Vector2i] = [origin]
    # Weighted relaxation: keeps the cheapest route on nonuniform roads.
    var cursor := 0
    while cursor < frontier.size():
        var current: Vector2i = frontier[cursor]
        cursor += 1
        for direction in Rules.DIRECTIONS:
            var next: Vector2i = current + direction
            if not Rules.inside(next, terrain) or next in blocked:
                continue
            var kind: String = str(terrain[next.y][next.x])
            var half_cost: int = Rules.entry_cost_half(kind,domain,road_bonus,weather,traction)
            if half_cost < 0:
                continue
            var cost: int = half_cost if road_bonus else half_cost / 2
            # A slow unit can climb ONE adjacent mountain, using its whole
            # move allowance. No chain of mountain shortcuts is permitted.
            if domain == Domains.GROUND and kind == "mountain" and current == origin and points > 0 and cost > budget:
                cost = budget
            var total: int = int(distances[current]) + cost
            if total > budget or (distances.has(next) and int(distances[next]) <= total):
                continue
            distances[next] = total
            frontier.append(next)
    # Allies are traversable intermediate tiles but never valid destinations.
    # Filter only AFTER the path search so units can move through a friendly line.
    var legal_endpoints: Dictionary = {}
    for cell in distances:
        if cell != origin and cell in transit_only:
            continue
        legal_endpoints[cell] = ceili(float(distances[cell]) / 2.0) if road_bonus else int(distances[cell])
    return legal_endpoints
