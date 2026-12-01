extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")

func _at(x: int,y: int,side: int,dims: Vector2i) -> Vector2i:
    return Vector2i(Scenarios.scale_x(x if side == 0 else 9-x,dims),Scenarios.scale_y(y,dims))

func _initialize() -> void:
    var comparisons := 0
    var legal := [0,0,0]
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var before_us: Array = [[],[],[]]
        var after_us: Array = [[],[],[]]
        for side in [0,1]:
            for fog in [false,true]:
                for climate in ["clear","rain","snow"]:
                    for variant in range(6):
                        var terrain: Array = []
                        for y in range(dims.y):
                            var row: Array = []
                            for x in range(dims.x):
                                row.append("road" if y == Scenarios.scale_y(3,dims) else "plain")
                            terrain.append(row)
                        var forest: Vector2i = _at(3,2,side,dims)
                        terrain[forest.y][forest.x] = "forest"
                        var obstacle: Vector2i = _at(4,4,side,dims)
                        terrain[obstacle.y][obstacle.x] = "water"
                        var army: Array = [
                            Roles.make_unit("A",side,_at(2,3,side,dims),"line"),
                            Roles.make_unit("B",side,_at(2,5,side,dims),"scout"),
                            Roles.make_unit("C",side,_at(1,4,side,dims),"assault"),
                            Roles.make_unit("D",side,_at(1,2,side,dims),"tank"),
                            Roles.make_unit("E",side,_at(2,6,side,dims),"ifv"),
                            Roles.make_unit("F",side,_at(1,6,side,dims),"apc"),
                            Roles.make_unit("X",1-side,_at(7,4,side,dims),"line"),
                            Roles.make_unit("Y",1-side,_at(7,6,side,dims),"tank")]
                        if variant == 2:
                            army[6]["pos"] = _at(3,4,side,dims)
                        elif variant == 3:
                            army[0]["pos"] = _at(3,4,side,dims)
                        if variant == 5:
                            var origin: Vector2i = army[0]["pos"]
                            for offset in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
                                var wall: Vector2i = origin+offset
                                terrain[wall.y][wall.x] = "water"
                        var state: Dictionary = Session.start(army,terrain,side,fog,true,true,true,false,climate)
                        assert(state.has("control") and state.has("economy"))
                        if variant == 1:
                            for unit in state["units"]:
                                if int(unit["faction"]) == side:
                                    unit["moved"] = true
                        elif variant == 3:
                            state["units"][3]["fuel"] = 0
                        if variant in [4,5]:
                            for unit in state["units"]:
                                if int(unit["faction"]) == side:
                                    unit["move_points"] = 1 if variant == 5 and unit["id"] == "A" else 0
                        var knowledge: Dictionary = Observation.for_faction(state,side)
                        var immutable: Dictionary = state.duplicate(true)
                        var known: Dictionary = knowledge.duplicate(true)
                        var friends: Array = []
                        var enemies: Array = []
                        var occupied: Array[Vector2i] = []
                        for unit in knowledge["units"]:
                            occupied.append(unit["pos"])
                            if int(unit["faction"]) == side:
                                friends.append(unit)
                            else:
                                enemies.append(unit)
                        for mode in range(3):
                            var expected: Dictionary
                            var actual: Dictionary
                            var started: int = Time.get_ticks_usec()
                            if comparisons % 4 < 2:
                                expected = _reference(mode,state,knowledge,friends,enemies,occupied)
                                before_us[mode].append(Time.get_ticks_usec()-started)
                                started = Time.get_ticks_usec()
                                actual = _candidate(mode,state,knowledge,friends,enemies,occupied)
                                after_us[mode].append(Time.get_ticks_usec()-started)
                            else:
                                actual = _candidate(mode,state,knowledge,friends,enemies,occupied)
                                after_us[mode].append(Time.get_ticks_usec()-started)
                                started = Time.get_ticks_usec()
                                expected = _reference(mode,state,knowledge,friends,enemies,occupied)
                                before_us[mode].append(Time.get_ticks_usec()-started)
                            assert(actual == expected,"Objective selector changed")
                            assert(state == immutable and knowledge == known)
                            if actual.get("valid",false):
                                legal[mode] += 1
                                var replay: Dictionary = Session.move(state,actual["unit_id"],actual["destination"])
                                assert(replay.get("valid",false) and replay["state"] == actual["state"])
                            if variant in [1,4,5]:
                                assert(not actual.get("valid",false))
                            comparisons += 1
        for mode in range(3):
            assert(before_us[mode].size() == 72 and after_us[mode].size() == 72)
            before_us[mode].sort()
            after_us[mode].sort()
            print("P010_OBJECTIVE_FRONTIER_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"selector":["urban","relay","approach"][mode],
                "samples":72,"baseline_median_us":(before_us[mode][35]+before_us[mode][36])/2.0,
                "optimized_median_us":(after_us[mode][35]+after_us[mode][36])/2.0,
                "baseline_p95_us":before_us[mode][68],"optimized_p95_us":after_us[mode][68]}))
    assert(comparisons == 648 and legal[0] > 0 and legal[1] > 0 and legal[2] > 0)
    _cache_contract()
    print("PASS objective frontier parity: %d comparisons, %d urban, %d relay, %d approach legal moves" % [comparisons,legal[0],legal[1],legal[2]])
    quit(0)

