extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _clear(state: Dictionary) -> Dictionary:
    var knowledge: Dictionary = Visibility.observed_state(state,0)
    var friends: Array = []
    for unit in knowledge["units"]:
        if int(unit["faction"]) == 0:
            friends.append(unit)
    return AI._clear_production_site(state,knowledge,friends)

func _initialize() -> void:
    var factory := Vector2i(0,3)
    var units: Array = [Roles.make_unit("A",0,factory,"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")]
    var state: Dictionary = Session.start(units,Scenarios.terrain(0),0,true,false,true,true)
    var snapshot: Dictionary = state.duplicate(true)
    assert(not Economy.can_purchase(state,factory,"line"))
    var move: Dictionary = _clear(state)
    assert(move.get("valid",false) and move["reason"] == "production_clearance")
    assert(move["unit_id"] == "A" and move["cleared_factory"] == factory)
    assert(Visibility.visible_cells(state,0).has(move["destination"]))
    var replay: Dictionary = Session.move(state,"A",move["destination"])
    assert(replay.get("valid",false) and replay["state"] == move["state"])
    assert(Economy.can_purchase(move["state"],factory,move["planned_role"]))
    var purchase: Dictionary = Session.purchase(move["state"],factory,move["planned_role"])
    assert(purchase.get("valid",false))
    assert(state == snapshot)
    var hidden: Dictionary = state.duplicate(true)
    hidden["units"][1]["pos"] = Vector2i(8,6)
    hidden["economy"]["credits"][1] = 99999
    assert(not Visibility.is_unit_visible(hidden,0,"X"))
    var alternative: Dictionary = _clear(hidden)
    assert(alternative["destination"] == move["destination"] and alternative["planned_role"] == move["planned_role"])
    var empty: Dictionary = state.duplicate(true)
    empty["economy"]["credits"][0] = 0
    assert(not _clear(empty).get("valid",false))
    var moved: Dictionary = state.duplicate(true)
    moved["units"][0]["moved"] = true
    assert(not _clear(moved).get("valid",false))
    var opening: Dictionary = Session.start(units,Scenarios.terrain(0),0,true,false,true,true,true)
    assert(opening["opening"]["limit"] == 1)
    assert(not _clear(opening).get("valid",false))
    assert(AI.step(state,{"clear_production":false}) == AI.step(state))
    print("PASS P1 production clearance: legal move and subsequent purchase, budget, opening, privacy, unchanged default")
    quit(0)
