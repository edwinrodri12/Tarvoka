extends SceneTree

const RouteRules=preload("res://scripts/core/Rules.gd")
const RouteDomains=preload("res://scripts/core/Domains.gd")
const RouteWeather=preload("res://scripts/core/Weather.gd")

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
    _check_occupancy_order(rules)
    _check_budget_frontier()
    _check_route_scale_and_copy()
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

# Consolidate the remaining historical occupancy-order contract (#466)
# and weather isolation (#314), without extra workflows or runtime code.
# No mountain in this fixture: the approved special one-step climb has
# budget-dependent costs and is tested separately.
func _check_occupancy_order(rules) -> void:
    var permutations := 0
    var duplicates := 0
    var budgets := 0
    var climates := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            var y: int = 0 if side == 0 else dims.y-1
            var advance := Vector2i.LEFT if side == 0 else Vector2i.RIGHT
            var inward := Vector2i.DOWN if side == 0 else Vector2i.UP
            var origin := Vector2i(2 if side == 0 else dims.x-3,y)
            var exit_cell: Vector2i = origin+advance+inward
            var map: Array = []
            for row_index in range(dims.y):
                var row: Array = []
                row.resize(dims.x)
                row.fill("road" if row_index == y else "plain")
                map.append(row)
            var frozen: Array = map.duplicate(true)
            var allies: Array[Vector2i] = [origin+advance,origin+2*advance]
            var blockers: Array[Vector2i] = [origin+inward,origin-advance,origin+2*advance+inward]
            for motorized in [false,true]:
                var traction: String = "wheeled" if motorized else "foot"
                var clear: Dictionary = rules.reachable(origin,5,map,blockers,"ground",motorized,allies,"clear",traction)
                for climate in ["clear","rain","snow"]:
                    var canonical: Dictionary = rules.reachable(origin,5,map,blockers,"ground",motorized,allies,climate,traction)
                    # The sole legal exit takes two orthogonal steps.
                    var exact: int = 2
                    if motorized:
                        exact = {"clear":2,"rain":3,"snow":4}[climate]
                    assert(canonical.get(exit_cell,-1) == exact)
                    for order in [[0,1,2],[0,2,1],[1,0,2],[1,2,0],[2,0,1],[2,1,0]]:
                        for reverse in [false,true]:
                            var enemy_order: Array[Vector2i] = [blockers[order[0]],blockers[order[1]],blockers[order[2]]]
                            var ally_order: Array[Vector2i] = allies.duplicate()
                            if reverse:
                                ally_order.reverse()
                            var enemies_before: Array = enemy_order.duplicate()
                            var allies_before: Array = ally_order.duplicate()
                            var actual: Dictionary = rules.reachable(origin,5,map,enemy_order,"ground",motorized,ally_order,climate,traction)
                            assert(actual == canonical and actual.keys() == canonical.keys())
                            assert(enemy_order == enemies_before and ally_order == allies_before and map == frozen)
                            permutations += 1
                    var repeated_allies: Array[Vector2i] = [allies[1],allies[0],allies[1]]
                    var repeated_blockers: Array[Vector2i] = [blockers[2],blockers[1],blockers[0],blockers[2]]
                    var duplicate_result: Dictionary = rules.reachable(origin,5,map,repeated_blockers,"ground",motorized,repeated_allies,climate,traction)
                    assert(duplicate_result == canonical)
                    assert(repeated_allies == [allies[1],allies[0],allies[1]])
                    assert(repeated_blockers == [blockers[2],blockers[1],blockers[0],blockers[2]])
                    duplicates += 1
                    var prior: Dictionary = {}
                    for budget in range(6):
                        var reachable: Dictionary = rules.reachable(origin,budget,map,blockers,"ground",motorized,allies,climate,traction)
                        for cell in prior:
                            assert(reachable.has(cell) and reachable[cell] == prior[cell])
                        for cell in reachable:
                            assert(rules.inside(cell,map) and cell not in allies and cell not in blockers)
                            assert(int(reachable[cell]) <= budget)
                        assert(reachable.has(exit_cell) == (budget >= exact))
                        prior = reachable
                        budgets += 1
                    assert(prior == canonical)
                    assert(rules.reachable(origin,5,map,blockers,"ground",motorized,allies,"clear",traction) == clear)
                    assert(map == frozen)
                    climates += 1
            assert(rules.reachable(origin,5,map,blockers,"ground",true,allies,"clear","invalid").is_empty())
    assert(permutations == 432 and duplicates == 36 and budgets == 216 and climates == 36)
    print("PASS movement occupancy order: 432 permutations, 36 duplicate lists, 216 budget maps, 36 climate isolations")