# Frozen selectors from exact main 3f535daea7bec8b70f057af5c121dc4551105f3f.
static func reference_capture(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i]) -> Dictionary:
    var idle := {"valid":false}
    if not knowledge.has("economy") or not knowledge.get("economy") is Dictionary:
        return idle
    var faction: int = int(state.get("faction",-1))
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state,faction) if fog else {}
    var explored: Dictionary = Visibility.explored_cells(state,faction) if fog else {}
    var best_score := -99999999
    var best_id := ""
    var best_cell := Vector2i(-1,-1)
    var best_kind := ""
    for unit in friends:
        if not Economy.can_capture(unit) or not Turns.can_move(unit,faction):
            continue
        var blockers: Array[Vector2i] = AI._blocked_for(knowledge, unit)
        # A unit already securing an installation must stay until end-turn
        # rather than abandoning the city immediately before capture.
        var already_holding := false
        for owned_site in knowledge["economy"]["sites"]:
            if owned_site["pos"] == unit["pos"] and int(owned_site.get("owner",-1)) != faction:
                already_holding = true
                break
        if already_holding:
            continue
        var reachable: Dictionary = AI._reachable_for(knowledge, unit)
        for site in knowledge["economy"]["sites"]:
            if int(site.get("owner",-1)) == faction:
                continue
            var target: Vector2i = site["pos"]
            # Neither the player's board nor the AI knows unexplored
            # installations under fog. Explored but unseen = valid lead.
            if fog and not explored.has(target):
                continue
            if target in blockers:
                continue
            var route: Dictionary = AI._route_to_relay(knowledge["terrain"],target,blockers,Weather.from_state(knowledge),Weather.traction(unit),Logistics.road_fast(unit))
            var current_cost: int = int(route.get(unit["pos"],999999))
            if current_cost == 0 or current_cost >= 999999:
                continue
            for cell in reachable:
                var destination: Vector2i = cell
                if destination == unit["pos"] or (fog and not visible.has(destination)):
                    continue
                if not route.has(destination) or int(route[destination]) >= current_cost:
                    continue
                var score: int = 100000 - int(route[destination])*100 - int(reachable[destination])*3
                score += 15000 if site["kind"] == "city" else 10000
                if destination == target:
                    score += 50000
                if score > best_score or (score == best_score and AI._prefer_cell(destination,best_cell,faction)):
                    best_score = score
                    best_id = str(unit["id"])
                    best_cell = destination
                    best_kind = str(site["kind"])
    if best_id.is_empty():
        return idle
    var order: Dictionary = Session.move(state,best_id,best_cell)
    if not order.get("valid",false):
        return idle
    order["action"] = "move"
    order["reason"] = "capture_city" if best_kind == "city" else "capture_factory"
    order["unit_id"] = best_id
    order["destination"] = best_cell
    return order


