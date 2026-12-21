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
    var legal := [0,0]
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var before_us: Array = [[],[]]
        var after_us: Array = [[],[]]
        for side in [0,1]:
            for fog in [false,true]:
                for climate in ["clear","rain","snow"]:
                    for variant in range(4):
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
                        var state: Dictionary = Session.start(army,terrain,side,fog,true,true,true,false,climate)
                        assert(state.has("control") and state.has("economy"))
                        if variant == 1:
                            for unit in state["units"]:
                                if int(unit["faction"]) == side:
                                    unit["moved"] = true
                        elif variant == 3:
                            state["units"][3]["fuel"] = 0
                        var knowledge: Dictionary = Observation.for_faction(state,side)
                        var immutable: Dictionary = state.duplicate(true)
                        var known: Dictionary = knowledge.duplicate(true)
                        var friends: Array = []
                        var occupied: Array[Vector2i] = []
                        for unit in knowledge["units"]:
                            occupied.append(unit["pos"])
                            if int(unit["faction"]) == side:
                                friends.append(unit)
                        for mode in range(2):
                            var expected: Dictionary
                            var actual: Dictionary
                            var started: int = Time.get_ticks_usec()
                            if comparisons % 4 < 2:
                                expected = reference_capture(state,knowledge,friends,occupied) if mode == 0 else reference_relay(state,knowledge,friends,occupied)
                                before_us[mode].append(Time.get_ticks_usec()-started)
                                started = Time.get_ticks_usec()
                                actual = AI._capture_urban_site(state,knowledge,friends,occupied) if mode == 0 else AI._advance_relay(state,knowledge,friends,occupied)
                                after_us[mode].append(Time.get_ticks_usec()-started)
                            else:
                                actual = AI._capture_urban_site(state,knowledge,friends,occupied) if mode == 0 else AI._advance_relay(state,knowledge,friends,occupied)
                                after_us[mode].append(Time.get_ticks_usec()-started)
                                started = Time.get_ticks_usec()
                                expected = reference_capture(state,knowledge,friends,occupied) if mode == 0 else reference_relay(state,knowledge,friends,occupied)
                                before_us[mode].append(Time.get_ticks_usec()-started)
                            assert(actual == expected,"Objective selector changed")
                            assert(state == immutable and knowledge == known)
                            if actual.get("valid",false):
                                legal[mode] += 1
                                var replay: Dictionary = Session.move(state,actual["unit_id"],actual["destination"])
                                assert(replay.get("valid",false) and replay["state"] == actual["state"])
                            if variant == 1:
                                assert(not actual.get("valid",false))
                            comparisons += 1
        for mode in range(2):
            assert(before_us[mode].size() == 48 and after_us[mode].size() == 48)
            before_us[mode].sort()
            after_us[mode].sort()
            print("P010_OBJECTIVE_ROUTE_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"selector":"urban" if mode == 0 else "relay",
                "samples":48,"baseline_median_us":(before_us[mode][23]+before_us[mode][24])/2.0,
                "optimized_median_us":(after_us[mode][23]+after_us[mode][24])/2.0,
                "baseline_p95_us":before_us[mode][45],"optimized_p95_us":after_us[mode][45]}))
    assert(comparisons == 288 and legal[0] > 0 and legal[1] > 0 and legal[0] < 144 and legal[1] < 144)
    print("PASS objective route parity: %d comparisons, %d urban and %d relay legal moves" % [comparisons,legal[0],legal[1]])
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
            var route: Dictionary = AI._route_to_relay(knowledge["terrain"],target,blockers,Weather.from_state(knowledge),Weather.traction(unit),Logistics.road_fast(unit),site.kind=="shipyard")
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
                if int(route[destination])==0:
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


