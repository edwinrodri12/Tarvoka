extends SceneTree

const Influence = preload("res://scripts/core/AIInfluence.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

func _squad() -> Array:
    return [
        {"id":"A","faction":0,"hp":6,"pos":Vector2i(3,3),"move_points":3,"attack":2,"defense":0,"cover":0,"acted":false,"vision":3},
        {"id":"B","faction":0,"hp":10,"pos":Vector2i(1,3),"move_points":3,"attack":3,"defense":0,"cover":0,"acted":false,"vision":3},
        {"id":"X","faction":1,"hp":10,"pos":Vector2i(4,3),"move_points":3,"attack":8,"defense":0,"cover":0,"acted":false,"ammo":0,"reacted":true},
        {"id":"Y","faction":1,"hp":10,"pos":Vector2i(3,4),"move_points":3,"attack":3,"defense":0,"cover":0,"acted":false}
    ]

func _initialize() -> void:
    var terrain: Array = Scenarios.terrain(0)
    var state: Dictionary = Session.start(_squad(),terrain)
    var original: Dictionary = state.duplicate(true)
    var danger: Dictionary = Influence.for_faction(state,"A",Vector2i(3,3),0)
    var safe: Dictionary = Influence.for_faction(state,"A",Vector2i(2,2),0)
    assert(danger["attackers"] == 2 and danger["single_lethal"] and danger["combined_lethal"])
    assert(safe["attackers"] == 0 and safe["support"] == 1)
    assert(safe["penalty"] < danger["penalty"])
    var altered: Dictionary = state.duplicate(true)
    altered["units"][2]["ammo"] = 5
    altered["units"][2]["reacted"] = false
    assert(Influence.for_faction(altered,"A",Vector2i(3,3),0) == danger)
    assert(state == original)
    # Ranged minimum range must be respected rather than painting a square.
    var ranged: Dictionary = state.duplicate(true)
    ranged["units"][2]["attack_min_range"] = 2
    ranged["units"][2]["attack_range"] = 3
    assert(Influence.for_faction(ranged,"A",Vector2i(3,3),0)["attackers"] == 1)
    # Hidden enemy position/strength must not affect observed exposure.
    var units: Array = _squad()
    units[2]["pos"] = Vector2i(9,7)
    units[3]["pos"] = Vector2i(8,7)
    var fog: Dictionary = Session.start(units,terrain,0,true)
    assert(not Visibility.is_unit_visible(fog,0,"X"))
    var hidden: Dictionary = fog.duplicate(true)
    hidden["units"][2]["pos"] = Vector2i(9,6)
    hidden["units"][2]["attack"] = 99
    assert(not Visibility.is_unit_visible(hidden,0,"X"))
    assert(Influence.for_faction(fog,"A",Vector2i(4,3),0) == Influence.for_faction(hidden,"A",Vector2i(4,3),0))
    # Real urban-capture candidate is scored and replayed through Session.
    var army: Array = [Roles.make_unit("A",0,Vector2i(1,2),"scout"),
        Roles.make_unit("B",0,Vector2i(1,5),"line"),Roles.make_unit("X",1,Vector2i(8,2),"line")]
    var battle: Dictionary = Session.start(army,terrain,0,false,false,true)
    var knowledge: Dictionary = Visibility.observed_state(battle,0)
    var friends: Array = [knowledge["units"][0],knowledge["units"][1]]
    var occupied: Array[Vector2i] = [Vector2i(1,2),Vector2i(1,5),Vector2i(8,2)]
    var baseline: Dictionary = AI.step(battle)
    assert(AI.step(battle,{"tactical_influence":false}) == baseline)
    var order: Dictionary = AI._capture_urban_site(battle,knowledge,friends,occupied,{"tactical_influence":true})
    assert(order.get("valid",false) and order.has("tactical_risk"))
    var replay: Dictionary = Session.move(battle,str(order["unit_id"]),order["destination"])
    assert(replay.get("valid",false) and replay["state"] == order["state"])
    assert(order["tactical_risk"] == Influence.for_faction(battle,str(order["unit_id"]),order["destination"],0))
    print("PASS P1 influence: lethal exposure, minimum range, support, private ammo, fog isolation and legal capture")
    quit(0)
