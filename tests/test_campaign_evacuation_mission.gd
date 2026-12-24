extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignEvacuationMission.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")

func _apply(state: Dictionary,result: Dictionary) -> Dictionary:
    assert(result["valid"],"Expected legal C05 action")
    var next: Dictionary = result["state"]
    assert(next != state and M.valid(next))
    assert(M.decode(M.encode(next)) == next)
    return next

func _deny(state: Dictionary,result: Dictionary) -> void:
    assert(not result["valid"] and result["state"] == state and result["events"].is_empty())
    var frozen: Dictionary = state.duplicate(true)
    result["state"]["groups"][0]["id"] = "changed"
    result["state"]["field"]["units"][0]["hp"] = 0
    assert(state == frozen)

func _move(state: Dictionary,id: String,to: Vector2i) -> Dictionary:
    return _apply(state,M.move(state,id,to))

func _escort(state: Dictionary,group: int,id: String,to: Vector2i) -> Dictionary:
    var legal: Dictionary = M.escort_quote(state,Civil.IDS[group],id)
    assert(legal.has(to),"C05 escort %s %s %s" % [group,id,to])
    var frozen: Dictionary = state.duplicate(true)
    var result: Dictionary = M.escort(state,Civil.IDS[group],id,to)
    assert(state == frozen and result["cost"] == legal[to])
    return _apply(state,result)

func _open(route: String) -> Dictionary:
    var s: Dictionary = M.start()
    assert(M.valid(s) and M.decode(M.encode(s)) == s)
    assert(M.available_unlocks(s).is_empty() and M.earned_profiles(s).is_empty())
    assert(M.escort_quote(s,Civil.IDS[0],"C05_G").is_empty())
    _deny(s,M.choose_route(s,route))
    _deny(s,M.capture(s,"C05_N","north"))
    _deny(s,M.move(s,"C05_G",Vector2i(3,3)))
    _deny(s,M.move(s,M.RIVAL,Vector2i(7,4)))
    s = _move(s,"C05_N",M.POSTS["north"])
    s = _apply(s,M.capture(s,"C05_N","north"))
    _deny(s,M.capture(s,"C05_N","north"))
    s = _move(s,"C05_S",M.POSTS["south"])
    s = _apply(s,M.capture(s,"C05_S","south"))
    _deny(s,M.choose_route(s,"invalid"))
    s = _apply(s,M.choose_route(s,route))
    assert(M.observed(s)["pause_pending"] and s["enemy_steps"] == 0)
    _deny(s,M.choose_route(s,"road"))
    return s

func _next(s: Dictionary) -> Dictionary:
    return _apply(s,M.end_turn(s))

func _road() -> Dictionary:
    var s: Dictionary = _open("road")
    s = _escort(s,0,"C05_G",Vector2i(2,4))
    assert(not M.escort_quote(s,Civil.IDS[1],"C05_R").has(Vector2i(2,4)))
    s = _escort(s,1,"C05_R",Vector2i(3,4))
    s = _next(s)
    assert(s["turn"] == 2 and s["pause_turn"] == 1 and s["enemy_steps"] == 0)
    assert(s["field"]["units"][4]["pos"] == Vector2i(8,4) and not M.observed(s)["pause_pending"])
    s = _escort(s,0,"C05_G",M.EXIT)
    assert(s["status"] == "active" and M.earned_profiles(s).is_empty())
    s = _move(s,"C05_R",Vector2i(3,5))
    s = _escort(s,1,"C05_R",Vector2i(2,4))
    s = _next(s)
    assert(s["enemy_steps"] == 1 and s["field"]["units"][4]["pos"] == Vector2i(7,4))
    s = _move(s,"C05_R",Vector2i(2,5))
    s = _escort(s,1,"C05_R",M.EXIT)
    assert(s["turn"] == 3 and s["status"] == "completed")
    assert(M.narrative_flags(s) == ["c05_evacuacion_completa","c05_corredor_conservado"])
    return s

