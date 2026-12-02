extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

func _initialize() -> void:
    var comparisons := 0
    var valid_moves := 0
    var reasons: Dictionary = {}
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var baseline: Array[int] = []
        var optimized: Array[int] = []
        for map_id in [0,1,2]:
            var terrain: Array = Scenarios.terrain(map_id,dims)
            for side in [0,1]:
                var x: int = 1 if side == 0 else dims.x-2
                var remote_x: int = dims.x-2 if side == 0 else 1
                for variant in range(8):
                    var units: Array = [
                        Roles.make_unit("A",side,Vector2i(x,2),"scout"),
                        Roles.make_unit("B",side,Vector2i(x,3),"scout"),
                        Roles.make_unit("C",side,Vector2i(x,4),"uav_recon"),
                        Roles.make_unit("X",1-side,Vector2i(remote_x,dims.y-2),"line")]
                    units[0]["vision"] = 2
                    units[1]["vision"] = 2
                    units[2]["vision"] = 3 if variant % 2 == 0 else 5
                    var state: Dictionary = Session.start(units,terrain,side,true)
                    if variant in [2,3,4,5,6,7]:
                        var memory: Array[Vector2i] = []
                        for y in range(dims.y):
                            for col in range(dims.x):
                                memory.append(Vector2i(col,y))
                        state["explored"][str(side)] = memory
                    if variant in [4,5]:
                        state["contacts"][str(side)] = {"X":Vector2i(remote_x,1)}
                    if variant == 6:
                        state["units"][0]["moved"] = true
                        state["units"][1]["moved"] = true
                    if variant == 7:
                        for unit in state["units"]:
                            if unit["faction"] == side:
                                unit["moved"] = true
                    assert(not Visibility.is_unit_visible(state,side,"X"))
                    var snapshot: Dictionary = state.duplicate(true)
                    var knowledge: Dictionary = Visibility.observed_state(state,side)
                    var friends: Array = []
                    var occupied: Array[Vector2i] = []
                    for unit in knowledge["units"]:
                        occupied.append(unit["pos"])
                        if unit["faction"] == side:
                            friends.append(unit)
                    var expected: Dictionary
                    var actual: Dictionary
                    var started: int = Time.get_ticks_usec()
                    if comparisons % 2 == 0:
                        expected = reference_recon(state,knowledge,friends,occupied)
                        baseline.append(Time.get_ticks_usec()-started)
                        started = Time.get_ticks_usec()
                        actual = AI._reconnoiter(state,knowledge,friends,occupied)
                        optimized.append(Time.get_ticks_usec()-started)
                    else:
                        actual = AI._reconnoiter(state,knowledge,friends,occupied)
                        optimized.append(Time.get_ticks_usec()-started)
                        started = Time.get_ticks_usec()
                        expected = reference_recon(state,knowledge,friends,occupied)
                        baseline.append(Time.get_ticks_usec()-started)
                    assert(actual == expected)
                    assert(state == snapshot)
                    if actual.get("valid",false):
                        valid_moves += 1
                        var reason: String = actual["reason"]
                        reasons[reason] = int(reasons.get(reason,0))+1
                        assert(Session.move(state,actual["unit_id"],actual["destination"])["state"] == actual["state"])
                    comparisons += 1
        baseline.sort()
        optimized.sort()
        assert(baseline.size() == 48 and optimized.size() == 48)
        print("P010_RECON_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":48,
            "baseline_median_us":(baseline[23]+baseline[24])/2.0,
            "optimized_median_us":(optimized[23]+optimized[24])/2.0,
            "baseline_p95_us":baseline[45],"optimized_p95_us":optimized[45]}))
    assert(comparisons == 144 and valid_moves > 0 and valid_moves < comparisons)
    for reason in ["scout","investigate","sweep"]:
        assert(reasons.has(reason))
    print("PASS P0-10 recon parity: %d exact comparisons, %d legal moves, %s" % [comparisons,valid_moves,str(reasons)])
    quit(0)

# Frozen recon search from 1697a7e27610e8a37bd04ae267b5eba02338f957.
static func reference_recon(state: Dictionary, knowledge: Dictionary, friends: Array, occupied: Array[Vector2i]) -> Dictionary:
    var idle := {"valid": false, "state": state.duplicate(true), "action": "none"}
    var faction := int(state.get("faction", -1))
    var visible: Dictionary = Visibility.visible_cells(state, faction)
    var explored: Dictionary = Visibility.explored_cells(state, faction)
    var best_score := 0
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var best_reason := "scout"
    # A remembered sighting is a search lead, NOT a live target or location
    # feed. Never consult the current hidden enemy position or HP.
    var sightings: Dictionary = Visibility.last_known_contacts(state, faction)
    for unit in friends:
        if bool(unit.get("moved", false)):
            continue
        var blocked: Array[Vector2i] = AI._blocked_for(knowledge, unit)
        var reachable: Dictionary = AI._reachable_for(knowledge, unit)
        var radius: int = clampi(int(unit.get("vision", Visibility.DEFAULT_VISION)), 1, Visibility.MAX_VISION)
        for y in range(Rules.map_size(knowledge["terrain"]).y):
            for x in range(Rules.map_size(knowledge["terrain"]).x):
                var cell := Vector2i(x, y)
                if cell == unit["pos"] or not reachable.has(cell) or not visible.has(cell):
                    continue
                var discovery := 0
                var sweep := 0
                for dy in range(maxi(0, cell.y - radius), mini(Rules.map_size(knowledge["terrain"]).y - 1, cell.y + radius) + 1):
                    for dx in range(maxi(0, cell.x - radius), mini(Rules.map_size(knowledge["terrain"]).x - 1, cell.x + radius) + 1):
                        var unveiled := Vector2i(dx, dy)
                        if absi(unveiled.x - cell.x) + absi(unveiled.y - cell.y) <= radius:
                            if not explored.has(unveiled):
                                discovery += 1
                            elif not visible.has(unveiled):
                                # No enemies, discovery or remembered lead?
                                # Sweep previously explored but currently unseen
                                # ground, rather than idle after scouts die.
                                sweep += 1
                var investigation := 0
                for enemy_id in sightings:
                    var last_seen: Vector2i = sightings[enemy_id]
                    var improvement: int = AI._distance(unit["pos"], last_seen) - AI._distance(cell, last_seen)
                    investigation = maxi(investigation, improvement)
                var score: int = discovery * 100 + investigation * 130 - int(reachable[cell])
                var reason := "investigate" if investigation * 130 >= discovery * 100 and investigation > 0 else "scout"
                if discovery > 0 or investigation > 0:
                    score += 100000 # True exploration/leads outrank patrol.
                elif sweep > 0:
                    score = sweep * 10 - int(reachable[cell])
                    reason = "sweep"
                else:
                    continue
                if score > best_score or (score == best_score and AI._prefer_cell(cell,best_cell,faction)):
                    best_score = score
                    best_id = str(unit["id"])
                    best_cell = cell
                    best_reason = reason
    if best_id.is_empty():
        return idle
    var moved: Dictionary = Session.move(state, best_id, best_cell)
    if not moved.get("valid", false):
        return idle
    moved["action"] = "move"
    moved["reason"] = best_reason
    moved["unit_id"] = best_id
    moved["destination"] = best_cell
    return moved