static func reference_relay(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i]) -> Dictionary:
    var idle := {"valid": false}
    if not knowledge.get("control") is Dictionary:
        return idle
    var faction: int = int(state["faction"])
    var visible: Dictionary = Visibility.visible_cells(state, faction) if Visibility.enabled(state) else {}
    var best_score := -999999
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    for unit in friends:
        if bool(unit.get("moved", false)) or Domains.domain(unit) != Domains.GROUND:
            continue
        var blocked: Array[Vector2i] = AI._blocked_for(knowledge, unit)
        var reachable: Dictionary = AI._reachable_for(knowledge, unit)
        for relay in knowledge["control"]["nodes"]:
            if int(relay["owner"]) == faction:
                continue
            var target: Vector2i = relay["pos"]
            if target in blocked:
                continue # No teleporting onto an occupied relay.
            var route: Dictionary = AI._route_to_relay(knowledge["terrain"], target, blocked,Weather.from_state(knowledge),Weather.traction(unit),Logistics.road_fast(unit))
            var current_cost: int = int(route.get(unit["pos"], 999999))
            if current_cost >= 999999 or current_cost == 0:
                continue
            for destination in reachable:
                var cell: Vector2i = destination
                if cell == unit["pos"] or (Visibility.enabled(state) and not visible.has(cell)):
                    continue
                if not route.has(cell) or int(route[cell]) >= current_cost:
                    continue
                var score: int = 100000 - int(route[cell]) * 110 - int(reachable[cell]) * 3
                if cell == target:
                    score += 50000
                if score > best_score or (score == best_score and AI._prefer_cell(cell,best_cell,faction)):
                    best_score = score
                    best_id = str(unit["id"])
                    best_cell = cell
    if best_id.is_empty():
        return idle
    var order: Dictionary = Session.move(state, best_id, best_cell)
    if not order.get("valid", false):
        return idle
    order["action"] = "move"
    order["reason"] = "relay"
    order["unit_id"] = best_id
    order["destination"] = best_cell
    return order



func _reference(mode: int,state: Dictionary,knowledge: Dictionary,friends: Array,enemies: Array,occupied: Array[Vector2i]) -> Dictionary:
    if mode == 0:
        return reference_capture(state,knowledge,friends,occupied)
    if mode == 1:
        return reference_relay(state,knowledge,friends,occupied)
    return reference_approach(state,knowledge,friends,enemies)

func _candidate(mode: int,state: Dictionary,knowledge: Dictionary,friends: Array,enemies: Array,occupied: Array[Vector2i]) -> Dictionary:
    if mode == 0:
        return AI._capture_urban_site(state,knowledge,friends,occupied)
    if mode == 1:
        return AI._advance_relay(state,knowledge,friends,occupied)
    return AI._tactical_approach(state,knowledge,friends,enemies)

