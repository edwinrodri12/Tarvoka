extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _choose(state: Dictionary) -> Dictionary:
    var knowledge: Dictionary = Visibility.observed_state(state,0)
    var friends: Array = []
    for unit in knowledge["units"]:
        if int(unit["faction"]) == 0:
            friends.append(unit)
    return AI._urgent_relay_capture(state,knowledge,friends)

func _initialize() -> void:
    var army: Array = [Roles.make_unit("A",0,Vector2i(3,2),"line"),
        Roles.make_unit("X",1,Vector2i(8,6),"line")]
    var terrain: Array = Scenarios.terrain(0)
    var state: Dictionary = Session.start(army,terrain,0,true,true,false)
    assert(not AI._relay_urgent(Visibility.observed_state(state,0)))
    assert(not _choose(state).get("valid",false))
    state["control"]["scores"][0] = state["control"]["target"]-1
    var snapshot: Dictionary = state.duplicate(true)
    var order: Dictionary = _choose(state)
    assert(order.get("valid",false) and order["reason"] == "urgent_relay")
    assert(order["destination"] == Vector2i(4,2))
    assert(Visibility.visible_cells(state,0).has(order["destination"]))
    var replay: Dictionary = Session.move(state,"A",order["destination"])
    assert(replay.get("valid",false) and replay["state"] == order["state"])
    assert(order["state"]["winner"] == -1)
    var ended: Dictionary = Session.end_turn(order["state"])
    assert(ended.get("valid",false) and ended["state"]["winner"] == 0)
    assert(state == snapshot)
    var direct: Dictionary = AI.step(state,{"relay_urgency":true})
    assert(direct.get("reason","") == "urgent_relay" and direct["state"] == order["state"])
    assert(AI.step(state,{"relay_urgency":false}) == AI.step(state))
    # Unseen ownership and private enemy stock do not select a different tile.
    var hidden: Dictionary = state.duplicate(true)
    var remote: Vector2i = hidden["control"]["nodes"][1]["pos"]
    assert(not Visibility.visible_cells(state,0).has(remote))
    hidden["control"]["nodes"][1]["owner"] = 1
    hidden["units"][1]["ammo"] = 0
    var other: Dictionary = _choose(hidden)
    assert(other.get("valid",false) and other["destination"] == order["destination"])
    # Never vacate a relay that will score on end_turn.
    var holding: Dictionary = order["state"].duplicate(true)
    holding["units"][0]["moved"] = false
    holding["units"][0]["acted"] = false
    assert(not _choose(holding).get("valid",false))
    # In modern fair-round mode the first phase cannot award a premature win.
    var fair: Dictionary = Session.start(army,terrain,0,false,true,true,true)
    assert(fair["control"].get("fair_round",false))
    fair["control"]["scores"][0] = fair["control"]["target"]-1
    var fair_order: Dictionary = _choose(fair)
    assert(fair_order.get("valid",false))
    var fair_end: Dictionary = Session.end_turn(fair_order["state"])
    assert(fair_end.get("valid",false) and fair_end["state"]["winner"] == -1)
    print("PASS P1 relay urgency: immediate legal capture, no premature victory, fog privacy, held objective and unchanged default")
    quit(0)
