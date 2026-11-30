extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Focus = preload("res://scripts/core/AIFocusFire.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _unit(id: String, side: int, pos: Vector2i, attack: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":pos,"hp":10,"attack":attack,
        "defense":0,"cover":0,"move_points":1,"vision":3,"acted":false}

func _at(cell: Vector2i, side: int, dims: Vector2i) -> Vector2i:
    return cell if side == 0 else Vector2i(dims.x-1-cell.x,cell.y)

func _hp(state: Dictionary, id: String) -> int:
    for unit in state["units"]:
        if unit["id"] == id:
            return int(unit["hp"])
    return -1

func _plan(state: Dictionary) -> Dictionary:
    var side: int = int(state["faction"])
    var known: Dictionary = Observation.for_faction(state,side)
    var friends: Array = []
    var enemies: Array = []
    for unit in known["units"]:
        if int(unit["faction"]) == side:
            friends.append(unit)
        else:
            enemies.append(unit)
    return Focus.choose(known,friends,enemies)

func _order(state: Dictionary, enabled: bool) -> Dictionary:
    var snapshot: Dictionary = state.duplicate(true)
    var result: Dictionary = AI.step(state,{"coordinate_fire":enabled})
    assert(state == snapshot and result.get("valid",false) and result["action"] == "attack")
    var actual: Dictionary = Session.attack(state,result["attacker_id"],result["defender_id"])
    assert(actual.get("valid",false) and actual["state"] == result["state"])
    assert(not Visibility.enabled(state) or Visibility.is_unit_visible(state,int(state["faction"]),result["defender_id"]))
    assert(Opening.remaining(result["state"]) == Opening.remaining(state)-1)
    var encoded: String = Save.encode(result["state"])
    assert(not encoded.is_empty() and Save.decode(encoded) == result["state"])
    return result

func _initialize() -> void:
    var fixtures := 0
    var coordinated_kills := 0
    var baseline_kills := 0
    var last_order_controls := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for side in [0,1]:
            for fog in [false,true]:
                for cover in ["plain","forest","road"]:
                    var terrain: Array = []
                    for y in range(dims.y):
                        var row: Array = []
                        for x in range(dims.x):
                            row.append("plain")
                        terrain.append(row)
                    var target := _at(Vector2i(3,2),side,dims)
                    terrain[target.y][target.x] = cover
                    var strength: int = 6 if cover == "forest" else 5
                    var army: Array = [
                        _unit("A",side,_at(Vector2i(2,2),side,dims),strength),
                        _unit("B",side,_at(Vector2i(3,3),side,dims),strength),
                        _unit("C",side,_at(Vector2i(7,5),side,dims),8),
                        _unit("D",side,_at(Vector2i(0,7),side,dims),1),
                        _unit("E",side,_at(Vector2i(1,7),side,dims),1),
                        _unit("X",1-side,target,2),
                        _unit("Y",1-side,_at(Vector2i(8,5),side,dims),1)]
                    var start: Dictionary = Session.start(army,terrain,side,fog,false,false,false,true)
                    assert(Opening.remaining(start) == 3)
                    var spent: Dictionary = Session.move(start,"D",_at(Vector2i(0,6),side,dims))
                    assert(spent.get("valid",false))
                    var state: Dictionary = spent["state"]
                    assert(Opening.remaining(state) == 2)
                    var plan: Dictionary = _plan(state)
                    assert(not plan.is_empty() and plan["enemy_id"] == "X" and plan["unit_id"] != plan["followup_id"])
                    assert(AI.step(state,{"coordinate_fire":false}) == AI.step(state))
                    var baseline: Dictionary = _order(state,false)
                    assert(baseline["defender_id"] == "Y")
                    var baseline_end: Dictionary = _order(baseline["state"],false)
                    var coordinated: Dictionary = _order(state,true)
                    assert(coordinated.get("reason","") == "coordinated_fire" and coordinated["defender_id"] == "X")
                    var coordinated_end: Dictionary = _order(coordinated["state"],true)
                    assert(coordinated_end["defender_id"] == "X")
                    assert(Opening.remaining(baseline_end["state"]) == 0 and Opening.remaining(coordinated_end["state"]) == 0)
                    assert(not AI.step(coordinated_end["state"],{"coordinate_fire":true})["valid"])
                    assert(_hp(baseline_end["state"],"X") > 0 and _hp(coordinated_end["state"],"X") == 0)
                    baseline_kills += int(_hp(baseline_end["state"],"X") == 0)
                    coordinated_kills += int(_hp(coordinated_end["state"],"X") == 0)
                    # Enemy stock/readiness does not alter the public plan.
                    var private_state: Dictionary = state.duplicate(true)
                    private_state["units"][5]["ammo"] = 0
                    private_state["units"][5]["reacted"] = true
                    assert(_plan(private_state) == plan)
                    # A second legitimate reserve movement consumes the
                    # last spare order without changing either firing pair.
                    var second_spend: Dictionary = Session.move(state,"E",_at(Vector2i(1,6),side,dims))
                    assert(second_spend.get("valid",false))
                    var last: Dictionary = second_spend["state"]
                    assert(Opening.remaining(last) == 1 and _plan(last).is_empty())
                    assert(AI.step(last,{"coordinate_fire":true}) == AI.step(last))
                    assert(_order(last,true)["defender_id"] == "Y")
                    last_order_controls += 1
                    fixtures += 1
    assert(fixtures == 36 and coordinated_kills == 36 and baseline_kills == 0 and last_order_controls == 36)
    print("AI_CONTACT_FOCUS " + JSON.stringify({"fixtures":fixtures,"coordinated_kills":coordinated_kills,
        "baseline_kills":baseline_kills,"last_order_controls":last_order_controls}))
    print("PASS contact focus budget: 36 paired tactical fixtures and 36 last-order controls")
    quit(0)
