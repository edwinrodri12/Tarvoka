extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignConvoyMission.gd")
const Orders = preload("res://scripts/core/CampaignConvoyOrders.gd")
const Store = preload("res://scripts/core/CampaignConvoyStore.gd")
const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const PATH := "user://tarvoka_campaign_c04_test_orders.json"
const OTHER := "user://tarvoka_campaign_c03_test_c04_isolation.json"
var comparisons := 0
var legal_moves := 0
var legal_escorts := 0
var legal_sites := 0
var legal_attacks := 0

func _cleanup() -> void:
    for path in [PATH,OTHER]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _write(path: String,raw: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string(raw)
    file.close()

func _verify(state: Dictionary) -> void:
    var frozen: Dictionary = state.duplicate(true)
    for id in ["C04_P1","C04_G1","C04_G2",M.HOSTILE,"MISSING"]:
        var move: Dictionary = Orders.movement(state,id)
        var escort: Dictionary = Orders.escort_moves(state,id)
        var inspect: Array = Orders.inspections(state,id)
        for y in range(8):
            for x in range(10):
                var cell := Vector2i(x,y)
                var moved: Dictionary = M.move(state,id,cell)
                var escorted: Dictionary = M.escort(state,id,cell)
                assert(move.has(cell) == moved["valid"],"Movement preview mismatch %s %s" % [id,cell])
                assert(escort.has(cell) == escorted["valid"],"Escort preview mismatch %s %s" % [id,cell])
                if moved["valid"]:
                    assert(move[cell] == moved["cost"])
                    legal_moves += 1
                if escorted["valid"]:
                    assert(escort[cell] == escorted["cost"])
                    legal_escorts += 1
                comparisons += 2
        for site in ["truck","last_signal","record","neutral"]:
            var inspected: Dictionary = M.inspect(state,id,site)
            assert((site in inspect) == inspected["valid"])
            legal_sites += int(inspected["valid"])
            comparisons += 1
        var attack: Dictionary = Orders.attack_preview(state,id)
        var actual: Dictionary = M.attack(state,id,M.HOSTILE)
        assert(not attack.is_empty() == actual["valid"])
        if actual["valid"]:
            assert(attack["target"] == M.HOSTILE and attack["damage"] == actual["damage"])
            assert(attack["max_counter"] >= actual["counter_damage"])
            legal_attacks += 1
        comparisons += 1
    assert(state == frozen)

func _advance(state: Dictionary,result: Dictionary,verify: bool = false) -> Dictionary:
    assert(result["valid"] and result["state"] != state)
    var next: Dictionary = result["state"]
    assert(M.valid(next) and Store.save(next,PATH) and Store.load(PATH) == next)
    if verify:
        _verify(next)
    return next

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    _cleanup()
    var initial: Dictionary = M.start()
    assert(Store.load_report(PATH) == {"state":{},"recovered":false,"exists":false})
    var rescue: Dictionary = Rescue.start()
    assert(RescueStore.save(rescue,OTHER))
    var before: String = FileAccess.get_file_as_string(OTHER)
    assert(not Store.save(initial,OTHER) and not Store.save(rescue,PATH))
    assert(Store.save(initial,PATH))
    _verify(initial)
    var s: Dictionary = _advance(initial,M.move(initial,"C04_P1",Vector2i(3,3)))
    s = _advance(s,M.inspect(s,"C04_P1","truck"),true)
    s = _advance(s,M.move(s,"C04_G2",Vector2i(5,2)))
    s = _advance(s,M.move(s,"C04_G1",Vector2i(3,5)))
    s = _advance(s,M.inspect(s,"C04_G1","neutral"))
    s = _advance(s,M.end_turn(s))
    s = _advance(s,M.move(s,"C04_P1",Vector2i(6,3)))
    s = _advance(s,M.move(s,"C04_G2",Vector2i(7,3)),true)
    s = _advance(s,M.inspect(s,"C04_P1","last_signal"),true)
    s = _advance(s,M.inspect(s,"C04_G2","record"),true)
    var saved: Dictionary = s.duplicate(true)
    assert(Store.save(saved,PATH))
    _write(PATH,"{")
    assert(Store.load_report(PATH) == {"state":saved,"recovered":true,"exists":true})
    s = _advance(saved,M.end_turn(saved),true)
    # Both private enemy states have the same public view/forecast. The
    # actual committed reaction changes only when ammunition permits it.
    var combat_state: Dictionary = M.move(s,"C04_P1",Vector2i(6,4))["state"]
    assert(M.valid(combat_state))
    _verify(combat_state)
    var empty: Dictionary = combat_state.duplicate(true)
    empty["field"]["units"][3]["ammo"] = 0
    var spent: Dictionary = combat_state.duplicate(true)
    spent["field"]["units"][3]["reacted"] = true
    assert(M.valid(empty) and M.valid(spent))
    assert(M.observed(combat_state) == M.observed(empty) and M.observed(combat_state) == M.observed(spent))
    var forecast: Dictionary = Orders.attack_preview(combat_state,"C04_P1")
    assert(not forecast.is_empty() and forecast == Orders.attack_preview(empty,"C04_P1") and forecast == Orders.attack_preview(spent,"C04_P1"))
    assert(M.attack(empty,"C04_P1",M.HOSTILE)["counter_damage"] == 0)
    assert(M.attack(spent,"C04_P1",M.HOSTILE)["counter_damage"] == 0)
    s = _advance(s,M.move(s,"C04_P1",Vector2i(6,2)))
    # Alternate legal six-order route through the north rather than the
    # eight-order path in the core fixture. Both satisfy the same rules.
    var route: Array = [
        [Vector2i(6,4),Vector2i(6,3)],
        [Vector2i(6,4),Vector2i(5,3)],
        [Vector2i(6,3),Vector2i(4,3)],
        [Vector2i(4,2),Vector2i(3,2)],
        [Vector2i(3,3),Vector2i(2,3)],
        [Vector2i(2,4),Vector2i(1,4)]
    ]
    for i in range(route.size()):
        if i > 0:
            s = _advance(s,M.end_turn(s))
        if s["field"]["units"][2]["pos"] != route[i][0]:
            s = _advance(s,M.move(s,"C04_G2",route[i][0]))
        assert(Orders.escort_moves(s,"C04_G2").has(route[i][1]))
        _verify(s)
        s = _advance(s,M.escort(s,"C04_G2",route[i][1]))
    assert(s["turn"] == 8 and s["status"] == "completed" and M.narrative_flags(s).size() == 2)
    _verify(s)
    assert(Store.save(s,PATH))
    _write(PATH,"x".repeat(Disk.MAX_BYTES+1))
    assert(Store.load_report(PATH)["state"] == s and Store.load_report(PATH)["recovered"])
    assert(Store.save(initial,PATH))
    var temp_abs: String = ProjectSettings.globalize_path(PATH+".tmp")
    assert(DirAccess.make_dir_absolute(temp_abs) == OK)
    assert(not Store.save(s,PATH) and Store.load(PATH) == initial)
    assert(DirAccess.remove_absolute(temp_abs) == OK)
    assert(FileAccess.get_file_as_string(OTHER) == before)
    for path in ["user://tarvoka_campaign_c04_.json","user://tarvoka_campaign_c04_../x.json",OTHER]:
        assert(not Store.save(initial,path) and Store.load(path).is_empty())
    assert(comparisons == 11550 and legal_moves > 0 and legal_escorts > 0 and legal_sites > 0 and legal_attacks > 0)
    _cleanup()
    print("PASS C04 orders: %d previews, %d moves, %d escorts, %d inspections, %d attacks; hidden-resource forecast invariant" % [comparisons,legal_moves,legal_escorts,legal_sites,legal_attacks])
    print("PASS C04 disk: 8-turn alternate rescue, exact resume, corrupt/oversized recovery, failed-write preservation and C03 isolation")
    quit(0)