# Frozen pre-pruning traversal; use the same public cost rules, retain
# every frontier expansion and compare ordered results, not only costs.
func _reachable_reference(origin: Vector2i, points: int, terrain: Array, blocked: Array[Vector2i], domain: String = "ground", motorized: bool = false, transit_only: Array[Vector2i] = [], weather: String = "clear", traction: String = "foot") -> Dictionary:
    var distances := {}
    if not RouteRules.valid_terrain(terrain) or not RouteRules.inside(origin, terrain) or points < 0 or origin in blocked or not RouteDomains.valid_domain(domain):
        return distances
    if RouteRules.movement_cost_for(terrain[origin.y][origin.x], domain) < 0:
        return {}
    if not RouteWeather.valid(weather) or traction not in RouteWeather.TRACTIONS:
        return {}
    var road_bonus: bool = motorized and domain == RouteDomains.GROUND
    var scale: int = 2 if road_bonus else 1
    var budget: int = points * scale
    # The validated terrain and movement parameters are immutable for
    # this search. Preserve relaxation order and exact half-point costs.
    var bounds := Rect2i(Vector2i.ZERO,RouteRules.map_size(terrain))
    var blocked_set: Dictionary = {}
    for cell in blocked:
        blocked_set[cell] = true
    var transit_set: Dictionary = {}
    for cell in transit_only:
        transit_set[cell] = true
    var costs: Dictionary = {}
    for kind in RouteRules.TERRAIN_COST:
        costs[kind] = RouteRules.entry_cost_half(kind,domain,road_bonus,weather,traction)
    distances[origin] = 0
    var frontier: Array[Vector2i] = [origin]
    # Weighted relaxation: keeps the cheapest route on nonuniform roads.
    var cursor := 0
    while cursor < frontier.size():
        var current: Vector2i = frontier[cursor]
        cursor += 1
        for direction in RouteRules.DIRECTIONS:
            var next: Vector2i = current + direction
            if not bounds.has_point(next) or blocked_set.has(next):
                continue
            var kind: String = str(terrain[next.y][next.x])
            var half_cost: int = int(costs[kind])
            if half_cost < 0:
                continue
            var cost: int = half_cost if road_bonus else half_cost / 2
            # A slow unit can climb ONE adjacent mountain, using its whole
            # move allowance. No chain of mountain shortcuts is permitted.
            if domain == RouteDomains.GROUND and kind == "mountain" and current == origin and points > 0 and cost > budget:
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
        if cell != origin and transit_set.has(cell):
            continue
        legal_endpoints[cell] = ceili(float(distances[cell]) / 2.0) if road_bonus else int(distances[cell])
    return legal_endpoints

func _check_budget_frontier()->void:
    var checked:=0
    for size in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            var origin:=Vector2i(2 if side==0 else size.x-3,2 if side==0 else size.y-3)
            var advance:=Vector2i.RIGHT if side==0 else Vector2i.LEFT
            var inward:=Vector2i.DOWN if side==0 else Vector2i.UP
            for pattern in [0,1]:
                var map:Array=[]
                for y in range(size.y):
                    var row:Array=[]
                    for x in range(size.x):
                        var mx:int=x if side==0 else size.x-1-x
                        var my:int=y if side==0 else size.y-1-y
                        row.append(["plain","road","forest","mountain","water"][(mx*3+my*7+pattern)%5])
                    map.append(row)
                var blockers:Array[Vector2i]=[origin+inward,origin+advance*2+inward]
                var allies:Array[Vector2i]=[origin+advance,origin+advance*2]
                for spec in [["ground",false,"foot"],["ground",true,"wheeled"],["ground",true,"tracked"],["air",false,"air"],["naval",false,"naval"]]:
                    var domain:String=spec[0]
                    var motorized:bool=spec[1]
                    var traction:String=spec[2]
                    var fixture:Array=map.duplicate(true)
                    fixture[origin.y][origin.x]="water" if domain=="naval" else "plain"
                    var front:Vector2i=origin+advance
                    fixture[front.y][front.x]="water" if domain=="naval" else ("mountain" if pattern==0 else "road")
                    var frozen:Array=fixture.duplicate(true)
                    for climate in ["clear","rain","snow"]:
                        for budget in [0,1,2,4,8]:
                            var expected:Dictionary=_reachable_reference(origin,budget,fixture,blockers,domain,motorized,allies,climate,traction)
                            var actual:Dictionary=RouteRules.reachable(origin,budget,fixture,blockers,domain,motorized,allies,climate,traction)
                            assert(actual==expected and actual.keys()==expected.keys())
                            assert(actual.has(origin) and actual[origin]==0)
                            assert(fixture==frozen)
                            checked+=1
    assert(checked==900)
    print("PASS movement budget frontier: 900 ordered route maps, domains, climates, half points and exhausted budgets")

