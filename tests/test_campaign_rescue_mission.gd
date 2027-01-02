extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignRescueMission.gd")

func _apply(before: Dictionary, result: Dictionary) -> Dictionary:
    assert(result["valid"])
    var next: Dictionary = result["state"]
    assert(M.valid(next))
    var wire: String = M.encode(next)
    assert(not wire.is_empty() and M.decode(wire) == next)
    assert(next != before)
    return next

func _move(state: Dictionary, id: String, to: Vector2i) -> Dictionary:
    var frozen: Dictionary = state.duplicate(true)
    var result: Dictionary = M.move(state,id,to)
    assert(state == frozen)
    return _apply(state,result)

func _deny(state: Dictionary, result: Dictionary) -> void:
    assert(not result["valid"] and result["state"] == state and result["events"].is_empty())
    result["state"]["field"]["units"][0]["hp"] = 0
    assert(state["field"]["units"][0]["hp"] > 0)

func _route(with_archive: bool) -> Dictionary:
    var state: Dictionary = M.start()
    assert(M.valid(state) and M.decode(M.encode(state)) == state)
    assert(M.available_unlocks(state).is_empty() and M.narrative_flags(state).is_empty())
    assert(not state["field"].has("winner") and M.observed(state)["rubble"] == [Vector2i(5,3),Vector2i(5,4)])
    for row in state["field"]["terrain"]:
        assert(not "water" in row)
    _deny(state,M.repair_site(state,"C03_E1","substation"))
    _deny(state,M.repair_site(state,"C03_G1","substation"))
    _deny(state,M.repair_site(state,"C03_E2","hospital"))
    _deny(state,M.recover_archive(state,"C03_G2"))
    _deny(state,M.verify_evacuation(state,"C03_G1"))
    state = _move(state,"C03_E1",Vector2i(3,3))
    state = _move(state,"C03_E2",Vector2i(4,5))
    state = _move(state,"C03_G1",Vector2i(3,5))
    if with_archive:
        state = _move(state,"C03_G2",Vector2i(5,2))
    state = _apply(state,M.end_turn(state))
    assert(state["turn"] == 2)
    _deny(state,M.move(state,"C03_E1",Vector2i(5,3)))
    state = _move(state,"C03_E1",M.SUBSTATION)
    state = _move(state,"C03_E2",M.HOSPITAL)
    _deny(state,M.repair_site(state,"C03_E2","hospital"))
    var repair: Dictionary = M.repair_site(state,"C03_E1","substation")
    assert(repair["events"].size() == 1 and repair["events"][0]["id"] == "first_repair")
    state = _apply(state,repair)
    assert(state["field"]["units"][0]["acted"] and state["field"]["units"][0]["moved"])
    _deny(state,M.repair_site(state,"C03_E1","substation"))
    _deny(state,M.move(state,"C03_E1",Vector2i(4,2)))
    state = _apply(state,M.repair_site(state,"C03_E2","hospital"))
    assert(state["repaired"] == ["substation","hospital"] and M.available_unlocks(state).is_empty())
    state = _move(state,"C03_G1",Vector2i(5,5))
    if with_archive:
        state = _move(state,"C03_G2",M.ARCHIVE)
        state = _apply(state,M.recover_archive(state,"C03_G2"))
        assert(state["archive_recovered"] and M.narrative_flags(state).is_empty())
        _deny(state,M.recover_archive(state,"C03_G2"))
    state = _apply(state,M.end_turn(state))
    assert(state["turn"] == 3)
    # The direct two-cell route from the substation to the east is physically
    # blocked. A slow engineer cannot cross the rubble via a shortcut.
    assert(not M.move(state,"C03_E1",Vector2i(6,3))["valid"])
    assert(not M.move(state,"C03_E1",Vector2i(5,4))["valid"])
    state = _move(state,"C03_G1",M.EVACUATION)
    state = _apply(state,M.verify_evacuation(state,"C03_G1"))
    assert(state["status"] == "completed" and M.available_unlocks(state) == ["G05"])
    var expected: Array = ["c03_hospital_operativo","c03_ruta_evacuacion_abierta"]
    if with_archive:
        expected.append("c03_archivo_salvado")
    assert(M.narrative_flags(state) == expected)
    assert(state["events_seen"].back() == "evacuation")
    _deny(state,M.end_turn(state))
    _deny(state,M.verify_evacuation(state,"C03_G1"))
    var detached: Dictionary = M.observed(state)
    detached["field"]["units"][0]["hp"] = 0
    detached["repaired"].clear()
    assert(state["field"]["units"][0]["hp"] > 0 and state["repaired"].size() == 2)
    return state

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var basic: Dictionary = _route(false)
    var optional: Dictionary = _route(true)
    assert(basic["turn"] == 3 and optional["turn"] == 3 and not basic["archive_recovered"] and optional["archive_recovered"])
    var state: Dictionary = M.start()
    var warnings := 0
    for n in range(1,13):
        assert(state["turn"] == n and state["status"] == "active")
        var ended: Dictionary = M.end_turn(state)
        for event in ended["events"]:
            assert(event["id"] == "warning" and n == 7)
            warnings += 1
        state = _apply(state,ended)
    assert(warnings == 1 and state["status"] == "failed" and state["failure"] == "timeout")
    assert(M.available_unlocks(state).is_empty() and M.narrative_flags(state).is_empty())
    var lost: Dictionary = M.start()
    lost["field"]["units"][0]["hp"] = 0
    lost["field"]["units"][1]["hp"] = 0
    assert(not M.valid(lost) and M.encode(lost).is_empty())
    lost = _apply(lost,M.end_turn(lost))
    assert(lost["status"] == "failed" and lost["failure"] == "lost_engineers")
    var wire: String = M.encode(optional)
    for variant in range(12):
        var raw: Dictionary = JSON.parse_string(wire)
        match variant:
            0:
                raw["rescue"]["repaired"] = ["hospital"]
            1:
                raw["rescue"]["repaired"] = ["substation","substation"]
            2:
                raw["rescue"]["archive_recovered"] = false
            3:
                raw["rescue"]["events_seen"].append("archive")
            4:
                raw["rescue"]["turn"] = 13
            5:
                raw["rescue"]["turn"] = 3.5
            6:
                raw["field"]["units"][0]["pos"] = [5,3]
            7:
                raw["field"]["units"][0]["role"] = "line"
            8:
                raw["field"]["units"][0]["hp"] = 999
            9:
                raw["rescue"]["status"] = "active"
            10:
                raw["field"]["terrain"][3][5] = "water"
            11:
                raw["field"]["units"][2]["acted"] = false
        assert(M.decode(JSON.stringify(raw)).is_empty(),"Malformed C03 checkpoint %d" % variant)
    assert(M.decode("").is_empty() and M.decode("{").is_empty())
    print("PASS C03 rescue: physical rubble, sequential engineer repairs, 3-turn evacuation with/without optional archive")
    print("PASS C03 checkpoint: exact roundtrips, 12-turn timeout, five-turn warning, engineer loss, 14 malformed payloads")
    quit(0)
