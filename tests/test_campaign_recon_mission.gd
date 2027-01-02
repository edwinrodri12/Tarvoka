extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignReconMission.gd")
const V = preload("res://scripts/core/Visibility.gd")
const Move = preload("res://scripts/core/MoveActions.gd")

func _step(state: Dictionary, id: String, cell: Vector2i) -> Dictionary:
    var frozen: Dictionary = state.duplicate(true)
    var expected: Dictionary = Move.move(state["field"]["units"],id,cell,0,state["field"]["terrain"])
    assert(expected["valid"])
    var result: Dictionary = M.move(state,id,cell)
    assert(result["valid"] and state == frozen)
    assert(result["state"]["field"]["units"] == expected["units"] and result["cost"] == expected["cost"])
    assert(M.valid(result["state"]))
    var saved: String = M.encode(result["state"])
    assert(not saved.is_empty() and M.decode(saved) == result["state"])
    return result

func _turn(state: Dictionary) -> Dictionary:
    var result: Dictionary = M.end_turn(state)
    assert(result["valid"] and M.valid(result["state"]))
    assert(M.decode(M.encode(result["state"])) == result["state"])
    return result["state"]

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var initial: Dictionary = M.start()
    assert(M.valid(initial) and initial["turn"] == 1 and initial["status"] == "active")
    assert(initial["confirmed"].is_empty() and M.available_unlocks(initial).is_empty())
    assert(M.decode(M.encode(initial)) == initial)
    assert(not initial["field"].has("winner") and initial["field"]["units"].size() == 3)
    var view: Dictionary = M.observed(initial)
    assert(view["neutral"].is_empty() and view["limit"] == 10 and not view["can_extract"])
    assert(not view["field"].has("winner") and view["field"]["units"].size() == 3)
    assert(not Vector2i(8,4) in view["explored"])
    assert(view["field"]["terrain"][4][8] == "water" and initial["field"]["terrain"][4][8] == "road")
    assert(not M.move(initial,"C02_S1",Vector2i(8,4))["valid"])
    assert(not M.move(initial,"N1",Vector2i(4,3))["valid"])
    assert(not M.extract(initial)["valid"])

    # The escort can approach a repeater, but cannot confirm reconnaissance.
    var guard: Dictionary = _step(initial,"C02_G1",Vector2i(5,4))["state"]
    guard = _turn(guard)
    guard = _step(guard,"C02_G1",Vector2i(5,2))["state"]
    assert(guard["confirmed"].is_empty() and M.available_unlocks(guard).is_empty())

    # Actual legal path, using the standard weighted movement and fog.
    var a: Dictionary = _step(initial,"C02_S1",Vector2i(4,3))
    var state: Dictionary = a["state"]
    assert(a["events"].size() == 1 and a["events"][0]["id"] == "contact")
    assert(not M.move(state,"C02_S1",Vector2i(5,3))["valid"])
    view = M.observed(state)
    assert(view["neutral"].size() == 1 and view["neutral"][0]["id"] == "N1")
    assert(not view["neutral"][0]["hostile"] and not view["neutral"][0]["targetable"])
    var b: Dictionary = _step(state,"C02_S2",Vector2i(4,4))
    assert(b["events"].is_empty())
    state = _turn(b["state"])
    state = _step(state,"C02_S1",Vector2i(5,2))["state"]
    assert(state["confirmed"] == ["R1"] and not M.extract(state)["valid"])
    var both: Dictionary = _step(state,"C02_S2",Vector2i(7,4))
    state = both["state"]
    assert(state["confirmed"] == ["R1","R2"])
    assert(both["events"].size() == 1 and both["events"][0]["id"] == "records")
    assert(M.observed(state)["neutral"].size() == 2 and not M.observed(state)["can_extract"])
    assert(not M.extract(state)["valid"])
    state = _turn(state)
    state = _step(state,"C02_S1",Vector2i(3,3))["state"]
    state = _turn(state)
    state = _step(state,"C02_S1",Vector2i(1,4))["state"]
    assert(M.observed(state)["can_extract"] and state["turn"] == 4)
    assert(M.available_unlocks(state).is_empty())
    var completed: Dictionary = M.extract(state)
    var won: Dictionary = completed["state"]
    assert(completed["valid"] and completed["events"].size() == 1 and completed["events"][0]["id"] == "extraction")
    assert(won["status"] == "completed" and M.available_unlocks(won) == ["G03"])
    assert(won["events_seen"] == ["contact","records","extraction"])
    assert(M.decode(M.encode(won)) == won)
    assert(not M.extract(won)["valid"] and not M.end_turn(won)["valid"])
    assert(not M.move(won,"C02_S1",Vector2i(1,3))["valid"])
    assert(M.available_unlocks(initial).is_empty())
    var detached: Dictionary = M.observed(won)
    detached["field"]["units"][0]["hp"] = 0
    detached["confirmed"].clear()
    assert(won["field"]["units"][0]["hp"] > 0 and won["confirmed"].size() == 2)

    var timeout: Dictionary = initial
    for i in range(10):
        assert(timeout["turn"] == i+1 and timeout["status"] == "active")
        timeout = _turn(timeout)
    assert(timeout["status"] == "failed" and timeout["failure"] == "timeout" and timeout["turn"] == 10)
    assert(M.available_unlocks(timeout).is_empty() and not M.end_turn(timeout)["valid"])

    var lost: Dictionary = initial.duplicate(true)
    lost["field"]["units"][0]["hp"] = 0
    lost["field"]["units"][1]["hp"] = 0
    lost["field"] = V.update_exploration(lost["field"])
    assert(not M.valid(lost) and M.encode(lost).is_empty())
    lost = _turn(lost)
    assert(lost["status"] == "failed" and lost["failure"] == "lost_scouts" and M.available_unlocks(lost).is_empty())

    var payload: String = M.encode(won)
    for variant in range(10):
        var raw: Dictionary = JSON.parse_string(payload)
        match variant:
            0:
                raw["recon"]["confirmed"] = ["R1","R1"]
            1:
                raw["recon"]["confirmed"] = ["R1"]
            2:
                raw["recon"]["seen_neutral"].append("fake")
            3:
                raw["recon"]["events_seen"].append("contact")
            4:
                raw["recon"]["turn"] = 11
            5:
                raw["recon"]["turn"] = 1.5
            6:
                raw["field"]["units"][0]["role"] = "line"
            7:
                raw["field"]["units"][0]["hp"] = 999
            8:
                raw["field"]["terrain"][0][0] = "road"
            9:
                raw["recon"]["status"] = "active"
        assert(M.decode(JSON.stringify(raw)).is_empty(),"Rejected checkpoint variant %d" % variant)
    assert(M.decode("").is_empty() and M.decode("{").is_empty())
    print("PASS C02 recon mission: legal movement, honest fog, neutral contacts, both repeaters, extraction, 10-turn timeout and scout loss")
    print("PASS C02 recon checkpoint: exact roundtrips, 12 invalid payloads, once-only events")
    quit(0)