# Frozen immediate predecessor; only function name and helper qualifications changed.
func _reachable_scale_reference(origin: Vector2i, points: int, terrain: Array, blocked: Array[Vector2i], domain: String = "ground", motorized: bool = false, transit_only: Array[Vector2i] = [], weather: String = "clear", traction: String = "foot") -> Dictionary:
    var distances := {}
    if not RouteRules.valid_terrain(terrain) or not RouteRules.inside(origin, terrain) or points < 0 or origin in blocked or not RouteDomains.valid_domain(domain):
        return distances
    if RouteRules.movement_cost_for(terrain[origin.y][origin.x], domain) < 0:
        return {}
    if not RouteWeather.valid(weather) or traction not in RouteWeather.TRACTIONS:
        return {}
    var road_bonus: bool = motorized and domain == RouteDomains.GROUND
    var scale: int = 2 if road_bonus else 1
    var budget: int = points * scale
    # The validated terrain and movement parameters are immutable for
    # this search. Preserve relaxation order and exact half-point costs.
    var bounds := Rect2i(Vector2i.ZERO,RouteRules.map_size(terrain))
    var blocked_set: Dictionary = {}
    for cell in blocked:
        blocked_set[cell] = true
    var transit_set: Dictionary = {}
    for cell in transit_only:
        transit_set[cell] = true
    var costs: Dictionary = {}
    for kind in RouteRules.TERRAIN_COST:
        costs[kind] = RouteRules.entry_cost_half(kind,domain,road_bonus,weather,traction)
    distances[origin] = 0
    var frontier: Array[Vector2i] = [origin]
    # Weighted relaxation: keeps the cheapest route on nonuniform roads.
    var cursor := 0
    while cursor < frontier.size():
        var current: Vector2i = frontier[cursor]
        cursor += 1
        var current_cost:int=int(distances[current])
        # Every legal edge costs at least one internal point. An endpoint
        # with no budget left cannot improve any neighbor. If a cheaper
        # route later reaches it, relaxation queues it again normally.
        if current_cost>=budget:
            continue
        for direction in RouteRules.DIRECTIONS:
            var next: Vector2i = current + direction
            if not bounds.has_point(next) or blocked_set.has(next):
                continue
            var kind: String = str(terrain[next.y][next.x])
            var half_cost: int = int(costs[kind])
            if half_cost < 0:
                continue
            var cost: int = half_cost if road_bonus else half_cost / 2
            # A slow unit can climb ONE adjacent mountain, using its whole
            # move allowance. No chain of mountain shortcuts is permitted.
            if domain == RouteDomains.GROUND and kind == "mountain" and current == origin and points > 0 and cost > budget:
                cost = budget
            var total: int = current_cost + cost
            if total > budget or (distances.has(next) and int(distances[next]) <= total):
                continue
            distances[next] = total
            frontier.append(next)
    # Allies are traversable intermediate tiles but never valid destinations.
    # Filter only AFTER the path search so units can move through a friendly line.
    var legal_endpoints: Dictionary = {}
    for cell in distances:
        if cell != origin and transit_set.has(cell):
            continue
        legal_endpoints[cell] = ceili(float(distances[cell]) / 2.0) if road_bonus else int(distances[cell])
    return legal_endpoints

