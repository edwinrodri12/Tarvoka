extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _map() -> Array:
    var result: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        result.append(row)
    return result

func _fixture(side: int, fog: bool, relay: bool) -> Dictionary:
    var start := Vector2i(4,4) if side == 0 else Vector2i(5,4)
    var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
    var distant := Vector2i(9,0) if side == 0 else Vector2i(0,0)
    var army: Array = [Roles.make_unit("A",side,start,"line"),Roles.make_unit("X",1-side,distant,"line")]
    var state: Dictionary = Session.start(army,_map(),side,fog,relay,true)
    state["economy"]["sites"] = [
        {"kind":"city","pos":start-forward,"owner":-1},
        {"kind":"factory","pos":start+forward,"owner":1-side,"produced_turn":-1},
        {"kind":"factory","pos":Vector2i(0,3) if side == 0 else Vector2i(9,3),"owner":side,"produced_turn":-1}]
    assert(Economy.valid(state["economy"],state["terrain"]))
    return state

func _capture(state: Dictionary, enabled: bool) -> Dictionary:
    var side: int = state["faction"]
    var knowledge: Dictionary = Visibility.observed_state(state,side)
    var friends: Array = []
    var occupied: Array[Vector2i] = []
    for unit in knowledge["units"]:
        if int(unit["hp"]) <= 0:
            continue
        occupied.append(unit["pos"])
        if int(unit["faction"]) == side:
            friends.append(unit)
    return AI._capture_urban_site(state,knowledge,friends,occupied,{"pressure_producers":enabled})

func _initialize() -> void:
    for side in [0,1]:
        for fog in [false,true]:
            var state: Dictionary = _fixture(side,fog,false)
            var snapshot: Dictionary = state.duplicate(true)
            var neutral: Vector2i = state["economy"]["sites"][0]["pos"]
            var producer: Vector2i = state["economy"]["sites"][1]["pos"]
            var standard: Dictionary = _capture(state,false)
            assert(standard.get("valid",false) and standard["destination"] == neutral)
            var pressure: Dictionary = _capture(state,true)
            assert(pressure.get("valid",false) and pressure["reason"] == "pressure_producer")
            assert(pressure["destination"] == producer and pressure["target_site"] == producer)
            assert(AI.step(state,{"pressure_producers":true}) == pressure)
            assert(AI.step(state,{"pressure_producers":false}) == AI.step(state))
            assert(Session.move(state,"A",producer)["state"] == pressure["state"])
            assert(Economy.site_at(pressure["state"]["economy"],producer)["owner"] == 1-side)
            var captured: Dictionary = Session.end_turn(pressure["state"])
            assert(captured.get("valid",false))
            assert(Economy.site_at(captured["state"]["economy"],producer)["owner"] == side)
            assert(state == snapshot)
            var relay: Dictionary = _fixture(side,fog,true)
            assert(_capture(relay,true) == _capture(relay,false))
    var fog_state: Dictionary = _fixture(0,true,false)
    var remote := Vector2i(9,3)
    fog_state["economy"]["sites"][1]["pos"] = remote
    assert(not Visibility.visible_cells(fog_state,0).has(remote))
    var hidden: Dictionary = fog_state.duplicate(true)
    hidden["economy"]["sites"][1]["owner"] = -1
    var a: Dictionary = _capture(fog_state,true)
    var b: Dictionary = _capture(hidden,true)
    assert(a.get("valid",false) and b.get("valid",false))
    assert(a["destination"] == b["destination"] and a["reason"] == b["reason"])
    assert(a["reason"] != "pressure_producer")
    print("PASS producer pressure: legal capture, both factions, fog privacy, no relay override, unchanged default")
    quit(0)
