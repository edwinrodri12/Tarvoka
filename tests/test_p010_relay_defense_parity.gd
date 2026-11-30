extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")

func _initialize() -> void:
    var comparisons := 0
    var moves := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var baseline: Array[int] = []
        var optimized: Array[int] = []
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            for x in range(dims.x):
                row.append("plain")
            terrain.append(row)
        for side in [0,1]:
            var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
            var x: int = Scenarios.scale_x(4 if side == 0 else 5,dims)
            var upper := Vector2i(x,Scenarios.scale_y(2,dims))
            var lower := Vector2i(x,Scenarios.scale_y(5,dims))
            for fog in [false,true]:
                for weather in ["clear","rain","snow"]:
                    for variant in range(4):
                        var army: Array = [
                            Roles.make_unit("A",side,upper-forward,"line"),
                            Roles.make_unit("B",side,lower-forward,"scout"),
                            Roles.make_unit("X",1-side,upper+forward*2,"tank"),
                            Roles.make_unit("Y",1-side,lower+forward*2,"tank")]
                        if variant == 3:
                            army[0]["pos"] = upper
                        var state: Dictionary = Session.start(army,terrain,side,fog,true,true,true,false,weather)
                        assert(state.has("control"))
                        for node in state["control"]["nodes"]:
                            if node["pos"] in [upper,lower]:
                                node["owner"] = side
                        if variant == 1:
                            state["units"][0]["moved"] = true
                            state["units"][1]["moved"] = true
                        elif variant == 2:
                            state["units"][2]["fuel"] = 0
                            state["units"][3]["fuel"] = 0
                        var immutable: Dictionary = state.duplicate(true)
                        var knowledge: Dictionary = Observation.for_faction(state,side)
                        var known_before: Dictionary = knowledge.duplicate(true)
                        var friends: Array = []
                        var enemies: Array = []
                        var occupied: Array[Vector2i] = []
                        for unit in knowledge["units"]:
                            occupied.append(unit["pos"])
                            if int(unit["faction"]) == side:
                                friends.append(unit)
                            else:
                                enemies.append(unit)
                        var expected: Dictionary
                        var actual: Dictionary
                        var started: int = Time.get_ticks_usec()
                        if comparisons % 2 == 0:
                            expected = reference_defend(state,knowledge,friends,enemies,occupied)
                            baseline.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            actual = AI._defend_relay(state,knowledge,friends,enemies,occupied)
                            optimized.append(Time.get_ticks_usec()-started)
                        else:
                            actual = AI._defend_relay(state,knowledge,friends,enemies,occupied)
                            optimized.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            expected = reference_defend(state,knowledge,friends,enemies,occupied)
                            baseline.append(Time.get_ticks_usec()-started)
                        assert(actual == expected)
                        assert(state == immutable and knowledge == known_before)
                        if actual.get("valid",false):
                            moves += 1
                            assert(actual["destination"] in [upper,lower])
                            assert(Session.move(state,actual["unit_id"],actual["destination"])["state"] == actual["state"])
                        if variant == 1:
                            assert(not actual.get("valid",false))
                        comparisons += 1
        assert(baseline.size() == 48 and optimized.size() == 48)
        baseline.sort()
        optimized.sort()
        print("P010_DEFENSE_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":48,
            "baseline_median_us":(baseline[23]+baseline[24])/2.0,
            "optimized_median_us":(optimized[23]+optimized[24])/2.0,
            "baseline_p95_us":baseline[45],"optimized_p95_us":optimized[45]}))
    assert(comparisons == 144 and moves > 0 and moves < comparisons)
    print("PASS P0-10 relay defense parity: %d exact comparisons, %d legal orders" % [comparisons,moves])
    quit(0)

# Frozen reference from main 80e28593b33af1fa64ba36f85538eace691cba62.
static func reference_defend(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, occupied: Array[Vector2i]) -> Dictionary:
    var idle := {"valid": false}
    if not knowledge.get("control") is Dictionary or enemies.is_empty():
        return idle
    var faction: int = int(state["faction"])
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state, faction) if fog else {}
    var best_id := ""
    var best_cell := Vector2i(-1, -1)
    var best_score := -999999
    for relay in knowledge["control"]["nodes"]:
        if int(relay.get("owner", -1)) != faction:
            continue
        var cell: Vector2i = relay["pos"]
        if AI._ground_occupied(knowledge, cell) or (fog and not visible.has(cell)):
            continue
        var threatened := false
        for enemy in enemies:
            if Domains.domain(enemy) != Domains.GROUND:
                continue
            # Assume a visible hostile platform can use its public movement
            # allowance, not its private remaining fuel. No new action is made.
            var threat: Dictionary = enemy.duplicate(true)
            threat.erase("fuel")
            var approach: Dictionary = AI._reachable_for(knowledge, threat)
            if approach.has(cell):
                threatened = true
                break
        if not threatened:
            continue
        for ally in friends:
            if bool(ally.get("moved", false)) or Domains.domain(ally) != Domains.GROUND:
                continue
            # Do not desert a different relay to protect this one.
            var guard_needed_elsewhere := false
            for other in knowledge["control"]["nodes"]:
                if other["pos"] == ally["pos"] and int(other.get("owner", -1)) == faction:
                    guard_needed_elsewhere = true
                    break
            if guard_needed_elsewhere:
                continue
            var own_blockers: Array[Vector2i] = AI._blocked_for(knowledge, ally)
            var reachable: Dictionary = AI._reachable_for(knowledge, ally)
            if not reachable.has(cell) or cell == ally["pos"]:
                continue
            var score: int = 10000 - int(reachable[cell]) * 100 + int(ally.get("hp", 0))
            if score > best_score or (score == best_score and AI._prefer_cell(cell,best_cell,faction)):
                best_score = score
                best_id = str(ally["id"])
                best_cell = cell
    if best_id.is_empty():
        return idle
    var moved: Dictionary = Session.move(state, best_id, best_cell)
    if not moved.get("valid", false):
        return idle
    moved["action"] = "move"
    moved["reason"] = "defend_relay"
    moved["unit_id"] = best_id
    moved["destination"] = best_cell
    return moved