func _check_route_scale_and_copy()->void:
    var checked:=0
    var measured:=0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            var origin:=Vector2i(2 if side==0 else dims.x-3,2 if side==0 else dims.y-3)
            for spec in [["ground",false,"foot"],["ground",true,"wheeled"],["ground",true,"tracked"],["air",false,"air"],["naval",false,"naval"]]:
                var domain:String=spec[0]
                var motorized:bool=spec[1]
                var traction:String=spec[2]
                var map:Array=[]
                for y in range(dims.y):
                    var row:Array=[]
                    for x in range(dims.x):
                        if domain=="naval":
                            row.append("plain" if (x+y)%7==0 else "water")
                        else:
                            row.append(["plain","road","forest","mountain","water"][(x*3+y*7)%5])
                    map.append(row)
                map[origin.y][origin.x]="water" if domain=="naval" else "plain"
                var before:Array=map.duplicate(true)
                var advance:=Vector2i.RIGHT if side==0 else Vector2i.LEFT
                var blockers:Array[Vector2i]=[origin+Vector2i.DOWN*2,origin+advance*2]
                var empty:Array[Vector2i]=[]
                var allies:Array[Vector2i]=[origin+advance,origin+advance]
                for transit in [empty,allies]:
                    var transit_list:Array[Vector2i]=[]
                    transit_list.assign(transit)
                    var frozen_transit:Array[Vector2i]=transit_list.duplicate()
                    for weather in ["clear","rain","snow"]:
                        for budget in [0,1,4,8,16]:
                            var expected:Dictionary=_reachable_scale_reference(origin,budget,map,blockers,domain,motorized,transit_list,weather,traction)
                            var actual:Dictionary=RouteRules.reachable(origin,budget,map,blockers,domain,motorized,transit_list,weather,traction)
                            assert(actual==expected and actual.keys()==expected.keys())
                            for cost in actual.values():
                                assert(typeof(cost)==TYPE_INT)
                            actual.clear()
                            assert(RouteRules.reachable(origin,budget,map,blockers,domain,motorized,transit_list,weather,traction)==expected)
                            assert(map==before and transit_list==frozen_transit)
                            checked+=1
        for mode in ["foot","vehicle","air"]:
            var map:Array=[]
            for y in range(dims.y):
                var row:Array=[]
                for x in range(dims.x):
                    row.append(["plain","road","forest"][(x+y)%3])
                map.append(row)
            var origin:=Vector2i(dims.x/2,dims.y/2)
            var empty:Array[Vector2i]=[]
            var domain:String="air" if mode=="air" else "ground"
            var motorized:bool=mode=="vehicle"
            var traction:String="wheeled" if motorized else ("air" if mode=="air" else "foot")
            var budget:int=8 if dims.x==10 else 16
            var expected:Dictionary=_reachable_scale_reference(origin,budget,map,empty,domain,motorized,empty,"rain",traction)
            var before:Array=map.duplicate(true)
            var reference:Array[float]=[]
            var scaled:Array[float]=[]
            for sample in range(12):
                var ticks:=[0,0]
                for arm in ([0,1,1,0] if sample%2==0 else [1,0,0,1]):
                    var began:int=Time.get_ticks_usec()
                    var result:Dictionary=RouteRules.reachable(origin,budget,map,empty,domain,motorized,empty,"rain",traction) if arm==1 else _reachable_scale_reference(origin,budget,map,empty,domain,motorized,empty,"rain",traction)
                    ticks[arm]+=Time.get_ticks_usec()-began
                    assert(result==expected and result.keys()==expected.keys())
                reference.append(ticks[0]/2.0)
                scaled.append(ticks[1]/2.0)
                measured+=1
            reference.sort()
            scaled.sort()
            assert(map==before)
            print("ROUTE_SCALE_AB "+JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"mode":mode,"cells":expected.size(),
                "samples":12,"order":"ABBA/BAAB","reference_median_us":(reference[5]+reference[6])/2.0,
                "scaled_median_us":(scaled[5]+scaled[6])/2.0,"reference_p95_us":reference[11],"scaled_p95_us":scaled[11]}))
    assert(checked==900 and measured==108)
    print("PASS movement scaled costs: 900 exact ordered routes, integer costs, result isolation and 108 paired samples")
