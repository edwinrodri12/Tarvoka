extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

func _initialize() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)

    # The alphabetically first attack is not a kill, but the second is.
    var units := [
        {"id":"A","faction":0,"hp":10,"pos":Vector2i(1,1),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"B","faction":0,"hp":10,"pos":Vector2i(1,5),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"X","faction":1,"hp":8,"pos":Vector2i(2,1),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false},
        {"id":"Y","faction":1,"hp":3,"pos":Vector2i(2,5),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    var state: Dictionary = Session.start(units, terrain)
    var untouched: Dictionary = state.duplicate(true)
    var targeted: Dictionary = AI.step(state)
    assert(targeted["valid"] and targeted["action"] == "attack")
    assert(int(targeted["state"]["units"][3]["hp"]) == 0)
    assert(int(targeted["state"]["units"][2]["hp"]) == 8)
    assert(state == untouched) # Pure function, no mutation.

    # An enemy is beyond an impassable wall except for a pass at y=6.
    # Correct movement first turns toward the opening (away from enemy
    # in straight-line distance); it cannot charge through the wall.
    var pass_map: Array = terrain.duplicate(true)
    for y in range(8):
        if y != 6:
            pass_map[y][4] = "water"
    units = [
        {"id":"A","faction":0,"hp":10,"pos":Vector2i(3,1),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false},
        {"id":"X","faction":1,"hp":10,"pos":Vector2i(7,1),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    state = Session.start(units, pass_map)
    var routed: Dictionary = AI.step(state)
    assert(routed["valid"] and routed["action"] == "move")
    assert(routed["destination"].x <= 3)
    assert(routed["destination"].y > 1)
    assert(pass_map[routed["destination"].y][routed["destination"].x] != "water")

    # A sealed wall: approach while making actual progress, then stop;
    # don't oscillate or attempt an illegal shortcut into water.
    var sealed: Array = terrain.duplicate(true)
    for y in range(8):
        sealed[y][5] = "water"
    units[0]["pos"] = Vector2i(1,1)
    state = Session.start(units, sealed)
    var advancing: Dictionary = AI.step(state)
    assert(advancing["valid"] and advancing["action"] == "move")
    assert(advancing["destination"] == Vector2i(4,1))
    var blocked_units: Array = units.duplicate(true)
    blocked_units[0]["pos"] = Vector2i(4,1)
    state = Session.start(blocked_units, sealed)
    var blocked: Dictionary = AI.step(state)
    assert(not blocked["valid"] and blocked["action"] == "none")

    # Under fog an explored route may contain remembered endpoints that
    # are no longer visible. Since F1 the authority accepts such an order
    # from public knowledge (FogMovement), but the AI keeps its narrower
    # visible-endpoint subset and takes the shorter visible advance.
    # A second friendly observer sees the enemy, but has already acted and
    # cannot take the order itself.
    for side in [0,1]:
        var forward: int = 1 if side == 0 else -1
        var start := Vector2i(1,3) if side == 0 else Vector2i(8,3)
        var enemy_pos := Vector2i(7,3) if side == 0 else Vector2i(2,3)
        var observer_pos: Vector2i = enemy_pos+Vector2i(forward,0)
        var army: Array = [
            {"id":"M","faction":side,"hp":10,"pos":start,"move_points":5,"attack":1,"defense":0,"cover":0,"vision":1,"acted":false},
            {"id":"O","faction":side,"hp":10,"pos":observer_pos,"move_points":1,"attack":1,"defense":0,"cover":0,"vision":1,"acted":false},
            {"id":"T","faction":1-side,"hp":10,"pos":enemy_pos,"move_points":3,"attack":1,"defense":0,"cover":0,"vision":1,"acted":false}
        ]
        var observed: Dictionary = Session.start(army,terrain,side,true)
        observed["units"][1]["acted"] = true
        observed["units"][1]["moved"] = true
        var memory: Array[Vector2i] = []
        for y in range(8):
            for x in range(10):
                memory.append(Vector2i(x,y))
        observed["explored"][str(side)] = memory
        var hidden_end: Vector2i = enemy_pos-Vector2i(forward,0)
        var legal_end: Vector2i = start+Vector2i(forward,0)
        assert(Visibility.is_unit_visible(observed,side,"T"))
        assert(not Visibility.visible_cells(observed,side).has(hidden_end))
        assert(Visibility.explored_cells(observed,side).has(hidden_end))
        assert(Session.move(observed,"M",hidden_end)["valid"])
        assert(Session.move(observed,"M",legal_end)["valid"])
        var before: Dictionary = observed.duplicate(true)
        var advance: Dictionary = AI.step(observed)
        assert(advance.get("valid",false) and advance["action"] == "move")
        assert(advance["unit_id"] == "M" and advance["destination"] == legal_end)
        assert(advance["state"] == Session.move(observed,"M",legal_end)["state"])
        assert(observed == before)

    # A nearby aircraft must not lure a ground-only attacker away from
    # the reachable frontier toward a ground target beyond a sealed wall.
    # When all targets are incompatible, do not order futile pursuit.
    for side in [0,1]:
        var forward: int = 1 if side == 0 else -1
        var origin := Vector2i(3,3) if side == 0 else Vector2i(6,3)
        var barrier: Array = terrain.duplicate(true)
        var wall_x: int = 5 if side == 0 else 4
        for y in range(8):
            barrier[y][wall_x] = "water"
        var mixed: Array = [
            {"id":"G","faction":side,"hp":10,"pos":origin,"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false},
            Roles.make_unit("F",1-side,origin-Vector2i(forward,0),"fighter"),
            {"id":"T","faction":1-side,"hp":10,"pos":Vector2i(8,3) if side == 0 else Vector2i(1,3),"move_points":3,"attack":3,"defense":0,"cover":0,"acted":false}
        ]
        var situation: Dictionary = Session.start(mixed,barrier,side,false)
        var original: Dictionary = situation.duplicate(true)
        var pursuit: Dictionary = AI.step(situation)
        var frontier: Vector2i = origin+Vector2i(forward,0)
        assert(pursuit.get("valid",false) and pursuit["action"] == "move")
        assert(pursuit["unit_id"] == "G" and pursuit["destination"] == frontier)
        assert(pursuit["state"] == Session.move(situation,"G",frontier)["state"])
        assert(situation == original)
        mixed.remove_at(2)
        var incompatible: Dictionary = Session.start(mixed,barrier,side,false)
        assert(not AI.step(incompatible)["valid"])

    # Reconnaissance remains purposeful even though its aircraft has no
    # attack domains. Keep the established front-observation movement.
    for side in [0,1]:
        var start := Vector2i(1,3) if side == 0 else Vector2i(8,3)
        var goal := Vector2i(8,3) if side == 0 else Vector2i(1,3)
        var recon: Array = [Roles.make_unit("R",side,start,"uav_recon"),
            Roles.make_unit("T",1-side,goal,"line")]
        var mission: Dictionary = Session.start(recon,terrain,side,false)
        var advance: Dictionary = AI.step(mission)
        assert(advance.get("valid",false) and advance["action"] == "move")
        assert(advance["unit_id"] == "R")
        assert(absi(advance["destination"].x-goal.x) < absi(start.x-goal.x))
        assert(advance["state"] == Session.move(mission,"R",advance["destination"])["state"])

    # Expendable platforms rank nonlethal strikes by actual damage, not
    # bare stats. The more threatening covered target would be preferred
    # by the old estimate even though the unprotected target takes more.
    for side in [0,1]:
        for fog in [false,true]:
            var origin := Vector2i(4,3) if side == 0 else Vector2i(5,3)
            var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
            var cover_cell: Vector2i = origin+forward
            var open_cell: Vector2i = origin-forward
            var battlefield: Array = terrain.duplicate(true)
            battlefield[cover_cell.y][cover_cell.x] = "mountain"
            var drones: Array = [Roles.make_unit("D",side,origin,"fpv"),
                Roles.make_unit("C",1-side,cover_cell,"line"),
                Roles.make_unit("P",1-side,open_cell,"line"),
                Roles.make_unit("A",side,Vector2i(1,6) if side == 0 else Vector2i(8,6),"line")]
            drones[1]["attack"] = 6
            drones[2]["attack"] = 5
            var mission: Dictionary = Session.start(drones,battlefield,side,fog)
            mission["units"][3]["acted"] = true
            var frozen: Dictionary = mission.duplicate(true)
            var covered: Dictionary = Session.attack(mission,"D","C")
            var exposed: Dictionary = Session.attack(mission,"D","P")
            assert(covered.get("valid",false) and exposed.get("valid",false))
            assert(covered["damage"] < exposed["damage"])
            assert(covered["state"]["units"][1]["hp"] > 0 and exposed["state"]["units"][2]["hp"] > 0)
            var strike: Dictionary = AI.step(mission)
            assert(strike.get("valid",false) and strike["action"] == "attack")
            assert(strike["attacker_id"] == "D" and strike["defender_id"] == "P")
            assert(strike["state"] == exposed["state"])
            assert(strike["state"]["units"][0]["hp"] == 0)
            assert(mission == frozen)

    # A legal strike may deal zero damage due to elevation, or because a
    # customized expendable platform has zero attack. The AI must not waste
    # its action (or the one-use unit) when another useful order is available.
    for side in [0,1]:
        for fog in [false,true]:
            for expendable in [false,true]:
                var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
                var origin := Vector2i(3,3) if side == 0 else Vector2i(6,3)
                var target: Vector2i = origin+forward
                var support: Vector2i = origin-forward*2
                var battlefield: Array = terrain.duplicate(true)
                battlefield[target.y][target.x] = "mountain"
                var attacker: Dictionary = {"id":"A","faction":side,"hp":10,"pos":origin,
                    "move_points":1,"attack":1,"defense":0,"cover":0,"vision":3,"acted":false}
                if expendable:
                    attacker = Roles.make_unit("A",side,origin,"fpv")
                    attacker["attack"] = 0
                var army: Array = [attacker,
                    {"id":"B","faction":side,"hp":10,"pos":support,"move_points":1,"attack":5,
                        "defense":0,"cover":0,"vision":3,"acted":false},
                    {"id":"X","faction":1-side,"hp":10,"pos":target,"move_points":1,"attack":0,
                        "defense":0,"cover":0,"vision":3,"acted":false}]
                var mission: Dictionary = Session.start(army,battlefield,side,fog)
                var frozen: Dictionary = mission.duplicate(true)
                var useless: Dictionary = Session.attack(mission,"A","X")
                assert(useless.get("valid",false) and int(useless["damage"]) == 0)
                if expendable:
                    assert(int(useless["state"]["units"][0]["hp"]) == 0)
                var useful: Dictionary = AI.step(mission)
                assert(useful.get("valid",false) and useful["action"] == "move")
                assert(useful["unit_id"] == "B")
                assert(useful["state"] == Session.move(mission,"B",useful["destination"])["state"])
                assert(int(useful["state"]["units"][0]["hp"]) == int(frozen["units"][0]["hp"]))
                assert(mission == frozen)

                # A real strike remains preferred over this support move.
                army[0]["attack"] = 3
                var armed: Dictionary = Session.start(army,battlefield,side,fog)
                var strike: Dictionary = AI.step(armed)
                assert(strike.get("valid",false) and strike["action"] == "attack")
                assert(strike["attacker_id"] == "A" and strike["defender_id"] == "X")
                assert(int(strike["damage"]) > 0)
                assert(strike["state"] == Session.attack(armed,"A","X")["state"])

    # Relay ownership is awarded at end-turn, not on movement. A ground
    # unit already on a neutral or hostile node must not abandon it for
    # another objective; already-owned nodes remain available to maneuver.
    for side in [0,1]:
        for fog in [false,true]:
            var node := Vector2i(4,2) if side == 0 else Vector2i(5,5)
            var other := Vector2i(5,5) if side == 0 else Vector2i(4,2)
            var far := Vector2i(9,7) if side == 0 else Vector2i(0,0)
            var army: Array = [
                {"id":"A","faction":side,"hp":10,"pos":node,"move_points":4,"attack":5,
                    "defense":0,"cover":0,"vision":5,"acted":false},
                {"id":"X","faction":1-side,"hp":10,"pos":far,"move_points":1,"attack":1,
                    "defense":0,"cover":0,"vision":3,"acted":false}]
            for owner in [-1,1-side,side]:
                var relay_state: Dictionary = Session.start(army,terrain,side,fog,true)
                for entry in relay_state["control"]["nodes"]:
                    if entry["pos"] == node:
                        entry["owner"] = owner
                var frozen: Dictionary = relay_state.duplicate(true)
                assert(Session.move(relay_state,"A",other)["valid"])
                var action: Dictionary = AI.step(relay_state)
                assert(relay_state == frozen)
                if owner == side:
                    assert(action.get("valid",false) and action["reason"] == "relay")
                    assert(action["destination"] == other)
                    assert(action["state"] == Session.move(relay_state,"A",other)["state"])
                else:
                    assert(not action.get("valid",false))
                    var ended: Dictionary = Session.end_turn(relay_state)["state"]
                    for entry in ended["control"]["nodes"]:
                        if entry["pos"] == node:
                            assert(entry["owner"] == side)
                    assert(int(ended["control"]["scores"][side]) == 1)
            # Combat takes priority over remaining stationary. The lethal
            # strike is still selected with the unit standing on a relay.
            army[1]["pos"] = node + Vector2i.DOWN
            army[1]["hp"] = 2
            var battle: Dictionary = Session.start(army,terrain,side,fog,true)
            var strike: Dictionary = AI.step(battle)
            assert(strike.get("valid",false) and strike["action"] == "attack")
            assert(strike["attacker_id"] == "A" and strike["defender_id"] == "X")
            assert(strike["state"] == Session.attack(battle,"A","X")["state"])

    # Finishing setup needs a move AND an attack. With only one initial
    # order left, prefer an immediately useful legal attack instead.
    for side in [0,1]:
        for fog in [false,true]:
            var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
            var origin := Vector2i(3,2) if side == 0 else Vector2i(6,2)
            var reserve: Vector2i = origin + Vector2i.DOWN*4
            var engagement: Vector2i = reserve + Vector2i.UP
            var army: Array = [
                {"id":"A","faction":side,"hp":10,"pos":origin,"move_points":2,"attack":5,"defense":0,"cover":0,"vision":4,"acted":false},
                {"id":"B","faction":side,"hp":10,"pos":reserve,"move_points":2,"attack":3,"defense":0,"cover":0,"vision":4,"acted":false},
                {"id":"X","faction":1-side,"hp":2,"pos":origin+forward*2,"move_points":1,"attack":1,"defense":0,"cover":0,"vision":3,"acted":false},
                {"id":"Y","faction":1-side,"hp":10,"pos":engagement+forward,"move_points":1,"attack":1,"defense":0,"cover":0,"vision":3,"acted":false}]
            var start: Dictionary = Session.start(army,terrain,side,fog,false,false,false,true)
            assert(start["opening"]["limit"] == 2)
            var initial: Dictionary = AI.step(start)
            assert(initial.get("valid",false) and initial.get("reason","") == "finish_setup")
            assert(initial["unit_id"] == "A" and initial["target_id"] == "X")
            assert(Session.attack(initial["state"],"A","X").get("valid",false))
            var spent: Dictionary = Session.move(start,"B",engagement)
            assert(spent.get("valid",false))
            var remaining: Dictionary = spent["state"]
            assert(remaining["opening"]["used"] == remaining["opening"]["limit"]-1)
            var hypothetical: Dictionary = Session.move(remaining,"A",origin+forward)
            assert(hypothetical.get("valid",false))
            assert(not Session.attack(hypothetical["state"],"A","X").get("valid",false))
            var frozen: Dictionary = remaining.duplicate(true)
            var actual: Dictionary = AI.step(remaining)
            assert(actual.get("valid",false) and actual["action"] == "attack")
            assert(actual["attacker_id"] == "B" and actual["defender_id"] == "Y")
            assert(actual["state"] == Session.attack(remaining,"B","Y")["state"])
            assert(not AI.step(actual["state"]).get("valid",false))
            assert(remaining == frozen)

    # Idle responses must still own a deep snapshot even when the copy
    # is deferred. Mutating the result must never mutate the caller.
    var invalid_state := {"nested":{"values":[1,2]}}
    var rejected: Dictionary = AI.step(invalid_state)
    assert(rejected == {"valid":false,"action":"none","state":invalid_state})
    rejected["state"]["nested"]["values"][0] = 99
    assert(invalid_state["nested"]["values"] == [1,2])
    var held: Dictionary = state.duplicate(true)
    held["winner"] = 1
    var ended: Dictionary = AI.step(held)
    assert(ended == {"valid":false,"action":"none","state":held})
    ended["state"]["terrain"][0][0] = "water" if held["terrain"][0][0] != "water" else "plain"
    assert(ended["state"]["terrain"][0][0] != held["terrain"][0][0])
    var exhausted: Dictionary = state.duplicate(true)
    exhausted["winner"] = -1
    exhausted["opening"] = {"starter":int(exhausted["faction"]),"limit":1,"used":1}
    var budget_idle: Dictionary = AI.step(exhausted)
    assert(budget_idle == {"valid":false,"action":"none","state":exhausted})
    budget_idle["state"]["opening"]["used"] = 0
    assert(exhausted["opening"]["used"] == 1)

    # Invalid/ended state cannot produce new actions.
    assert(not AI.step({})["valid"])
    state["winner"] = 1
    assert(not AI.step(state)["valid"])
    print("PASS AI decisions: lethal target priority, terrain route, no wall oscillation, purity")
    quit(0)
