extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignEvacuationMission.gd")
const Orders = preload("res://scripts/core/CampaignEvacuationOrders.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const Store = preload("res://scripts/core/CampaignEvacuationStore.gd")
const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const PATH := "user://tarvoka_campaign_c05_test_orders.json"
const OTHER := "user://tarvoka_campaign_c03_test_c05_isolation.json"
var comparisons := 0
var moves := 0
var escorts := 0
var captures := 0
var routes := 0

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
    for id in ["C05_N","C05_S","C05_G","C05_R",M.RIVAL,"MISSING"]:
        var legal: Dictionary = Orders.movement(s,id)
        var choices: Array = Orders.capture_choices(s,id)
        var groups: Array = Orders.escort_groups(s,id)
        for y in range(8):
            for x in range(10):
                var cell := Vector2i(x,y)
                var result: Dictionary = M.move(s,id,cell)
                assert(result["valid"] == legal.has(cell),"Movement parity %s %s" % [id,cell])
                if result["valid"]:
                    assert(result["cost"] == legal[cell])
                    moves += 1
                comparisons += 1
        for group in Civil.IDS:
            var quote: Dictionary = Orders.escort_moves(s,group,id)
            assert((group in groups) == not quote.is_empty())
            for y in range(8):
                for x in range(10):
                    var cell := Vector2i(x,y)
                    var result: Dictionary = M.escort(s,group,id,cell)
                    assert(result["valid"] == quote.has(cell),"Escort parity %s %s %s" % [group,id,cell])
                    if result["valid"]:
                        assert(result["cost"] == quote[cell])
                        escorts += 1
                    comparisons += 1
        for site in ["north","south"]:
            var result: Dictionary = M.capture(s,id,site)
            assert(result["valid"] == (site in choices))
            captures += int(result["valid"])
            comparisons += 1
    var options: Array = Orders.route_choices(s)
    for route in ["road","forest"]:
        var result: Dictionary = M.choose_route(s,route)
        assert(result["valid"] == (route in options))
        routes += int(result["valid"])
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
    var s: Dictionary = _step(initial,M.move(initial,"C05_N",M.POSTS["north"]),true)
    s = _step(s,M.capture(s,"C05_N","north"))
    s = _step(s,M.move(s,"C05_S",M.POSTS["south"]))
    s = _step(s,M.capture(s,"C05_S","south"),true)
    s = _step(s,M.choose_route(s,"forest"),true)
    s = _step(s,M.move(s,"C05_G",Vector2i(3,2)))
    s = _step(s,M.move(s,"C05_R",Vector2i(3,6)))
    s = _step(s,M.escort(s,Civil.IDS[0],"C05_G",Vector2i(2,3)))
    s = _step(s,M.escort(s,Civil.IDS[1],"C05_R",Vector2i(2,5)))
    s = _step(s,M.end_turn(s),true)
    assert(s["pause_turn"] == 1)
    var saved: Dictionary = s.duplicate(true)
    assert(Store.save(saved,PATH))
    _write(PATH,"{")
    assert(Store.load_report(PATH) == {"state":saved,"recovered":true,"exists":true})
    s = _step(saved,M.move(saved,"C05_G",Vector2i(2,2)))
    s = _step(s,M.move(s,"C05_R",Vector2i(2,6)),true)
    s = _step(s,M.escort(s,Civil.IDS[0],"C05_G",Vector2i(1,3)))
    s = _step(s,M.escort(s,Civil.IDS[1],"C05_R",Vector2i(1,5)))
    s = _step(s,M.end_turn(s))
    s = _step(s,M.move(s,"C05_G",Vector2i(1,2)))
    s = _step(s,M.move(s,"C05_R",Vector2i(1,6)))
    s = _step(s,M.escort(s,Civil.IDS[0],"C05_G",M.EXIT),true)
    s = _step(s,M.escort(s,Civil.IDS[1],"C05_R",M.EXIT),true)
    assert(s["status"] == "completed" and M.earned_profiles(s) == ["G02"] and M.available_unlocks(s).is_empty())
    assert(Store.save(s,PATH))
    _write(PATH,"x".repeat(Disk.MAX_BYTES+1))
    assert(Store.load_report(PATH)["state"] == s and Store.load_report(PATH)["recovered"])
    assert(Store.save(initial,PATH))
    var temp_abs: String = ProjectSettings.globalize_path(PATH+".tmp")
    assert(DirAccess.make_dir_absolute(temp_abs) == OK)
    assert(not Store.save(s,PATH) and Store.load(PATH) == initial)
    assert(DirAccess.remove_absolute(temp_abs) == OK)
    for path in ["user://tarvoka_campaign_c05_.json","user://tarvoka_campaign_c05_../x.json",OTHER]:
        assert(not Store.save(initial,path) and Store.load(path).is_empty())
    assert(FileAccess.get_file_as_string(OTHER) == other)
    assert(comparisons == 11632 and moves > 0 and escorts > 0 and captures > 0 and routes == 2)
    _cleanup()
    print("PASS C05 orders: %d previews, %d moves, %d escorts, %d captures, %d route options" % [comparisons,moves,escorts,captures,routes])
    print("PASS C05 disk: exact resume, three-turn forest evacuation, corrupt/oversized recovery, failed-write preservation and prior chapter isolation")
    quit(0)
