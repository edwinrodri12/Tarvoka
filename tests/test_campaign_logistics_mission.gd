extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignLogisticsMission.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Combat = preload("res://scripts/core/BattleActions.gd")
const Turns = preload("res://scripts/core/Turns.gd")

func _apply(s: Dictionary,result: Dictionary) -> Dictionary:
    assert(result["valid"],"Expected legal C06 action")
    var next: Dictionary = result["state"]
    assert(next != s and M.valid(next))
    assert(M.decode(M.encode(next)) == next)
    return next

func _deny(s: Dictionary,result: Dictionary) -> void:
    assert(not result["valid"] and result["state"] == s and result["events"].is_empty())
    var frozen: Dictionary = s.duplicate(true)
    result["state"]["field"]["units"][0]["fuel"] = 0
    result["state"]["delivered"].append("changed")
    assert(s == frozen)

func _move(s: Dictionary,id: String,to: Vector2i) -> Dictionary:
    var frozen: Dictionary = s.duplicate(true)
    var expected: Dictionary = Move.move(s["field"]["units"],id,to,0,s["field"]["terrain"])
    var actual: Dictionary = M.move(s,id,to)
    assert(expected["valid"] and actual["valid"] and s == frozen)
    assert(actual["state"]["field"]["units"] == expected["units"] and actual["cost"] == expected["cost"])
    if id == M.TRUCK:
        assert(actual["state"]["field"]["units"][0]["fuel"] == s["field"]["units"][0]["fuel"]-actual["cost"])
    return _apply(s,actual)

func _supply(s: Dictionary,id: String) -> Dictionary:
    var frozen: Dictionary = s.duplicate(true)
    var expected: Dictionary = Logistics.resupply(M._service_state(s),id)
    var quote: Dictionary = M.supply_quote(s,id)
    var actual: Dictionary = M.supply(s,id)
    assert(expected["valid"] and actual["valid"] and s == frozen)
    assert(quote["source_kind"] == "truck" and quote["source_id"] == M.TRUCK)
    assert(actual["state"]["field"]["units"] == expected["state"]["units"])
    assert(actual["cost"] == 0 and actual["ammo"] == expected["ammo"] and actual["fuel"] == expected["fuel"])
    return _apply(s,actual)

func _next(s: Dictionary) -> Dictionary:
    return _apply(s,M.end_turn(s))

func _delivery(copy: bool) -> Dictionary:
    var s: Dictionary = M.start()
    assert(M.valid(s) and M.decode(M.encode(s)) == s and M.available_unlocks(s).is_empty())
    assert(s["field"]["units"][0]["fuel"] == M.START_FUEL)
    assert(not s["field"]["units"][1].has("fuel"))
    _deny(s,M.supply(s,M.TRUCK))
    _deny(s,M.supply(s,M.RECIPIENTS[0]))
    _deny(s,M.decide(s,"copied"))
    _deny(s,M.move(s,M.RECIPIENTS[0],Vector2i(4,3)))
    _deny(s,M.attack(s,M.TRUCK,M.HOSTILE))
    s = _move(s,M.TRUCK,Vector2i(4,3))
    assert(M.return_fuel_lower_bound(s) > 0)
    assert(M.supply_quote(s,M.RECIPIENTS[0])["ammo"] == 2)
    s = _supply(s,M.RECIPIENTS[0])
    assert(s["field"]["units"][0]["supply_ammo"] == 5 and s["field"]["units"][0]["supply_fuel"] == 6)
    assert(s["field"]["units"][0]["supply_used"] and s["field"]["units"][0]["acted"])
    _deny(s,M.supply(s,M.RECIPIENTS[0]))
    _deny(s,M.decide(s,"copied"))
    if copy:
        s = _next(s)
        s = _apply(s,M.decide(s,"copied"))
        assert(s["field"]["units"][0]["acted"] and s["field"]["units"][0]["moved"])
        _deny(s,M.move(s,M.TRUCK,Vector2i(5,3)))
    else:
        s = _apply(s,M.decide(s,"priority"))
    _deny(s,M.decide(s,"priority"))
    s = _next(s)
    s = _move(s,M.TRUCK,Vector2i(7,3))
    s = _next(s)
    s = _move(s,M.TRUCK,Vector2i(8,4))
    s = _supply(s,M.RECIPIENTS[1])
    assert(s["status"] == "active" and M.available_unlocks(s).is_empty())
    assert(s["field"]["units"][0]["supply_ammo"] == 2 and s["field"]["units"][0]["supply_fuel"] == 0)
    assert(s["field"]["units"][0]["fuel"] >= M.return_fuel_lower_bound(s))
    s = _next(s)
    s = _move(s,M.TRUCK,Vector2i(5,5))
    s = _next(s)
    s = _move(s,M.TRUCK,M.BASE)
    assert(s["status"] == "completed" and s["field"]["units"][0]["hp"] == 8)
    assert(s["turn"] == (6 if copy else 5))
    assert(M.available_unlocks(s) == ["G16"])
    assert(M.narrative_flags(s) == (["c06_entregas_completadas","c06_documentos_duplicados"] if copy else ["c06_entregas_completadas"]))
    _deny(s,M.end_turn(s))
    print("C06_ROUTE copy=%s turns=%d fuel=%d cargo_ammo=%d cargo_fuel=%d" % [copy,s["turn"],s["field"]["units"][0]["fuel"],s["field"]["units"][0]["supply_ammo"],s["field"]["units"][0]["supply_fuel"]])
    return s

