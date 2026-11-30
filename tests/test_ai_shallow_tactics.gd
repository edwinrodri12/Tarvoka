extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")

func _unit(id: String, side: int, cell: Vector2i, attack: int, hp: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":cell,"attack":attack,"hp":hp,
        "defense":0,"cover":0,"vision":4,"move_points":3,"acted":false}

func _initialize() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    for side in [0,1]:
        var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
        var center := Vector2i(4,2) if side == 0 else Vector2i(5,2)
        for fog in [false,true]:
            # Immediate nonlethal shot versus a separate reachable lethal setup.
            var army: Array = [_unit("A",side,center,5,10),
                _unit("B",side,center+Vector2i.DOWN*3-forward*2,8,10),
                _unit("X",1-side,center+forward,3,10),
                _unit("Y",1-side,center+Vector2i.DOWN*3+forward,3,2)]
            var state: Dictionary = Session.start(army,terrain,side,fog)
            var snapshot: Dictionary = state.duplicate(true)
            var normal: Dictionary = AI.step(state)
            var shallow: Dictionary = AI.step(state,{"shallow_tactics":true})
            assert(normal.get("reason","") == "finish_setup" and normal["unit_id"] == "B")
            assert(shallow.get("valid",false) and shallow["action"] == "attack")
            assert(shallow["attacker_id"] == "A" and shallow["defender_id"] == "X")
            assert(Session.move(state,"B",normal["destination"])["state"] == normal["state"])
            assert(Session.attack(state,"A","X")["state"] == shallow["state"])
            assert(AI.step(state,{"shallow_tactics":false}) == normal)
            assert(Save.decode(Save.encode(shallow["state"])) == shallow["state"])
            assert(state == snapshot)
            # Existing immediately lethal attacks must still outrank everything.
            var ready: Dictionary = state.duplicate(true)
            ready["units"][2]["hp"] = 2
            assert(AI.step(ready,{"shallow_tactics":true}) == AI.step(ready))
    print("PASS shallow tactical candidate: reduced lookahead, identical resources and authoritative actions, unchanged normal")
    quit(0)
