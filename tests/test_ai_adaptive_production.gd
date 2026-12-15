extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Policy = preload("res://scripts/core/AICounterProduction.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

static func _x(x: int, side: int) -> int:
    return x if side == 0 else 9-x

static func _setup(side: int, fog: bool, hidden_y: int = 7) -> Dictionary:
    var army: Array = [
        Roles.make_unit("A",side,Vector2i(_x(1,side),3),"line"),
        Roles.make_unit("X",1-side,Vector2i(_x(3,side),2),"fighter"),
        Roles.make_unit("Y",1-side,Vector2i(_x(3,side),4),"attack_heli"),
        Roles.make_unit("Z",1-side,Vector2i(_x(8,side),hidden_y),"fighter")]
    var state: Dictionary = Session.start(army,Scenarios.terrain(0),side,fog,false,true,true)
    state["units"][0]["acted"] = true
    state["units"][0]["moved"] = true
    assert(Codec.decode(Codec.encode(state)) == state)
    return state

static func _signature(order: Dictionary) -> Array:
    return [order.get("valid",false),order.get("action",""),order.get("role",""),order.get("factory",Vector2i(-1,-1)),order.get("reason","")]

func _initialize() -> void:
    var cases := 0
    for side in [0,1]:
        for fog in [false,true]:
            var state: Dictionary = _setup(side,fog)
            var frozen: Dictionary = state.duplicate(true)
            var known: Dictionary = Observation.for_faction(state,side)
            var missing: Dictionary = Policy.deficits(known,side)
            assert(missing == {"air":2 if fog else 3,"naval":0})
            assert(Policy.score("mobile_aa",missing)>Policy.score("fighter",missing))
            assert(Policy.score("tank",missing)==0 and Policy.score("ew",missing)==0)
            assert(AI.step(state)==AI.step(state,{"adaptive_production":false}))
            var ordinary: Dictionary = AI.step(state)
            assert(ordinary.get("valid",false) and ordinary["role"]=="scout")
            var result: Dictionary = AI.step(state,{"adaptive_production":true})
            assert(state == frozen and result.get("valid",false))
            assert(result["action"]=="produce" and result["reason"]=="domain_counter")
            assert(result["role"]=="mobile_aa" and result["factory"]==Vector2i(_x(0,side),5))
            assert(Economy.can_purchase(state,result["factory"],result["role"]))
            var replay: Dictionary = Session.purchase(state,result["factory"],result["role"])
            assert(replay.get("valid",false) and replay["state"]==result["state"])
            assert(result["state"]["economy"]["credits"][side]==state["economy"]["credits"][side]-Economy.cost("mobile_aa"))
            assert(Codec.decode(Codec.encode(result["state"]))==result["state"])
            var changed: Dictionary = _setup(side,fog,6)
            changed["units"][1]["ammo"]=0
            changed["units"][1]["reacted"]=true
            assert(Policy.deficits(Observation.for_faction(changed,side),side)==missing)
            if fog:
                assert(not Visibility.is_unit_visible(changed,side,"Z"))
                assert(Observation.for_faction(changed,side)==known)
            assert(_signature(AI.step(changed,{"adaptive_production":true}))==_signature(result))
            # One armed friendly counter reduces the gap; a dry one does not.
            var covered: Dictionary = known.duplicate(true)
            var aa: Dictionary = Roles.make_unit("AA",side,Vector2i.ZERO,"mobile_aa")
            Logistics.equip(aa)
            covered["units"].append(aa)
            assert(Policy.deficits(covered,side)["air"]==missing["air"]-1)
            aa["ammo"]=0
            assert(Policy.deficits(covered,side)==missing)
            # No new spending permission: low funds force legal fallback/idle.
            var poor: Dictionary = state.duplicate(true)
            poor["economy"]["credits"][side]=150
            var cheap: Dictionary = AI.step(poor,{"adaptive_production":true})
            assert(cheap==AI.step(poor))
            assert(not cheap.get("valid",false) or cheap["role"]=="scout")
            cases += 1
    var sea: Dictionary = {"units":[Roles.make_unit("S",1,Vector2i.ZERO,"destroyer")]}
    var naval: Dictionary = Policy.deficits(sea,0)
    assert(naval=={"air":0,"naval":1})
    assert(Policy.score("patrol",naval)>0 and Policy.score("mobile_aa",naval)==0)
    assert(Policy.score("landing_ship",naval)==0 and Policy.score("ucav",naval)>0)
    assert(cases==4)
    print("PASS adaptive production: four mirrored fog cases, legal counters, private stock independence and budget fallback")
    quit(0)
