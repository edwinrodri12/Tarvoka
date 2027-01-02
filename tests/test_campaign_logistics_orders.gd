extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignLogisticsMission.gd")
const Orders = preload("res://scripts/core/CampaignLogisticsOrders.gd")
const Store = preload("res://scripts/core/CampaignLogisticsStore.gd")
const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const PATH := "user://tarvoka_campaign_c06_test_orders.json"
const OTHER := "user://tarvoka_campaign_c03_test_c06_isolation.json"
var comparisons := 0
var moves := 0
var services := 0
var attacks := 0
var decisions := 0
var reserves := 0

func _cleanup() -> void:
    for path in [PATH,OTHER]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _write(path: String,raw: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string(raw)
    file.close()

func _verify(s: Dictionary) -> void:
    var frozen: Dictionary = s.duplicate(true)
    var supply: Dictionary = Orders.supplies(s)
    for id in [M.TRUCK,M.GUARDS[0],M.GUARDS[1],M.RECIPIENTS[0],M.RECIPIENTS[1],M.HOSTILE,"MISSING"]:
        var legal: Dictionary = Orders.movement(s,id)
        for y in range(8):
            for x in range(10):
                var cell := Vector2i(x,y)
                var result: Dictionary = M.move(s,id,cell)
                assert(result["valid"] == legal.has(cell),"Movement parity %s %s" % [id,cell])
                if result["valid"]:
                    assert(result["cost"] == legal[cell])
                    moves += 1
                    if id == M.TRUCK:
                        var advice: Dictionary = Orders.fuel_advice(s,cell)
                        assert(not advice.is_empty() and advice["cost"] == result["cost"])
                        assert(advice["fuel_after"] == result["state"]["field"]["units"][0]["fuel"])
                        assert(advice["return_min"] == M.return_fuel_lower_bound(result["state"]))
                        assert(advice["below_return_min"] == (advice["return_min"] < 0 or advice["fuel_after"] < advice["return_min"]))
                        reserves += 1
                comparisons += 1
        var supplied: Dictionary = M.supply(s,id)
        assert(supplied["valid"] == supply.has(id))
        if supplied["valid"]:
            assert(supply[id]["ammo"] == supplied["ammo"] and supply[id]["fuel"] == supplied["fuel"] and supply[id]["cost"] == 0)
            if id in M.GUARDS:
                assert(supply[id]["risks_delivery"] == (supplied["state"]["failure"] == "insufficient_supplies"))
            else:
                assert(not supply[id]["risks_delivery"])
            services += 1
        var forecast: Dictionary = Orders.attack_preview(s,id)
        var attack: Dictionary = M.attack(s,id,M.HOSTILE)
        assert(not forecast.is_empty() == attack["valid"])
        if attack["valid"]:
            assert(forecast["damage"] == attack["damage"] and forecast["max_counter"] >= attack["counter_damage"])
            attacks += 1
        comparisons += 2
    var choices: Array = Orders.decisions(s)
    for choice in ["copied","priority"]:
        var result: Dictionary = M.decide(s,choice)
        assert(result["valid"] == (choice in choices))
        decisions += int(result["valid"])
        comparisons += 1
    assert(s == frozen)

func _step(s: Dictionary,result: Dictionary,verify: bool = false) -> Dictionary:
    assert(result["valid"] and result["state"] != s and M.valid(result["state"]))
    var next: Dictionary = result["state"]
    assert(Store.save(next,PATH) and Store.load(PATH) == next)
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
    var other: String = FileAccess.get_file_as_string(OTHER)
    assert(not Store.save(initial,OTHER) and not Store.save(rescue,PATH))
    assert(Store.save(initial,PATH))
    _verify(initial)
    var s: Dictionary = _step(initial,M.move(initial,M.TRUCK,Vector2i(4,3)),true)
    s = _step(s,M.supply(s,M.RECIPIENTS[0]),true)
    s = _step(s,M.end_turn(s),true)
    s = _step(s,M.decide(s,"copied"),true)
    var saved: Dictionary = s.duplicate(true)
    assert(Store.save(saved,PATH))
    _write(PATH,"{")
    assert(Store.load_report(PATH) == {"state":saved,"recovered":true,"exists":true})
    s = _step(saved,M.end_turn(saved))
    s = _step(s,M.move(s,M.TRUCK,Vector2i(7,3)),true)
    s = _step(s,M.end_turn(s))
    s = _step(s,M.move(s,M.TRUCK,Vector2i(8,4)),true)
    s = _step(s,M.supply(s,M.RECIPIENTS[1]),true)
    s = _step(s,M.end_turn(s))
    s = _step(s,M.move(s,M.TRUCK,Vector2i(5,5)),true)
    s = _step(s,M.end_turn(s))
    s = _step(s,M.move(s,M.TRUCK,M.BASE),true)
    assert(s["status"] == "completed" and M.available_unlocks(s) == ["G16"])
    assert(s["field"]["units"][0]["fuel"] == 12 and s["field"]["units"][0]["supply_fuel"] == 0)
    var fight: Dictionary = M.move(initial,M.GUARDS[0],Vector2i(5,4))["state"]
    assert(M.valid(fight))
    _verify(fight)
    var empty: Dictionary = fight.duplicate(true)
    empty["field"]["units"][5]["ammo"] = 0
    var spent: Dictionary = fight.duplicate(true)
    spent["field"]["units"][5]["reacted"] = true
    assert(M.valid(empty) and M.valid(spent))
    var forecast: Dictionary = Orders.attack_preview(fight,M.GUARDS[0])
    assert(not forecast.is_empty() and forecast == Orders.attack_preview(empty,M.GUARDS[0]) and forecast == Orders.attack_preview(spent,M.GUARDS[0]))
    assert(M.observed(fight) == M.observed(empty) and M.observed(fight) == M.observed(spent))
    assert(M.attack(empty,M.GUARDS[0],M.HOSTILE)["counter_damage"] == 0)
    assert(M.attack(spent,M.GUARDS[0],M.HOSTILE)["counter_damage"] == 0)
    var shortage: Dictionary = initial.duplicate(true)
    shortage["field"]["units"][1]["ammo"] = 3
    assert(M.valid(shortage))
    _verify(shortage)
    assert(Orders.supplies(shortage)[M.GUARDS[0]]["risks_delivery"])
    var risk: Dictionary = Orders.fuel_advice(initial,Vector2i(5,4))
    assert(not risk.is_empty() and risk["in_hostile_range"])
    assert(Store.save(s,PATH))
    _write(PATH,"x".repeat(Disk.MAX_BYTES+1))
    assert(Store.load_report(PATH)["state"] == s and Store.load_report(PATH)["recovered"])
    assert(Store.save(initial,PATH))
    var temp_abs: String = ProjectSettings.globalize_path(PATH+".tmp")
    assert(DirAccess.make_dir_absolute(temp_abs) == OK)
    assert(not Store.save(s,PATH) and Store.load(PATH) == initial)
    assert(DirAccess.remove_absolute(temp_abs) == OK)
    for path in ["user://tarvoka_campaign_c06_.json","user://tarvoka_campaign_c06_../x.json",OTHER]:
        assert(not Store.save(initial,path) and Store.load(path).is_empty())
    assert(FileAccess.get_file_as_string(OTHER) == other)
    assert(comparisons == 6912 and moves > 0 and services > 0 and attacks > 0 and decisions > 0 and reserves > 0)
    _cleanup()
    print("PASS C06 orders: %d previews, %d moves, %d supplies, %d attacks, %d decisions, %d fuel advisories; hidden-resource invariance" % [comparisons,moves,services,attacks,decisions,reserves])
    print("PASS C06 disk: six-turn delivery, exact resume, corrupt/oversized recovery, failed-write preservation and prior chapter isolation")
    quit(0)
