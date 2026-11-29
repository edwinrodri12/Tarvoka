extends SceneTree

const Composition = preload("res://scripts/core/AIComposition.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Supply = preload("res://scripts/core/SupplyStrategy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    var army: Array = [
        Roles.make_unit("A",0,Vector2i(1,2),"line"),
        Roles.make_unit("X",1,Vector2i(6,2),"attack_heli"),
        Roles.make_unit("Y",1,Vector2i(6,4),"fighter"),
        Roles.make_unit("Z",1,Vector2i(7,6),"ucav")
    ]
    var terrain: Array = Scenarios.terrain(0)
    var state: Dictionary = Session.start(army,terrain,0,false,false,true,true)
    assert(state.has("economy") and state["economy"].get("modern",false))
    var snapshot: Dictionary = state.duplicate(true)
    var knowledge: Dictionary = Visibility.observed_state(state,0)
    var strategy: Dictionary = Supply.assess(knowledge,0)
    var ranked: Array = Composition.rank(knowledge,0,strategy)
    assert(not ranked.is_empty())
    var top: Dictionary = ranked[0]
    var probe: Dictionary = Roles.make_unit("PROBE",0,top["factory"],top["role"])
    assert("air" in Domains.targets(probe))
    assert(top["reason"] == "domain_counter")
    for candidate in ranked:
        assert(candidate["role"] not in ["ew","transport_heli","landing_ship"])
        assert(Economy.cost(candidate["role"]) <= state["economy"]["credits"][0])
    assert(state == snapshot)
    var enemies: Array = [knowledge["units"][1],knowledge["units"][2],knowledge["units"][3]]
    var order: Dictionary = AI._produce_reinforcements(state,knowledge,enemies,{"adaptive_composition":true})
    assert(order.get("valid",false))
    var expected: Dictionary = Session.purchase(state,order["factory"],str(order["role"]))
    assert(expected.get("valid",false) and expected["state"] == order["state"])
    assert(order["state"]["economy"]["credits"][0] == state["economy"]["credits"][0]-Economy.cost(order["role"]))
    assert(state == snapshot)

    # Fog-redacted enemy relocation, ammunition and treasury cannot affect ranking.
    var fog: Dictionary = Session.start(army,terrain,0,true,false,true,true)
    assert(not Visibility.is_unit_visible(fog,0,"X"))
    var changed: Dictionary = fog.duplicate(true)
    changed["units"][1]["pos"] = Vector2i(8,2)
    changed["units"][1]["ammo"] = 0
    changed["economy"]["credits"][1] = 99999
    assert(not Visibility.is_unit_visible(changed,0,"X"))
    var one: Dictionary = Visibility.observed_state(fog,0)
    var two: Dictionary = Visibility.observed_state(changed,0)
    assert(Composition.rank(one,0,Supply.assess(one,0)) == Composition.rank(two,0,Supply.assess(two,0)))
    assert(AI.step(state,{"adaptive_composition":false}) == AI.step(state))

    # A completely occupied factory must never spawn a surface unit.
    var blocked: Dictionary = state.duplicate(true)
    blocked["units"][0]["pos"] = Vector2i(0,3)
    var blocked_knowledge: Dictionary = Visibility.observed_state(blocked,0)
    var alternative: Dictionary = AI._produce_reinforcements(blocked,blocked_knowledge,enemies,{"adaptive_composition":true})
    if alternative.get("valid",false):
        assert(alternative["factory"] != Vector2i(0,3))
        assert(Session.purchase(blocked,alternative["factory"],str(alternative["role"]))["state"] == alternative["state"])
    print("PASS P1 composition: visible domain deficit, legal budget, blocked production, hidden-state isolation and unchanged default")
    quit(0)
