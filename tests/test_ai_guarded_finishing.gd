extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _unit(id: String,side: int,cell: Vector2i,hp: int,attack: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":cell,"hp":hp,"attack":attack,
        "defense":0,"cover":0,"vision":5,"move_points":2,"acted":false}

func _setup(state: Dictionary,guarded: bool) -> Dictionary:
    var knowledge: Dictionary = Visibility.observed_state(state,state["faction"])
    var friends: Array = []
    var enemies: Array = []
    var occupied: Array[Vector2i] = []
    for unit in knowledge["units"]:
        occupied.append(unit["pos"])
        if unit["faction"] == state["faction"]:
            friends.append(unit)
        else:
            enemies.append(unit)
    var snapshot: Dictionary = state.duplicate(true)
    var result: Dictionary = AI._advance_finishing_hit(state,knowledge,friends,enemies,occupied,guarded)
    assert(snapshot == state)
    if result.get("valid",false):
        assert(Session.move(state,result["unit_id"],result["destination"])["state"] == result["state"])
    return result

func _initialize() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    for side in [0,1]:
        var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
        var start := Vector2i(1,2) if side == 0 else Vector2i(8,2)
        for fog in [false,true]:
            var army: Array = [_unit("A",side,start,8,6),_unit("X",1-side,start+forward*3,2,2)]
            var safe: Dictionary = Session.start(army,terrain,side,fog)
            var move: Dictionary = _setup(safe,true)
            assert(move.get("valid",false) and move["destination"] == start+forward*2)
            assert(move == _setup(safe,false))
            assert(AI.step(safe,{"guarded_finish":true}) == move)
            var attack: Dictionary = Session.attack(move["state"],"A","X")
            assert(attack.get("valid",false) and attack["state"]["winner"] == side)
            assert(Codec.decode(Codec.encode(move["state"])) == move["state"])
            var limited: Dictionary = Session.start(army,terrain,side,fog,false,false,false,true)
            assert(Opening.remaining(limited) == 1)
            assert(_setup(limited,false).get("valid",false))
            assert(not _setup(limited,true).get("valid",false))
            var exposed: Array = army.duplicate(true)
            exposed.append(_unit("R",1-side,start+forward*2+Vector2i.DOWN,10,20))
            var danger: Dictionary = Session.start(exposed,terrain,side,fog)
            assert(_setup(danger,false).get("valid",false))
            assert(not _setup(danger,true).get("valid",false))
            danger["units"][2]["ammo"] = 0
            assert(not _setup(danger,true).get("valid",false))
            var node: Vector2i = Vector2i(4,2) if side == 0 else Vector2i(5,5)
            var holding: Array = [_unit("A",side,node,8,6),_unit("X",1-side,node+forward*3,2,2)]
            var relay: Dictionary = Session.start(holding,terrain,side,fog,true)
            assert(_setup(relay,false).get("valid",false))
            assert(not _setup(relay,true).get("valid",false))
    print("PASS guarded finishing: safe elimination, opening budget, pending relay and visible lethal exposure")
    quit(0)
