extends SceneTree

const Director = preload("res://scripts/core/AIObjectiveDirector.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

func _capture(state: Dictionary, plan: Dictionary, enabled: bool) -> Dictionary:
    var side: int = state["faction"]
    var known: Dictionary = Observation.for_faction(state,side)
    var friends: Array = []
    var occupied: Array[Vector2i] = []
    for unit in known["units"]:
        if int(unit["hp"]) <= 0:
            continue
        occupied.append(unit["pos"])
        if int(unit["faction"]) == side:
            friends.append(unit)
    return AI._capture_urban_site(state,known,friends,occupied,{"confirmed_objectives":enabled,"objective_plan":plan})

func _initialize() -> void:
    var a := Vector2i(4,2)
    var b := Vector2i(4,4)
    var candidates: Array = [
        {"unit_id":"B","target":a,"destination":a,"score":10000,"ordinal":0},
        {"unit_id":"B","target":b,"destination":b,"score":9900,"ordinal":1}]
    assert(Director.choose(candidates,{}, {},0)["target"] == a)
    assert(Director.choose(candidates,{"A":a},{},0)["target"] == b)
    assert(Director.choose([candidates[0]],{"A":a},{},0)["target"] == a)
    assert(Director.choose(candidates,{}, {a:"A"},0)["target"] == b)
    assert(Director.choose([candidates[0]],{}, {a:"A"},0).is_empty())
    var retained: Dictionary = Director.confirmed({"A":a,"C":Vector2i(1,1),"D":Vector2i(2,2)},"B",b)
    assert(retained.size() == 3 and retained["B"] == b and not retained.has("D"))
    for side in [0,1]:
        for fog in [false,true]:
            var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
            var origin := Vector2i(3,3) if side == 0 else Vector2i(6,3)
            var target: Vector2i = origin+forward
            var terrain: Array = []
            for y in range(8):
                var row: Array = []
                for x in range(10):
                    row.append("plain")
                terrain.append(row)
            var units: Array = [Roles.make_unit("A",side,origin,"line"),
                Roles.make_unit("B",side,origin+Vector2i.DOWN*2,"line"),
                Roles.make_unit("X",1-side,Vector2i(9,0) if side == 0 else Vector2i(0,0),"line")]
            var state: Dictionary = Session.start(units,terrain,side,fog,false,true)
            state["economy"]["sites"] = [
                {"kind":"city","pos":target,"owner":-1},
                {"kind":"city","pos":target+Vector2i.DOWN*2,"owner":-1}]
            assert(Economy.valid(state["economy"],terrain))
            var snapshot: Dictionary = state.duplicate(true)
            var phantom: Dictionary = {"B":{"target":target,"position":units[1]["pos"],"phase":0,"side":side}}
            var plain: Dictionary = _capture(state,{},true)
            assert(plain.get("valid",false))
            assert(_capture(state,phantom,true) == plain)
            var plan: Dictionary = plain["objective_plan"]
            assert(plan.size() == 1)
            var id: String = plain["unit_id"]
            assert(plan[id]["target"] == plain["objective_target"] and plan[id]["position"] == plain["destination"])
            assert(Session.move(state,id,plain["destination"])["state"] == plain["state"])
            var next: Dictionary = _capture(plain["state"],plan,true)
            assert(next.get("valid",false) and next["unit_id"] != id)
            assert(next["objective_target"] != plain["objective_target"])
            assert(next["objective_plan"].size() == 2)
            assert(plan[id]["phase"] == state["economy"]["turn"] and plan[id]["side"] == side)
            var stale: Dictionary = plan.duplicate(true)
            stale[id]["phase"] = -1
            var replanned: Dictionary = _capture(plain["state"],stale,true)
            assert(replanned.get("valid",false) and not replanned["objective_plan"].has(id))
            stale[id]["phase"] = state["economy"]["turn"]
            stale[id]["side"] = 1-side
            replanned = _capture(plain["state"],stale,true)
            assert(replanned.get("valid",false) and not replanned["objective_plan"].has(id))
            assert(state == snapshot)
            assert(AI.step(state,{"confirmed_objectives":false}) == AI.step(state))
    print("PASS confirmed objectives: physical priority, soft reservations, no phantom locks, legal mirrored captures")
    quit(0)
