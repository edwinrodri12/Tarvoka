extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")

func _initialize() -> void:
    var comparisons := 0
    var moves := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var center := Vector2i(dims.x/2,dims.y/2)
        var before_us: Array[int] = []
        var after_us: Array[int] = []
        for side in [0,1]:
            var direction := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
            for fog in [false,true]:
                for weather in ["clear","rain","snow"]:
                    for variant in range(4):
                        var terrain: Array = []
                        for y in range(dims.y):
                            var row: Array = []
                            for x in range(dims.x):
                                row.append("water" if variant == 1 and x == center.x else "plain")
                            terrain.append(row)
                        var origin: Vector2i = center-direction*3
                        var target: Vector2i = center+direction*3
                        var army: Array = [Roles.make_unit("A",side,origin,"line"),
                            Roles.make_unit("B",side,origin+Vector2i.DOWN,"artillery"),
                            Roles.make_unit("O",side,target+Vector2i.DOWN*2,"scout"),
                            Roles.make_unit("X",1-side,target,"line")]
                        if variant == 2:
                            army[3] = Roles.make_unit("X",1-side,target,"fighter")
                        var state: Dictionary = Session.start(army,terrain,side,fog,false,false,false,false,weather)
                        state["units"][2]["acted"] = true
                        state["units"][2]["moved"] = true
                        if variant == 3:
                            state["units"][0]["moved"] = true
                            state["units"][1]["moved"] = true
                        var frozen: Dictionary = state.duplicate(true)
                        var knowledge: Dictionary = Observation.for_faction(state,side)
                        var original: Dictionary = knowledge.duplicate(true)
                        var friends: Array = []
                        var enemies: Array = []
                        for unit in knowledge["units"]:
                            if int(unit["faction"]) == side:
                                if not bool(unit.get("acted",true)):
                                    friends.append(unit)
                            else:
                                enemies.append(unit)
                        assert(not enemies.is_empty())
                        friends.sort_custom(func(a,b): return AI._unit_before(a,b))
                        enemies.sort_custom(func(a,b): return AI._unit_before(a,b))
                        var expected: Dictionary
                        var actual: Dictionary
                        var t: int = Time.get_ticks_usec()
                        if comparisons % 2 == 0:
                            expected = reference_approach(state,knowledge,friends,enemies)
                            before_us.append(Time.get_ticks_usec()-t)
                            t = Time.get_ticks_usec()
                            actual = AI._tactical_approach(state,knowledge,friends,enemies)
                            after_us.append(Time.get_ticks_usec()-t)
                        else:
                            actual = AI._tactical_approach(state,knowledge,friends,enemies)
                            after_us.append(Time.get_ticks_usec()-t)
                            t = Time.get_ticks_usec()
                            expected = reference_approach(state,knowledge,friends,enemies)
                            before_us.append(Time.get_ticks_usec()-t)
                        assert(actual == expected,"Approach result differs from frozen reference")
                        assert(state == frozen and knowledge == original)
                        if actual.get("valid",false):
                            moves += 1
                            assert(Session.move(state,actual["unit_id"],actual["destination"])["state"] == actual["state"])
                        if variant in [2,3]:
                            assert(not actual.get("valid",false))
                        comparisons += 1
        assert(before_us.size() == 48 and after_us.size() == 48)
        before_us.sort()
        after_us.sort()
        print("P010_APPROACH_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":48,
            "baseline_median_us":(before_us[23]+before_us[24])/2.0,
            "optimized_median_us":(after_us[23]+after_us[24])/2.0,
            "baseline_p95_us":before_us[45],"optimized_p95_us":after_us[45]}))
    assert(comparisons == 144 and moves > 0 and moves < comparisons)
    print("PASS P0-10 tactical approach parity: %d exact comparisons, %d legal moves" % [comparisons,moves])
    quit(0)

# Frozen full-grid selector from main fb2c9d15aca36b045b10fff986ea3880df9b0820.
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
        for y in range(Rules.map_size(knowledge["terrain"]).y):
            for x in range(Rules.map_size(knowledge["terrain"]).x):
                var cell := Vector2i(x, y)
                if cell == unit["pos"] or not reachable.has(cell) or (fog and not visible.has(cell)):
                    continue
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

