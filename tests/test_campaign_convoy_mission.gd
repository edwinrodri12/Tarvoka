extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignConvoyMission.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")

func _apply(state: Dictionary,result: Dictionary) -> Dictionary:
    assert(result["valid"])
    var next: Dictionary = result["state"]
    assert(next != state and M.valid(next))
    var raw: String = M.encode(next)
    assert(not raw.is_empty() and M.decode(raw) == next)
    return next

func _move(state: Dictionary,id: String,pos: Vector2i) -> Dictionary:
    var frozen: Dictionary = state.duplicate(true)
    var result: Dictionary = M.move(state,id,pos)
    assert(state == frozen)
    return _apply(state,result)

func _deny(state: Dictionary,result: Dictionary) -> void:
    assert(not result["valid"] and result["state"] == state and result["events"].is_empty())
    result["state"]["convoy"]["id"] = "changed"
    result["state"]["field"]["units"][0]["hp"] = 0
    assert(state["convoy"]["id"] == "C04_CONVOY" and state["field"]["units"][0]["hp"] > 0)

func _record(with_optional: bool) -> Dictionary:
    var state: Dictionary = M.start()
    assert(M.valid(state) and M.decode(M.encode(state)) == state)
    var view: Dictionary = M.observed(state)
    assert(view["field"]["units"].size() == 3 and view["contacts"].size() == 2)
    for contact in view["contacts"]:
        assert(not contact["targetable"])
    assert(M.escort_quote(state,"C04_G1").is_empty())
    assert(M.available_unlocks(state).is_empty() and M.narrative_flags(state).is_empty())
    _deny(state,M.inspect(state,"C04_P1","record"))
    _deny(state,M.attack(state,"C04_P1","neutral"))
    _deny(state,M.move(state,"C04_G1",M.NEUTRAL_POST))
    state = _move(state,"C04_P1",M.CONTACTS["truck"])
    state = _apply(state,M.inspect(state,"C04_P1","truck"))
    _deny(state,M.inspect(state,"C04_P1","truck"))
    state = _move(state,"C04_G2",Vector2i(5,2))
    state = _move(state,"C04_G1",Vector2i(3,5))
    if with_optional:
        state = _apply(state,M.inspect(state,"C04_G1","neutral"))
    state = _apply(state,M.end_turn(state))
    state = _move(state,"C04_P1",M.CONTACTS["last_signal"])
    state = _move(state,"C04_G2",Vector2i(7,3))
    _deny(state,M.inspect(state,"C04_G2","record"))
    state = _apply(state,M.inspect(state,"C04_P1","last_signal"))
    view = M.observed(state)
    assert(view["field"]["units"].size() == 4 and view["contacts"].size() == 1)
    assert(not view["field"]["units"][3].has("ammo") and not view["field"]["units"][3].has("reacted"))
    state = _apply(state,M.inspect(state,"C04_G2","record"))
    assert(state["record"] and state["turn"] == 2 and M.escort_quote(state,"C04_G2").is_empty())
    return state

func _route(with_optional: bool) -> Dictionary:
    var state: Dictionary = _record(with_optional)
    state = _apply(state,M.end_turn(state))
    state = _move(state,"C04_P1",Vector2i(6,2))
    var route: Array = [
        [Vector2i(7,3),Vector2i(6,4)],
        [Vector2i(7,4),Vector2i(6,3)],
        [Vector2i(6,4),Vector2i(5,3)],
        [Vector2i(6,3),Vector2i(4,3)],
        [Vector2i(5,3),Vector2i(3,3)],
        [Vector2i(4,3),Vector2i(2,3)],
        [Vector2i(3,3),Vector2i(1,3)],
        [Vector2i(2,3),Vector2i(1,4)]
    ]
    for i in range(route.size()):
        if i > 0:
            state = _apply(state,M.end_turn(state))
            state = _move(state,"C04_G2",route[i][0])
        var legal: Dictionary = M.escort_quote(state,"C04_G2")
        var target: Vector2i = route[i][1]
        assert(legal.has(target) and not legal.has(M.NEUTRAL_POST) and not legal.has(Vector2i(5,4)))
        var frozen: Dictionary = state.duplicate(true)
        var escorted: Dictionary = M.escort(state,"C04_G2",target)
        assert(state == frozen and escorted["cost"] == legal[target])
        state = _apply(state,escorted)
        assert(state["convoy"]["pos"] == target and state["field"]["units"][2]["acted"])
        assert(M.escort_quote(state,"C04_G2").is_empty())
        if i < route.size()-1:
            assert(M.available_unlocks(state).is_empty())
    assert(state["turn"] == 10 and state["status"] == "completed" and state["field"]["units"][3]["hp"] > 0)
    assert(M.available_unlocks(state) == ["G04"])
    assert(M.narrative_flags(state) == (["c04_convoy_registrado","c04_puesto_intacto"] if with_optional else ["c04_convoy_registrado"]))
    _deny(state,M.end_turn(state))
    return state

