extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

func _initialize() -> void:
    call_deferred("_run")

func _unit(id: String,side: int,cell: Vector2i,attack: int,hp: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":cell,"attack":attack,"hp":hp,
        "defense":0,"cover":0,"vision":5,"move_points":3,"acted":false}

func _run() -> void:
    var comparisons := 0
    var successful := 0
    var candidate_reduction := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var baseline_us: Array[int] = []
        var optimized_us: Array[int] = []
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            for x in range(dims.x):
                row.append("plain")
            terrain.append(row)
        var center := Vector2i(dims.x/2,dims.y/2)
        for fog in [false,true]:
            for side in [0,1]:
                for weather in ["clear","rain","snow"]:
                    for variant in range(4):
                        var direction := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
                        var army: Array = [_unit("A",side,center-direction*2,8,10),
                            _unit("B",side,center+Vector2i.DOWN*2-direction,6,10),
                            _unit("X",1-side,center+direction,3,2),
                            _unit("Y",1-side,center+Vector2i.DOWN*2+direction,4,3)]
                        if variant == 1:
                            army[0]["attack_min_range"] = 2
                            army[0]["attack_range"] = 3
                        elif variant == 2:
                            army[0]["ammo"] = 0
                            army[1]["ammo"] = 0
                        elif variant == 3:
                            army[0] = Roles.make_unit("A",side,center-direction*2,"tank")
                            army[0]["attack"] = 9
                        var state: Dictionary = Session.start(army,terrain,side,fog,false,false,false,false,weather)
                        var snapshot: Dictionary = state.duplicate(true)
                        var knowledge: Dictionary = Visibility.observed_state(state,side)
                        var friends: Array = []
                        var enemies: Array = []
                        var occupied: Array[Vector2i] = []
                        for unit in knowledge["units"]:
                            occupied.append(unit["pos"])
                            if int(unit["faction"]) == side:
                                friends.append(unit)
                            else:
                                enemies.append(unit)
                        var visible: Dictionary = Visibility.visible_cells(state,side) if fog else {}
                        for ally in friends:
                            if not Turns.can_move(ally,side) or not Logistics.can_fire(ally):
                                continue
                            var eligible := 0
                            for cell in AI._reachable_for(knowledge,ally):
                                if cell != ally["pos"] and (not fog or visible.has(cell)):
                                    eligible += 1
                            candidate_reduction += (dims.x*dims.y-eligible)*enemies.size()
                        var expected: Dictionary
                        var actual: Dictionary
                        var started: int = Time.get_ticks_usec()
                        if comparisons % 2 == 0:
                            expected = reference_finish(state,knowledge,friends,enemies,occupied)
                            baseline_us.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            actual = AI._advance_finishing_hit(state,knowledge,friends,enemies,occupied)
                            optimized_us.append(Time.get_ticks_usec()-started)
                        else:
                            actual = AI._advance_finishing_hit(state,knowledge,friends,enemies,occupied)
                            optimized_us.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            expected = reference_finish(state,knowledge,friends,enemies,occupied)
                            baseline_us.append(Time.get_ticks_usec()-started)
                        assert(actual == expected,"Finishing-hit selection differs from frozen reference")
                        assert(state == snapshot)
                        if actual.get("valid",false):
                            successful += 1
                            assert(Session.move(state,actual["unit_id"],actual["destination"])["state"] == actual["state"])
                        comparisons += 1
        assert(baseline_us.size() == 48 and optimized_us.size() == 48)
        baseline_us.sort()
        optimized_us.sort()
        print("P010_FINISHING_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],
            "samples":48,"baseline_median_us":(baseline_us[23]+baseline_us[24])/2.0,
            "optimized_median_us":(optimized_us[23]+optimized_us[24])/2.0,
            "baseline_p95_us":baseline_us[45],"optimized_p95_us":optimized_us[45]}))
    assert(comparisons == 144 and successful > 0 and successful < comparisons)
    assert(candidate_reduction > 0)
    print("PASS P0-10 finishing setup parity: %d exact comparisons, %d valid moves, %d full-grid candidate slots avoided" % [comparisons,successful,candidate_reduction])
    quit(0)

# Frozen full-grid search from main b872800dc9c659e5cb58ab134535545bd18edc2b.
# Shared underlying route/combat rules remain authoritative.
static func reference_finish(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, occupied: Array[Vector2i]) -> Dictionary:
    var none := {"valid": false}
    if enemies.is_empty():
        return none
    var faction: int = int(state["faction"])
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state, faction) if fog else {}
    var best_score := -999999
    var best_cell := Vector2i(-1,-1)
    var best_order: Dictionary = {}
    for ally in friends:
        if not Turns.can_move(ally, faction):
            continue
        var blockers: Array[Vector2i] = AI._blocked_for(knowledge, ally)
        var reachable: Dictionary = AI._reachable_for(knowledge, ally)
        for enemy in enemies:
            if not Logistics.can_fire(ally):
                continue
            for y in range(Rules.map_size(knowledge["terrain"]).y):
                for x in range(Rules.map_size(knowledge["terrain"]).x):
                    var cell := Vector2i(x, y)
                    if cell == ally["pos"] or not reachable.has(cell) or (fog and not visible.has(cell)):
                        continue
                    var attacker: Dictionary = ally.duplicate(true)
                    attacker["pos"] = cell
                    if not Turns.in_attack_range(attacker, enemy):
                        continue
                    var simulated: Dictionary = BattleActions.public_preview_exchange(attacker,enemy,knowledge["terrain"],knowledge.get("economy",{}),knowledge["units"])
                    if not simulated.get("valid",false) or not simulated.get("defeated",false):
                        continue
                    var score: int = 100000 + int(enemy.get("attack", 0)) * 10 - int(reachable[cell])
                    if score < best_score or (score == best_score and not AI._prefer_cell(cell,best_cell,faction)):
                        continue
                    # State transition is authoritative; no simulated
                    # attack is applied, and no speculative discovery is
                    # returned to the caller or used on other candidates.
                    var proposed: Dictionary = Session.move(state, str(ally["id"]), cell)
                    if not proposed.get("valid", false):
                        continue
                    if fog and not Visibility.is_unit_visible(proposed["state"], faction, str(enemy["id"])):
                        continue
                    best_score = score
                    best_cell = cell
                    best_order = proposed
                    best_order["unit_id"] = str(ally["id"])
                    best_order["target_id"] = str(enemy["id"])
                    best_order["destination"] = cell
    if best_order.is_empty():
        return none
    best_order["action"] = "move"
    best_order["reason"] = "finish_setup"
    return best_order