func _forest(fallback: bool) -> Dictionary:
    var s: Dictionary = _open("road" if fallback else "forest")
    if fallback:
        s = _next(s)
        s = _move(s,"C05_N",Vector2i(5,2))
        s = _next(s)
        assert(s["road_lost"] and "road_lost" in s["events_seen"])
    for cell in M.ROAD:
        assert(cell in M.obstructions(s))
        assert(not M.escort_quote(s,Civil.IDS[0],"C05_G").has(cell))
    s = _move(s,"C05_G",Vector2i(3,2))
    s = _move(s,"C05_R",Vector2i(3,6))
    s = _escort(s,0,"C05_G",Vector2i(2,3))
    s = _escort(s,1,"C05_R",Vector2i(2,5))
    s = _next(s)
    s = _move(s,"C05_G",Vector2i(2,2))
    s = _move(s,"C05_R",Vector2i(2,6))
    assert(M.escort_quote(s,Civil.IDS[0],"C05_G")[Vector2i(1,3)] == 2)
    s = _escort(s,0,"C05_G",Vector2i(1,3))
    s = _escort(s,1,"C05_R",Vector2i(1,5))
    s = _next(s)
    s = _move(s,"C05_G",Vector2i(1,2))
    s = _move(s,"C05_R",Vector2i(1,6))
    s = _escort(s,0,"C05_G",M.EXIT)
    s = _escort(s,1,"C05_R",M.EXIT)
    assert(s["status"] == "completed" and s["turn"] == (5 if fallback else 3))
    assert(M.narrative_flags(s) == ["c05_evacuacion_completa"])
    return s

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var road: Dictionary = _road()
    var forest: Dictionary = _forest(false)
    var fallback: Dictionary = _forest(true)
    for s in [road,forest,fallback]:
        assert(M.available_unlocks(s).is_empty() and M.earned_profiles(s) == ["G02"])
        assert(s["events_seen"].count("pause") == 1 and s["events_seen"].back() == "success")
        _deny(s,M.end_turn(s))
    var timeout: Dictionary = M.start()
    for i in range(M.TURN_LIMIT):
        timeout = _next(timeout)
    assert(timeout["status"] == "failed" and timeout["failure"] == "timeout")
    assert(timeout["events_seen"] == ["warning"] and M.earned_profiles(timeout).is_empty())
    var lost: Dictionary = M.start()
    for i in range(4):
        lost["field"]["units"][i]["hp"] = 0
    assert(not M.valid(lost))
    lost = _next(lost)
    assert(lost["status"] == "failed" and lost["failure"] == "lost_forces")
    var wire: String = M.encode(road)
    for i in range(14):
        var data: Dictionary = JSON.parse_string(wire)
        var meta: Dictionary = data["evacuation"]
        match i:
            0:
                meta["captured"] = ["north","north"]
            1:
                meta["route"] = ""
            2:
                meta["route"] = "forest"
            3:
                meta["road_lost"] = true
            4:
                meta["pause_turn"] = 3
            5:
                meta["enemy_steps"] = 3
            6:
                meta["groups"][0]["arrived"] = false
            7:
                meta["groups"][0]["pos"] = [4,4]
            8:
                meta["groups"][1]["id"] = meta["groups"][0]["id"]
            9:
                meta["events_seen"].append("pause")
            10:
                meta["status"] = "active"
            11:
                meta["turn"] = 2.5
            12:
                data["field"]["units"][4]["hp"] = 9
            13:
                data["field"]["units"][4]["pos"] = [8,4]
        assert(M.decode(JSON.stringify(data)).is_empty(),"Malformed C05 checkpoint %d" % i)
    assert(M.decode("").is_empty() and M.decode("{").is_empty())
    print("PASS C05 evacuation: two infantry captures, two civilian groups, road/forest/fallback routes, announced pause and optional road preservation")
    print("PASS C05 checkpoints: exact roundtrips, 12-turn timeout, force loss, 16 malformed payloads and G02 profile only")
    quit(0)