func _pressure() -> void:
    var s: Dictionary = M.start()
    s = _move(s,M.TRUCK,Vector2i(5,4))
    var before: Dictionary = s.duplicate(true)
    var expected: Dictionary = Combat.attack(Turns.begin_turn(s["field"]["units"],1),M.HOSTILE,M.TRUCK,1,true,Vector2i(10,8),s["field"]["terrain"])
    assert(expected["valid"])
    s = _next(s)
    assert(s["field"]["units"] == Turns.begin_turn(expected["units"],0))
    assert(s["field"]["units"][0]["hp"] < before["field"]["units"][0]["hp"])
    assert(s["field"]["units"][5]["ammo"] == before["field"]["units"][5]["ammo"]-1)
    assert(s["status"] == "active")
    s = _next(s)
    assert(s["status"] == "failed" and s["failure"] == "truck_lost")
    assert(M.available_unlocks(s).is_empty())

    # Actual escort combat retains the normal damage and counter rules.
    var combat: Dictionary = M.start()
    combat = _move(combat,M.GUARDS[0],Vector2i(5,4))
    var quoted: Dictionary = Combat.attack(combat["field"]["units"],M.GUARDS[0],M.HOSTILE,0,true,Vector2i(10,8),combat["field"]["terrain"])
    var committed: Dictionary = M.attack(combat,M.GUARDS[0],M.HOSTILE)
    assert(quoted["valid"] and committed["valid"] and committed["state"]["field"]["units"] == quoted["units"])
    assert(committed["damage"] == quoted["damage"] and committed["counter_damage"] == quoted["counter_damage"])
    combat = _apply(combat,committed)
    _deny(combat,M.attack(combat,M.GUARDS[0],M.HOSTILE))

func _failure_cases() -> void:
    # A bounded resource fixture represents previously spent escort ammo.
    # Actual replenishment is authoritative and must not create free cargo.
    var reserve: Dictionary = M.start()
    reserve["field"]["units"][1]["ammo"] = 5
    assert(M.valid(reserve))
    reserve = _supply(reserve,M.GUARDS[0])
    assert(reserve["diverted_ammo"] == 1 and reserve["field"]["units"][0]["supply_ammo"] == 6 and reserve["status"] == "active")
    var shortage: Dictionary = M.start()
    shortage["field"]["units"][1]["ammo"] = 3
    shortage = _supply(shortage,M.GUARDS[0])
    assert(shortage["status"] == "failed" and shortage["failure"] == "insufficient_supplies")
    assert(shortage["field"]["units"][0]["supply_ammo"] == 4)
    var stranded: Dictionary = M.start()
    stranded["field"]["units"][0]["fuel"] = 1
    assert(M.valid(stranded))
    stranded = _move(stranded,M.TRUCK,Vector2i(1,3))
    assert(stranded["status"] == "failed" and stranded["failure"] == "stranded")
    var timeout: Dictionary = M.start()
    for i in range(M.TURN_LIMIT):
        timeout = _next(timeout)
    assert(timeout["status"] == "failed" and timeout["failure"] == "timeout")
    assert(timeout["events_seen"] == ["warning"])
    var dead: Dictionary = M.start()
    dead["field"]["units"][0]["hp"] = 0
    assert(not M.valid(dead))
    dead = _next(dead)
    assert(dead["status"] == "failed" and dead["failure"] == "truck_lost")
    var team: Dictionary = M.start()
    team["field"]["units"][3]["hp"] = 0
    team = _next(team)
    assert(team["status"] == "failed" and team["failure"] == "team_lost")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var copied: Dictionary = _delivery(true)
    var priority: Dictionary = _delivery(false)
    assert(copied["turn"] == priority["turn"]+1)
    _pressure()
    _failure_cases()
    var raw: String = M.encode(copied)
    for i in range(16):
        var data: Dictionary = JSON.parse_string(raw)
        var meta: Dictionary = data["logistics_mission"]
        match i:
            0:
                meta["delivered"] = [M.RECIPIENTS[0],M.RECIPIENTS[0]]
            1:
                meta["decision"] = ""
            2:
                meta["decision"] = "priority"
            3:
                meta["diverted_ammo"] = 1
            4:
                meta["turn"] = 17
            5:
                meta["turn"] = 3.5
            6:
                meta["events_seen"].append("first")
            7:
                meta["status"] = "active"
            8:
                data["field"]["units"][0]["supply_ammo"] += 1
            9:
                data["field"]["units"][0]["supply_fuel"] = 1
            10:
                data["field"]["units"][0]["fuel"] = M.START_FUEL+1
            11:
                data["field"]["units"][0]["pos"] = [2,3]
            12:
                data["field"]["units"][3]["ammo"] = 0
            13:
                data["field"]["units"][4]["fuel"] = 0
            14:
                data["field"]["units"][4]["pos"] = [8,6]
            15:
                data["field"]["units"][5]["pos"] = [9,7]
        assert(M.decode(JSON.stringify(data)).is_empty(),"Malformed C06 checkpoint %d" % i)
    assert(M.decode("").is_empty() and M.decode("{").is_empty())
    print("PASS C06 logistics: real finite truck transfers, copy/priority choice, fuel-backed return, standard combat and five failure paths")
    print("PASS C06 checkpoints: exact roundtrips, 18 malformed payloads, cargo conservation and earned G16 only")
    quit(0)
