extends SceneTree

const Director = preload("res://scripts/core/AIObjectiveDirector.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _candidate(id: String,target: Vector2i,score: int,ordinal: int) -> Dictionary:
    return {"unit_id":id,"target":target,"destination":target,"score":score,"ordinal":ordinal,"kind":"city"}

func _initialize() -> void:
    var west := Vector2i(2,3)
    var east := Vector2i(7,3)
    var south := Vector2i(4,6)
    var candidates := [_candidate("A",west,10000,0),_candidate("B",west,9900,1),
        _candidate("B",east,9700,2),_candidate("C",south,9500,3),_candidate("D",Vector2i(5,5),9000,4)]
    var untouched: Array = candidates.duplicate(true)
    var result: Dictionary = Director.choose(candidates,{}, {},0)
    assert(result["selected"]["unit_id"] == "A")
    assert(result["plan"] == {"A":west,"B":east,"C":south})
    assert(candidates == untouched)
    var next: Dictionary = Director.choose(candidates,result["plan"],{"A":west},0)
    assert(next["selected"]["unit_id"] == "B" and next["selected"]["target"] == east)
    assert(next["plan"].size() == 3)
    var shifted: Dictionary = Director.choose([_candidate("B",west,10000,0),_candidate("B",east,9600,1)],{"B":east},{},0)
    assert(shifted["selected"]["target"] == east)
    assert(Director.choose([],{"B":east},{},0)["plan"].is_empty())
    # Mirrored ties use equivalent side-relative coordinates.
    var left: Dictionary = Director.choose([_candidate("A",west,100,0),_candidate("B",east,100,1)],{},{},0)
    var right: Dictionary = Director.choose([_candidate("B",west,100,0),_candidate("A",east,100,1)],{},{},1)
    assert(left["selected"]["unit_id"] == right["selected"]["unit_id"])

    # Exercise actual capture routing, not just the assignment helper.
    var army: Array = [Roles.make_unit("A",0,Vector2i(1,2),"scout"),
        Roles.make_unit("B",0,Vector2i(1,5),"line"),Roles.make_unit("X",1,Vector2i(8,2),"line")]
    var state: Dictionary = Session.start(army,Scenarios.terrain(0),0,false,false,true)
    var baseline: Dictionary = AI.step(state)
    assert(AI.step(state,{"coordinate_objectives":false}) == baseline)
    var snapshot: Dictionary = state.duplicate(true)
    var knowledge: Dictionary = Visibility.observed_state(state,0)
    var friends: Array = [knowledge["units"][0],knowledge["units"][1]]
    var occupied: Array[Vector2i] = [Vector2i(1,2),Vector2i(1,5),Vector2i(8,2)]
    var order: Dictionary = AI._capture_urban_site(state,knowledge,friends,occupied,{"coordinate_objectives":true})
    assert(order.get("valid",false))
    assert(order.has("objective_plan") and order["objective_plan"].size() <= 3)
    var replay: Dictionary = Session.move(state,str(order["unit_id"]),order["destination"])
    assert(replay.get("valid",false) and replay["state"] == order["state"])
    assert(state == snapshot)
    print("PASS P1 objective coordination: unique commitments, stable ties, observed legal capture and unchanged default")
    quit(0)