func _combat() -> void:
    # A legal adjacent approach still cannot target the unidentified armor.
    var unknown: Dictionary = M.start()
    unknown = _move(unknown,"C04_P1",Vector2i(4,3))
    unknown = _apply(unknown,M.end_turn(unknown))
    unknown = _move(unknown,"C04_P1",Vector2i(6,3))
    unknown = _apply(unknown,M.end_turn(unknown))
    unknown = _move(unknown,"C04_P1",Vector2i(6,4))
    assert(not "last_signal" in unknown["inspected"])
    _deny(unknown,M.attack(unknown,"C04_P1",M.HOSTILE))
    assert(unknown["field"]["units"][0]["ammo"] == Logistics.ammo_capacity("piercer"))
    var state: Dictionary = _record(false)
    state = _apply(state,M.end_turn(state))
    state = _move(state,"C04_P1",Vector2i(6,4))
    var shots := 0
    while state["field"]["units"][3]["hp"] > 0:
        var prior: Dictionary = state.duplicate(true)
        var expected: Dictionary = Combat.attack(state["field"]["units"],"C04_P1",M.HOSTILE,0,true,Vector2i(10,8),state["field"]["terrain"])
        var actual: Dictionary = M.attack(state,"C04_P1",M.HOSTILE)
        assert(expected["valid"] and actual["valid"] and state == prior)
        assert(actual["state"]["field"]["units"] == expected["units"])
        assert(actual["damage"] == expected["damage"] and actual["counter_damage"] == expected["counter_damage"])
        state = _apply(state,actual)
        shots += 1
        assert(state["field"]["units"][0]["ammo"] == Logistics.ammo_capacity("piercer")-shots)
        assert(state["status"] == "active" and M.available_unlocks(state).is_empty())
        _deny(state,M.attack(state,"C04_P1",M.HOSTILE))
        if state["field"]["units"][3]["hp"] > 0:
            state = _apply(state,M.end_turn(state))
        assert(shots <= 4)
    assert("armor" in state["events_seen"] and state["record"])
    print("C04_COMBAT shots=%d ammo_remaining=%d" % [shots,state["field"]["units"][0]["ammo"]])

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var basic: Dictionary = _route(false)
    var optional: Dictionary = _route(true)
    assert(not basic["post_logged"] and optional["post_logged"])
    _combat()
    var timeout: Dictionary = M.start()
    for i in range(14):
        assert(timeout["turn"] == i+1 and timeout["status"] == "active")
        timeout = _apply(timeout,M.end_turn(timeout))
    assert(timeout["status"] == "failed" and timeout["failure"] == "timeout")
    var lost: Dictionary = M.start()
    for i in range(3):
        lost["field"]["units"][i]["hp"] = 0
    assert(not M.valid(lost) and M.encode(lost).is_empty())
    lost = _apply(lost,M.end_turn(lost))
    assert(lost["status"] == "failed" and lost["failure"] == "lost_escorts")
    var raw: String = M.encode(optional)
    for i in range(12):
        var data: Dictionary = JSON.parse_string(raw)
        match i:
            0:
                data["convoy_mission"]["inspected"] = ["truck","truck"]
            1:
                data["convoy_mission"]["record"] = false
            2:
                data["convoy_mission"]["post_logged"] = false
            3:
                data["convoy_mission"]["events_seen"].append("neutral")
            4:
                data["convoy_mission"]["turn"] = 15
            5:
                data["convoy_mission"]["turn"] = 2.5
            6:
                data["convoy_mission"]["convoy"]["pos"] = [5,4]
            7:
                data["convoy_mission"]["convoy"]["arrived"] = false
            8:
                data["field"]["units"][0]["ammo"] = 999
            9:
                data["field"]["units"][3]["pos"] = [9,7]
            10:
                data["convoy_mission"]["status"] = "active"
            11:
                data["field"]["units"][3]["hp"] = 0
        assert(M.decode(JSON.stringify(data)).is_empty(),"Rejected malformed C04 checkpoint %d" % i)
    assert(M.decode("").is_empty() and M.decode("{").is_empty())
    print("PASS C04 convoy: two inspections, record, neutral protection, 10-turn escorted extraction with/without optional evidence")
    print("PASS C04 combat/checkpoint: confirmed targets only, finite ammo and counter parity, 14-turn timeout, escort loss, 14 malformed payloads")
    quit(0)
