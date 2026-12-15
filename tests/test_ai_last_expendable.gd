extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _terrain(naval: bool) -> Array:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("water" if naval and y == 3 else "plain")
        terrain.append(row)
    return terrain

func _cell(x: int, y: int, side: int) -> Vector2i:
    return Vector2i(x if side == 0 else 9-x,y)

func _setup(role: String, side: int, fog: bool, lethal: bool, extra: bool, backup: int, distance: int = 1, economy: bool = false) -> Dictionary:
    var naval: bool = role == "usv"
    var enemy_role: String = "patrol" if naval else "line"
    var army: Array = [Roles.make_unit("D",side,_cell(2,3,side),role),
        Roles.make_unit("X",1-side,_cell(2+distance,3,side),enemy_role)]
    if lethal:
        army[1]["hp"] = 1
    if extra:
        army.append(Roles.make_unit("H",1-side,_cell(8,3,side),enemy_role))
    if backup != -1:
        var ally: Dictionary = Roles.make_unit("B",side,_cell(1,6,side),"line")
        if backup == 0:
            ally["hp"] = 0
        army.append(ally)
    var state: Dictionary = Session.start(Logistics.equip_army(army),_terrain(naval),side,fog,false,economy,economy)
    for unit in state["units"]:
        if unit["id"] == "B":
            unit["acted"] = true
            unit["moved"] = true
    assert(not Save.encode(state).is_empty() and Save.decode(Save.encode(state)) == state)
    return state

func _living(state: Dictionary, side: int) -> int:
    var count := 0
    for unit in state["units"]:
        if int(unit["faction"]) == side and int(unit["hp"]) > 0:
            count += 1
    return count

func _initialize() -> void:
    var checks := 0
    for role in ["fpv","loitering","usv"]:
        for side in [0,1]:
            for fog in [false,true]:
                for lethal in [false,true]:
                    for extra in [false,true]:
                        for backup in [-1,0,1]:
                            var state: Dictionary = _setup(role,side,fog,lethal,extra,backup)
                            var original: Dictionary = state.duplicate(true)
                            if fog and extra:
                                assert(not Visibility.is_unit_visible(state,side,"H"))
                            var human: Dictionary = Session.attack(state,"D","X")
                            assert(human.get("valid",false) and human["state"]["units"][0]["hp"]==0)
                            if backup!=1:
                                assert(_living(human["state"],side)==0)
                                assert(human["state"]["winner"]!=side)
                            var order: Dictionary = AI.step(state)
                            assert(state==original)
                            if backup==1:
                                assert(order.get("valid",false) and order["action"]=="attack")
                                assert(order["state"]==human["state"])
                            else:
                                assert(not order.get("valid",false) or order.get("action","")!="attack")
                                assert(_living(order["state"],side)==1)
                                if order.get("valid",false):
                                    assert(order["action"]=="move")
                                    assert(Session.move(state,order["unit_id"],order["destination"])["state"]==order["state"])
                            assert(Save.decode(Save.encode(order["state"]))==order["state"])
                            checks+=1
                # Outside weapon range: no purposeless finishing setup.
                var distant: Dictionary = _setup(role,side,fog,true,false,-1,3)
                assert(not Session.attack(distant,"D","X")["valid"])
                var next: Dictionary = AI.step(distant)
                assert(not next.get("valid",false) or next.get("reason","")!="finish_setup")
                assert(_living(next["state"],side)==1)
                checks+=1
                if role=="fpv":
                    # A legal reinforcement must precede a sacrifice.
                    var reserve: Dictionary = _setup(role,side,fog,false,true,-1,1,true)
                    assert(reserve.has("economy"))
                    var recruit: Dictionary = AI.step(reserve)
                    assert(recruit.get("valid",false) and recruit["action"]=="produce")
                    assert(_living(recruit["state"],side)==2)
                    assert(Session.purchase(reserve,recruit["factory"],recruit["role"])["state"]==recruit["state"])
                    reserve["economy"]["credits"][side]=0
                    var denied: Dictionary = AI.step(reserve)
                    assert(not denied.get("valid",false) or denied.get("action","")!="attack")
                    assert(_living(denied["state"],side)==1)
                    checks+=2
    assert(checks==164)
    print("PASS last expendable survivor: 164 mirrored cases preserve survival, legal human strikes, support and recruitment")
    quit(0)
