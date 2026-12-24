extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Harbor = preload("res://scripts/core/CampaignHarborMission.gd")
const Rules = preload("res://scripts/core/Rules.gd")

func _step(state: Dictionary, order: String) -> Dictionary:
    var original: Dictionary = state.duplicate(true)
    var result: Dictionary = Harbor.act(state,order)
    assert(state == original,order)
    assert(result["valid"],"Unusable order: "+order+" / "+str(state["history"]))
    return result["state"]

func _move(state: Dictionary, id: String, x: int, y: int) -> Dictionary:
    return _step(state,Harbor.move_order(id,Vector2i(x,y)))

func _intercept(escort: bool) -> Dictionary:
    var state: Dictionary = Harbor.start()
    assert(Rules.valid_terrain(state["field"]["terrain"]))
    assert(not Harbor.act(state,"escort")["valid"])
    assert(not Harbor.act(state,"move:P1:01:2")["valid"])
    assert(not Harbor.act(state,"move:P1:1:2")["valid"])
    state = _move(state,"P1",7,2)
    assert(not Harbor.act(state,"attack:P1")["valid"])
    state = _step(state,"inspect:P1")
    state = _move(state,"P2",7,6)
    state = _step(state,"relief:P2")
    state = _step(state,"escort" if escort else "rigorous")
    assert(not Harbor.act(state,"rigorous")["valid"])
    state = _step(state,"end")
    if escort:
        assert(state["convoy_step"] == 2)
    else:
        assert(state["convoy_step"] == 0)
        assert(not Harbor.act(state,"relief:P2")["valid"])
    state = _move(state,"P2",8,3)
    state = _step(state,"intercept:P2")
    assert(state["neutralized"] == "intercepted")
    if not escort:
        state = _move(state,"P1",7,4)
        state = _step(state,"relief:P1")
        for turn in range(7):
            state = _step(state,"end")
    else:
        state = _move(state,"P1",6,4)
        state = _step(state,"end")
        state = _move(state,"P1",5,6)
        state = _step(state,"end")
        state = _move(state,"P1",2,5)
        state = _step(state,"end")
        state = _move(state,"P1",2,3)
        state = _step(state,"end")
    assert(state["status"] == "won" and Harbor.available_unlocks(state) == ["M01"])
    assert(Harbor.narrative_flags(state).has("c07_intercepcion_sin_fuego"))
    assert(Harbor.decode(Harbor.encode(state)) == state)
    assert(not Harbor.act(state,"end")["valid"])
    return state

func _fire_route() -> void:
    var state: Dictionary = Harbor.start()
    state = _move(state,"P1",7,2)
    state = _step(state,"inspect:P1")
    state = _move(state,"P2",7,6)
    state = _step(state,"relief:P2")
    state = _step(state,"rigorous")
    state = _step(state,"end")
    state = _move(state,"P2",8,3)
    state = _step(state,"attack:P2")
    state = _step(state,"attack:P1")
    while state["neutralized"].is_empty() and state["status"] == "active":
        state = _step(state,"end")
        if state["neutralized"].is_empty() and Harbor.act(state,"attack:P2")["valid"]:
            state = _step(state,"attack:P2")
    assert(state["neutralized"] == "disabled",str(state["history"]))
    if state["field"]["units"][0]["acted"]:
        state = _step(state,"end")
    state = _move(state,"P1",7,4)
    state = _step(state,"relief:P1")
    while state["status"] == "active":
        state = _step(state,"end")
    assert(state["status"] == "won",str(state["history"]))
    assert(not Harbor.narrative_flags(state).has("c07_intercepcion_sin_fuego"))

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var escort: Dictionary = _intercept(true)
    var rigorous: Dictionary = _intercept(false)
    assert(escort["turn"] < rigorous["turn"])
    _fire_route()
    var state: Dictionary = Harbor.start()
    for _turn in range(7):
        state = _step(state,"end")
    assert(state["failure"] == "port" and Harbor.available_unlocks(state).is_empty())
    var pending: Dictionary = Harbor.start()
    pending = _move(pending,"P1",7,2)
    pending = _step(pending,"inspect:P1")
    pending = _move(pending,"P2",7,6)
    pending = _step(pending,"end")
    pending = _move(pending,"P2",8,3)
    pending = _step(pending,"intercept:P2")
    while pending["status"] == "active":
        pending = _step(pending,"end")
    assert(pending["failure"] == "deadline")
    var forged: Dictionary = Harbor.start()
    forged["status"] = "won"
    assert(Harbor.encode(forged).is_empty() and Harbor.available_unlocks(forged).is_empty())
    assert(Harbor.decode('{"chapter":"C07","version":1,"orders":["attack:P1"]}').is_empty())
    assert(Harbor.decode('{"chapter":"C06","version":1,"orders":[]}').is_empty())
    assert(Harbor.decode('{"chapter":"C07","version":1,"orders":[42]}').is_empty())
    print("PASS C07 harbor: both relief policies, nonlethal interception, port and deadline defeats, deterministic checkpoints")
    quit()
