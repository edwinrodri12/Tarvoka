extends SceneTree

const Focus = preload("res://scripts/core/AIFocusFire.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _unit(id: String,side: int,cell: Vector2i,hp: int,attack: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":cell,"hp":hp,"attack":attack,
        "defense":0,"cover":0,"move_points":1,"acted":false,"vision":3}

func _plan(state: Dictionary) -> Dictionary:
    var knowledge: Dictionary = Visibility.observed_state(state,0)
    var friends: Array = []
    var enemies: Array = []
    for unit in knowledge["units"]:
        if int(unit["faction"]) == 0:
            friends.append(unit)
        else:
            enemies.append(unit)
    return Focus.choose(knowledge,friends,enemies)

func _initialize() -> void:
    var army: Array = [_unit("A",0,Vector2i(3,2),10,5),
        _unit("B",0,Vector2i(3,4),10,5),
        _unit("X",1,Vector2i(3,3),10,2),
        _unit("Y",1,Vector2i(9,7),10,2)]
    var state: Dictionary = Session.start(army,Scenarios.terrain(0),0,true)
    var snapshot: Dictionary = state.duplicate(true)
    var plan: Dictionary = _plan(state)
    assert(not plan.is_empty() and plan["enemy_id"] == "X")
    assert(plan["unit_id"] != plan["followup_id"])
    assert(state == snapshot)
    var first: Dictionary = Session.attack(state,plan["unit_id"],plan["enemy_id"])
    assert(first.get("valid",false))
    var next: Dictionary = Session.attack(first["state"],plan["followup_id"],plan["enemy_id"])
    assert(next.get("valid",false) and next["state"]["units"][2]["hp"] == 0)
    var private_state: Dictionary = state.duplicate(true)
    private_state["units"][2]["ammo"] = 0
    private_state["units"][2]["reacted"] = true
    private_state["units"][3]["pos"] = Vector2i(8,7)
    private_state["units"][3]["attack"] = 90
    assert(not Visibility.is_unit_visible(private_state,0,"Y"))
    assert(_plan(private_state) == plan)
    var unavailable: Dictionary = state.duplicate(true)
    unavailable["units"][1]["acted"] = true
    assert(_plan(unavailable).is_empty())
    assert(AI.step(state,{"coordinate_fire":false}) == AI.step(state))
    var order: Dictionary = AI.step(state,{"coordinate_fire":true})
    assert(order.get("valid",false))
    assert(order.get("reason","") == "coordinated_fire")
    assert(order["state"] == first["state"])
    print("PASS P1 focus fire: distinct legal shooters, conservative kill, privacy, no extra orders and unchanged default")
    quit(0)