func _cache_contract() -> void:
    var terrain: Array = []
    for y in range(30):
        var row: Array = []
        for x in range(40):
            row.append("road" if y == 10 else "plain")
        terrain.append(row)
    var cache: Dictionary = {}
    var blocked: Array[Vector2i] = []
    var memory_before: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
    for x in range(2,22):
        var target := Vector2i(x,10)
        var expected: Dictionary = AI._route_to_relay(terrain,target,blocked,"clear","foot",false)
        var actual: Dictionary = AI._cached_objective_route(cache,terrain,target,blocked,"clear","foot",false)
        assert(actual == expected and cache.size() == mini(x-1,16))
    assert(cache.size() == 16)
    var retained: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
    cache.clear()
    var released: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
    var key_cache: Dictionary = {}
    var target := Vector2i(10,10)
    for weather in ["clear","rain","snow"]:
        for chassis in ["foot","tracked","wheeled"]:
            for motorized in [false,true]:
                var expected: Dictionary = AI._route_to_relay(terrain,target,blocked,weather,chassis,motorized)
                assert(AI._cached_objective_route(key_cache,terrain,target,blocked,weather,chassis,motorized) == expected)
    var obstacle: Array[Vector2i] = [Vector2i(9,10)]
    assert(AI._cached_objective_route(key_cache,terrain,target,obstacle,"clear","foot",false) == AI._route_to_relay(terrain,target,obstacle,"clear","foot",false))
    print("OBJECTIVE_CACHE_MEMORY " + JSON.stringify({"entries":16,"before_bytes":memory_before,"retained_bytes":retained,"after_clear_bytes":released}))
    print("PASS objective cache contract: 16-entry bound, route-key separation, exact fields")

# Frozen approach selector from exact parent 0df9ce8c5319d485893d2be4f51e7a35b3e72ee7.
static func reference_approach(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array) -> Dictionary:
    var idle := {"valid":false}
    var faction: int = int(state["faction"])
    # Pick the destination that meaningfully reduces route cost toward a
    # firing cell within this specific unit's attack range. Reverse Dijkstra
    # accounts for water and terrain
    # costs, unlike Manhattan pursuit that runs into impassable walls.
    # A remembered tile is usable for routing, but Session.move requires
    # its endpoint to be in current sight. Do not score impossible orders.
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state,faction) if fog else {}
    var best_score := -99999999
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    for unit in friends:
        if bool(unit.get("moved", false)):
            continue
        # Keep established support/recon movement: an unarmed observer is
        # allowed to approach the front to reveal it. Armed units, however,
        # should never chase an incompatible combat domain.
        var targets: Array = []
        if Domains.targets(unit).is_empty():
            targets = enemies
        else:
            for enemy in enemies:
                if Domains.can_attack(unit,enemy):
                    targets.append(enemy)
        if targets.is_empty():
            continue
        var blocked: Array[Vector2i] = AI._blocked_for(knowledge, unit)
        var reachable: Dictionary = AI._reachable_for(knowledge, unit)
        var route: Dictionary = AI._approach_costs(knowledge["terrain"], targets, blocked, unit, Weather.from_state(knowledge))
        var from_route := int(route.get(unit["pos"], 999999))
        var from_direct := AI._closest_enemy_distance(unit["pos"], targets)
        # Preserve exact row-major scoring and ties, without scanning every
        # map tile for a unit that can reach only a small local area.
        var candidates: Array[Vector2i] = []
        for destination in reachable:
            var cell: Vector2i = destination
            if cell != unit["pos"] and (not fog or visible.has(cell)):
                candidates.append(cell)
        candidates.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
            return left.y < right.y or (left.y == right.y and left.x < right.x))
        for cell in candidates:
            var travel := int(reachable[cell])
            var score := -99999999
            if from_route < 999999 and route.has(cell):
                var remaining := int(route[cell])
                if remaining >= from_route:
                    continue
                score = 100000 - remaining * 100 - travel
            elif from_route >= 999999:
                # Fallback for disconnected battles. Approach the blockade,
                # then hold instead of oscillating endlessly behind the wall.
                var direct := AI._closest_enemy_distance(cell, targets)
                if direct >= from_direct:
                    continue
                score = 0 - direct * 100 - travel
            if score > best_score or (score == best_score and AI._prefer_cell(cell,best_cell,faction)):
                best_score = score
                best_id = str(unit["id"])
                best_cell = cell
    if not best_id.is_empty():
        var moved: Dictionary = Session.move(state, best_id, best_cell)
        if moved.get("valid", false):
            moved["action"] = "move"
            moved["unit_id"] = best_id
            moved["destination"] = best_cell
            return moved
    return idle

