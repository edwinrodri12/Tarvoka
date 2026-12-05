extends SceneTree

func _initialize() -> void:
    var rules = load("res://scripts/core/Rules.gd")
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    terrain[0][1] = "water"
    terrain[1][0] = "forest"
    var blocked: Array[Vector2i] = [Vector2i(2, 0)]
    var no_blocked: Array[Vector2i] = []
    var reachable: Dictionary = rules.reachable(Vector2i(0, 0), 2, terrain, blocked)
    assert(reachable.has(Vector2i(0, 0)))
    assert(not reachable.has(Vector2i(1, 0)))
    assert(not reachable.has(Vector2i(2, 0)))
    assert(reachable[Vector2i(0, 1)] == 2)
    assert(not reachable.has(Vector2i(0, 2)))
    assert(rules.reachable(Vector2i(-1, 0), 3, terrain, blocked).is_empty())
    var invalid: Array = terrain.duplicate(true)
    invalid[7][9] = "lava"
    assert(rules.reachable(Vector2i(0, 0), 3, invalid, no_blocked).is_empty())
    invalid[7][9] = 1
    assert(rules.reachable(Vector2i(0, 0), 3, invalid, no_blocked).is_empty())
    invalid[7].pop_back()
    assert(rules.reachable(Vector2i(0, 0), 3, invalid, no_blocked).is_empty())
    invalid = terrain.duplicate(true)
    invalid[0][0] = "water"
    assert(rules.reachable(Vector2i(0, 0), 3, invalid, no_blocked).is_empty())
    # Consolidated regression coverage from independent movement PRs #1-#4.
    var blocked_origin: Array[Vector2i] = [Vector2i(0, 0)]
    assert(rules.reachable(Vector2i(0, 0), 3, terrain, blocked_origin).is_empty())
    var stationary: Dictionary = rules.reachable(Vector2i(4, 4), 0, terrain, no_blocked)
    assert(stationary.size() == 1 and stationary[Vector2i(4, 4)] == 0)
    assert(rules.reachable(Vector2i(4, 4), -1, terrain, no_blocked).is_empty())
    var short_map: Array = terrain.duplicate(true)
    short_map.pop_back()
    assert(rules.reachable(Vector2i(4, 4), 2, short_map, no_blocked).is_empty())
    # A longer path through roads can cost less than the direct mountain route.
    var weighted: Array = terrain.duplicate(true)
    weighted[0][1] = "mountain"
    weighted[1][0] = "road"
    weighted[1][1] = "road"
    weighted[1][2] = "road"
    weighted[0][2] = "road"
    var best: Dictionary = rules.reachable(Vector2i(0, 0), 4, weighted, no_blocked)
    assert(best[Vector2i(1, 0)] == 3)
    assert(best[Vector2i(2, 0)] == 4)
    assert(best[Vector2i(2, 1)] == 3)
    assert(best[Vector2i(1, 1)] == 2)
    _check_road_corridors(rules)
    print("PASS: movement rules and terrain integrity")
    quit()

# Focused historical #282/#585 road and large-map contract, extended
# across mirrored edges and all climates. Exact endpoints are computed
# independently from a straight, one-tile corridor, not another router.
func _check_road_corridors(rules) -> void:
    var checked := 0
    var invalid := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            var road_y: int = 0 if side == 0 else dims.y-1
            var edge: int = 0 if side == 0 else dims.x-1
            var dx: int = 1 if side == 0 else -1
            var origin := Vector2i(edge,road_y)
            var map: Array = []
            for y in range(dims.y):
                var row: Array = []
                row.resize(dims.x)
                row.fill("road" if y == road_y else "water")
                map.append(row)
            var original: Array = map.duplicate(true)
            var empty: Array[Vector2i] = []
            var allies: Array[Vector2i] = [origin+Vector2i(dx,0)]
            var enemy: Array[Vector2i] = allies.duplicate()
            assert(rules.inside(Vector2i(dims.x-1,dims.y-1),map))
            for climate in ["clear","rain","snow"]:
                for motorized in [false,true]:
                    var traction: String = "wheeled" if motorized else "foot"
                    var half: int = 3 if motorized and climate == "snow" else (1 if motorized else 2)
                    var count: int = mini(dims.x-1,floori(8.0/float(half)))
                    var expected: Dictionary = {origin:0}
                    for n in range(2,count+1):
                        expected[origin+Vector2i(dx*n,0)] = ceili(float(n*half)/2.0)
                    var routes: Dictionary = rules.reachable(origin,4,map,empty,"ground",motorized,allies,climate,traction)
                    assert(routes == expected)
                    assert(not routes.has(allies[0]))
                    assert(not routes.has(origin+Vector2i(dx*(count+1),0)))
                    for repeat in range(3):
                        assert(rules.reachable(origin,4,map,empty,"ground",motorized,allies,climate,traction) == routes)
                    # Enemy occupancy takes priority over ally transit,
                    # and surrounding water prevents a ground detour.
                    var sealed: Dictionary = rules.reachable(origin,4,map,enemy,"ground",motorized,allies,climate,traction)
                    assert(sealed == {origin:0})
                    assert(map == original and allies == [origin+Vector2i(dx,0)] and enemy == allies and empty.is_empty())
                    checked += 1
            for kind in ["empty","short_row","short_map","unknown_tile","nonstring_tile","outside_origin"]:
                var bad: Array = map.duplicate(true)
                var start: Vector2i = origin
                match kind:
                    "empty": bad.clear()
                    "short_row": bad[dims.y-1].pop_back()
                    "short_map": bad.pop_back()
                    "unknown_tile": bad[dims.y-1][dims.x-1] = "lava"
                    "nonstring_tile": bad[dims.y-1][dims.x-1] = 1
                    "outside_origin": start = origin-Vector2i(dx,0)
                var frozen: Array = bad.duplicate(true)
                assert(rules.reachable(start,4,bad,empty,"ground",true,allies).is_empty(),kind)
                assert(bad == frozen and map == original)
                invalid += 1
    assert(checked == 36 and invalid == 36)
    print("PASS consolidated road corridors: 36 exact route maps, 108 repeated queries, 36 enemy seals and 36 malformed denials")
