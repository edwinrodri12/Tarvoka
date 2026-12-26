extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Campaign = preload("res://scripts/core/CampaignMission.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    _check()
    quit()

func _check() -> void:
    var start: Dictionary = Campaign.start_c01()
    assert(start["id"] == "C01")
    assert(start["status"] == "active")
    assert(start["beacons"] == [[4,2],[5,5]])
    assert(start["battle"]["units"].size() == 5)
    assert(start["battle"]["winner"] == -1)
    assert(Campaign.valid_meta(start))
    assert(Campaign.available_unlocks(start).is_empty())
    assert(Codec.decode(Codec.encode(start["battle"])) == start["battle"])
    var encoded: String = Campaign.encode(start)
    var decoded: Dictionary = Campaign.decode(encoded)
    if decoded != start:
        print("CAMPAIGN_ROUNDTRIP_DEBUG text_len=",encoded.length()," result_keys=",decoded.keys())
        if not decoded.is_empty():
            print("CAMPAIGN_ROUNDTRIP_DEBUG meta=",decoded.get("status")," beacons=",decoded.get("beacons")," battle_equal=",decoded.get("battle") == start.get("battle"))
        else:
            print("CAMPAIGN_ROUNDTRIP_DEBUG raw_meta=",JSON.parse_string(encoded).get("campaign"))
    assert(decoded == start)

    # Normal offline skirmish has NO campaign metadata, remains intact.
    var skirmish: Dictionary = Session.start(
        [Roles.make_unit("SK1",0,Vector2i(1,1),"line"),
         Roles.make_unit("SK2",1,Vector2i(8,6),"line")],
        start["battle"]["terrain"]
    )
    assert(not skirmish.has("chapter"))
    assert(Campaign.decode(Codec.encode(skirmish)).is_empty())

    var intro: Dictionary = Campaign.acknowledge_event(start,"C01_START")
    assert(intro["valid"] and intro["dialogue"].size() == 2)
    assert(start["events_seen"].is_empty()) # pure
    var opened: Dictionary = intro["state"]
    assert(not Campaign.acknowledge_event(opened,"C01_START")["valid"])
    assert(not Campaign.acknowledge_event(opened,"C01_SUCCESS")["valid"])
    assert(not Campaign.acknowledge_event(opened,"C01_FIRST_ATTACK")["valid"])
    assert(not Campaign.acknowledge_event(opened,"C01_FIRST_CAPTURE")["valid"])
    assert(not Campaign.acknowledge_event(opened,"bogus")["valid"])

    # Besides elimination, only alive infantry at both markers
    # may initiate a hold, and Red gets a full response.
    var both: Dictionary = start["battle"].duplicate(true)
    both["units"][0]["pos"] = Vector2i(4,2)
    both["units"][1]["pos"] = Vector2i(5,5)
    var capture: Dictionary = Campaign.acknowledge_event(opened,"C01_FIRST_CAPTURE",{})
    assert(not capture["valid"]) # uses the current saved battle, not a fake report
    var blue: Dictionary = Campaign.after_phase(opened,both,0)
    assert(blue["hold_pending"] and blue["status"] == "holding")
    assert(blue["last_completed_side"] == 0 and blue["phase_count"] == 1)
    assert(opened["status"] == "active")
    assert(Campaign.after_phase(blue,both,0) == blue) # duplicate finish phase
    assert(Campaign.decode(Campaign.encode(blue)) == blue)
    capture = Campaign.acknowledge_event(blue,"C01_FIRST_CAPTURE")
    assert(capture["valid"] and capture["dialogue"].size() == 2)
    var attack: Dictionary = Campaign.acknowledge_event(capture["state"],"C01_FIRST_ATTACK",{"valid":true,"attacker_id":"C01_N1"})
    assert(attack["valid"])
    assert(not Campaign.acknowledge_event(attack["state"],"C01_FIRST_ATTACK",{"valid":true,"attacker_id":"C01_N1"})["valid"])

    # If one capture is broken before Red ends, the hold resets.
    var evicted: Dictionary = both.duplicate(true)
    evicted["units"][1]["pos"] = Vector2i(5,4)
    var broken: Dictionary = Campaign.after_phase(blue,evicted,1)
    assert(broken["status"] == "active" and not broken["hold_pending"])
    assert(broken["phase_count"] == 2)
    assert(Campaign.available_unlocks(broken).is_empty())

    # Two markers held across the reply earn the chapter once.
    var victory: Dictionary = Campaign.after_phase(blue,both,1)
    assert(victory["status"] == "completed" and not victory["hold_pending"])
    assert(Campaign.available_unlocks(victory) == ["G01"])
    assert(victory["campaign_flags"].has("c01_ejercicio_aprobado"))
    assert(Campaign.after_phase(victory,both,0) == victory)
    var ending: Dictionary = Campaign.acknowledge_event(victory,"C01_SUCCESS")
    assert(ending["valid"] and ending["dialogue"].size() == 2)
    assert(not Campaign.acknowledge_event(ending["state"],"C01_SUCCESS")["valid"])
    assert(Campaign.decode(Campaign.encode(ending["state"])) == ending["state"])

    # Turn 0 cannot be faked as the opponent response.
    assert(Campaign.after_phase(start,both,1) == start)
    assert(Campaign.after_phase(start,both,3) == start)

    # Non-infantry units cannot trigger a capture, including armor on both tiles.
    var armor: Dictionary = both.duplicate(true)
    armor["units"][0]["role"] = "bulwark"
    armor["units"][1]["role"] = "bulwark"
    assert(not Campaign.after_phase(start,armor,0)["hold_pending"])
    armor["units"][0]["hp"] = 0
    armor["units"][1]["hp"] = 0
    armor["units"][2]["hp"] = 0
    assert(Campaign.resolve_terminal(start,armor)["status"] == "failed")
    assert(start["status"] == "active")

    # Beating the whole rival army passes the drill without the markers, and
    # the finished chapter survives its save. Losing everybody never does.
    var elimination: Dictionary = start["battle"].duplicate(true)
    elimination["winner"] = 0
    var beaten: Dictionary = Campaign.resolve_terminal(start,elimination)
    assert(beaten["status"] == "completed" and Campaign.available_unlocks(beaten) == ["G01"])
    assert(Campaign.valid_meta(beaten))
    both["winner"] = 0
    assert(Campaign.resolve_terminal(start,both)["status"] == "completed")
    var wiped: Dictionary = start["battle"].duplicate(true)
    wiped["winner"] = 1
    assert(Campaign.resolve_terminal(start,wiped)["status"] == "failed")

    # Modified chapter metadata and truncated or foreign saves fail safely.
    assert(Campaign.decode("").is_empty())
    assert(Campaign.decode("{").is_empty())
    var payload: Dictionary = JSON.parse_string(Campaign.encode(start))
    payload["campaign"]["id"] = "C99"
    assert(Campaign.decode(JSON.stringify(payload)).is_empty())
    payload = JSON.parse_string(Campaign.encode(start))
    payload["campaign"]["beacons"] = [[1,1],[5,5]]
    assert(Campaign.decode(JSON.stringify(payload)).is_empty())
    payload = JSON.parse_string(Campaign.encode(start))
    payload["campaign"]["status"] = "completed"
    assert(Campaign.decode(JSON.stringify(payload)).is_empty())
    payload = JSON.parse_string(Campaign.encode(start))
    payload["battle"]["terrain"][0][0] = "invalid_tile"
    assert(Campaign.decode(JSON.stringify(payload)).is_empty())

    # Metadata must not unlock a chapter through duplicated or partial flags.
    var invalid_flags: Array = [
        ["c01_ejercicio_aprobado","c01_ejercicio_aprobado"],
        ["c01_ejercicio_aprobado"],["c01_paquete_fuera_secuencia"],
        ["c01_ejercicio_aprobado","forged"],[1,2],[]]
    for flags in invalid_flags:
        var forged: Dictionary = victory.duplicate(true)
        forged["campaign_flags"] = flags
        assert(not Campaign.valid_meta(forged))
        assert(Campaign.available_unlocks(forged).is_empty())
        assert(Campaign.encode(forged).is_empty())
        var raw: Dictionary = JSON.parse_string(Campaign.encode(victory))
        raw["campaign"]["campaign_flags"] = flags
        assert(Campaign.decode(JSON.stringify(raw)).is_empty())
    for invalid_stage in ["active","holding","failed","completed"]:
        var fixture: Dictionary = victory.duplicate(true) if invalid_stage == "completed" else (blue.duplicate(true) if invalid_stage == "holding" else start.duplicate(true))
        fixture["status"] = invalid_stage
        fixture["hold_pending"] = invalid_stage != "holding"
        assert(not Campaign.valid_meta(fixture) and Campaign.available_unlocks(fixture).is_empty())
    var wrong_event: Dictionary = start.duplicate(true)
    wrong_event["events_seen"].append("C01_SUCCESS")
    assert(not Campaign.valid_meta(wrong_event))
    for invalid_version in [true,1.5,"1",{}]:
        var invalid: Dictionary = start.duplicate(true)
        invalid["version"] = invalid_version
        assert(not Campaign.valid_meta(invalid))
    # Complete flags alone are insufficient: the actual saved battle
    # must contain both occupied beacons and a completed rival response
    # (or a real terminal win).
    for defect in ["missing_markers","no_reply","opponent_won","dead_guard","armored_guard"]:
        var fake: Dictionary = victory.duplicate(true)
        match defect:
            "missing_markers":
                fake["battle"] = start["battle"].duplicate(true)
            "no_reply":
                fake["last_completed_side"] = 0
                fake["phase_count"] = 1
            "opponent_won":
                fake["battle"]["winner"] = 1
            "dead_guard":
                fake["battle"]["units"][0]["hp"] = 0
            "armored_guard":
                fake["battle"]["units"][0]["role"] = "bulwark"
        assert(not Campaign.valid_meta(fake) and Campaign.available_unlocks(fake).is_empty())
        assert(Campaign.encode(fake).is_empty())
    var fake_wire: Dictionary = JSON.parse_string(Campaign.encode(victory))
    fake_wire["battle"] = JSON.parse_string(Codec.encode(start["battle"]))
    assert(Campaign.decode(JSON.stringify(fake_wire)).is_empty())
    print("PASS C01 earned objective: complete flags without held markers or rival response rejected")
    # Old valid V1 checkpoint round trips; award arrays are independent.
    var awards: Array = Campaign.available_unlocks(victory)
    awards.clear()
    assert(Campaign.available_unlocks(victory) == ["G01"])
    assert(Campaign.decode(Campaign.encode(victory)) == victory)
    print("PASS C01 checkpoint awards: malformed flags, hold state, event and version rejected")
    print("Campaign C01 objective lifecycle, branching dialogue and checkpoint tests passed.")
