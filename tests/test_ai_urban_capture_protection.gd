extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Influence = preload("res://scripts/core/AIInfluence.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")

func _at(cell: Vector2i, side: int, dims: Vector2i) -> Vector2i:
    return cell if side == 0 else Vector2i(dims.x-1-cell.x,cell.y)

func _hp(state: Dictionary, id: String) -> int:
    for unit in state["units"]:
        if unit["id"] == id:
            return int(unit["hp"])
    return -1

func _risk(state: Dictionary, uid: String, destination: Vector2i) -> Dictionary:
    var known: Dictionary = Observation.for_faction(state,int(state["faction"]))
    for unit in known["units"]:
        if unit["id"] == uid:
            return Influence.assess(known,unit,destination)
    return {}

func _capture(state: Dictionary, enabled: bool) -> Dictionary:
    var frozen: Dictionary = state.duplicate(true)
    var action: Dictionary = AI.step(state,{"protect_capturers":enabled})
    assert(state == frozen and action.get("valid",false) and action.get("reason","") == "capture_city")
    assert(action["state"] == Session.move(state,action["unit_id"],action["destination"])["state"])
    var saved: String = Save.encode(action["state"])
    assert(not saved.is_empty() and Save.decode(saved) == action["state"])
    return action

func _initialize() -> void:
    var checked := 0
    var single_lethal := 0
    var combined_lethal := 0
    var fallback := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            for fog in [false,true]:
                for tile in ["plain","forest","road"]:
                    var terrain: Array = []
                    for y in range(dims.y):
                        var row: Array = []
                        for x in range(dims.x):
                            row.append("plain")
                        terrain.append(row)
                    var goal_a := _at(Vector2i(3,2),side,dims)
                    var goal_b := _at(Vector2i(3,5),side,dims)
                    terrain[goal_a.y][goal_a.x] = tile
                    terrain[goal_b.y][goal_b.x] = tile
                    var army: Array = [
                        Roles.make_unit("A",side,_at(Vector2i(2,2),side,dims),"line"),
                        Roles.make_unit("B",side,_at(Vector2i(2,5),side,dims),"line"),
                        Roles.make_unit("X",1-side,_at(Vector2i(4,2),side,dims),"line")]
                    for i in range(2):
                        army[i]["hp"] = 4
                        army[i]["attack"] = 1
                    army[2]["attack"] = 8
                    var state: Dictionary = Session.start(army,terrain,side,fog,false,true,false)
                    state["economy"]["sites"] = [{"kind":"city","pos":goal_a,"owner":-1},{"kind":"city","pos":goal_b,"owner":-1}]
                    assert(Economy.valid(state["economy"],terrain))
                    assert(_risk(state,"A",goal_a)["single_lethal"] and not _risk(state,"B",goal_b)["combined_lethal"])
                    assert(AI.step(state,{"protect_capturers":false}) == AI.step(state))
                    var baseline: Dictionary = _capture(state,false)
                    var protected: Dictionary = _capture(state,true)
                    assert(baseline["unit_id"] == "A" and baseline["destination"] == goal_a)
                    assert(protected["unit_id"] == "B" and protected["destination"] == goal_b)
                    var ended: Dictionary = Session.end_turn(baseline["state"])
                    var counter: Dictionary = Session.attack(ended["state"],"X","A")
                    assert(counter.get("valid",false) and _hp(counter["state"],"A") == 0)
                    var safe_end: Dictionary = Session.end_turn(protected["state"])
                    assert(not Session.attack(safe_end["state"],"X","B").get("valid",false))
                    single_lethal += 1
                    var private_state: Dictionary = state.duplicate(true)
                    private_state["units"][2]["ammo"] = 0
                    private_state["units"][2]["reacted"] = true
                    var private_choice: Dictionary = AI.step(private_state,{"protect_capturers":true})
                    assert(private_choice["unit_id"] == "B" and private_choice["destination"] == goal_b)
                    var only_city: Dictionary = state.duplicate(true)
                    only_city["economy"]["sites"].pop_back()
                    assert(_capture(only_city,true)["unit_id"] == "A")
                    fallback += 1
                    var weak: Dictionary = state.duplicate(true)
                    weak["units"][2]["attack"] = 1
                    assert(_capture(weak,true) == _capture(weak,false))
                    var multiple: Dictionary = state.duplicate(true)
                    var threat_attack: int = 4 if tile == "forest" else 3
                    multiple["units"][2]["attack"] = threat_attack
                    var extra: Dictionary = Roles.make_unit("Y",1-side,_at(Vector2i(3,1),side,dims),"line")
                    extra["attack"] = threat_attack
                    multiple["units"].append(extra)
                    var danger: Dictionary = _risk(multiple,"A",goal_a)
                    assert(not danger["single_lethal"] and danger["combined_lethal"])
                    assert(_capture(multiple,true)["unit_id"] == "B")
                    combined_lethal += 1
                    checked += 1
    assert(checked == 36 and single_lethal == 36 and combined_lethal == 36 and fallback == 36)
    print("AI_CAPTURE_PROTECTION " + JSON.stringify({"fixtures":checked,"single_lethal":single_lethal,
        "combined_lethal":combined_lethal,"only_capture_fallback":fallback}))
    print("PASS urban capture protection: 36 mirrored fixtures, single/combined threats and fallback")
    quit(0)
