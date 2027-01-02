extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignRescueMission.gd")
const Store = preload("res://scripts/core/CampaignRescueStore.gd")
const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const Recon = preload("res://scripts/core/CampaignReconMission.gd")

const PATH := "user://tarvoka_campaign_c03_test_store.json"
const OTHER := "user://tarvoka_campaign_c02_test_isolation.json"

var comparisons := 0
var legal_moves := 0
var legal_sites := 0

func _cleanup() -> void:
    for path in [PATH,OTHER]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _write(path: String, raw: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string(raw)
    file.close()

func _verify_preview(state: Dictionary) -> void:
    var frozen: Dictionary = state.duplicate(true)
    for id in ["C03_E1","C03_E2","C03_G1","C03_G2","MISSING"]:
        var route: Dictionary = M.reachable(state,id)
        for y in range(8):
            for x in range(10):
                var cell := Vector2i(x,y)
                var move: Dictionary = M.move(state,id,cell)
                assert(route.has(cell) == move["valid"],"Preview mismatch: %s %s" % [id,cell])
                if move["valid"]:
                    assert(route[cell] == move["cost"])
                    legal_moves += 1
                comparisons += 1
        for action in ["substation","hospital","archive","evacuation","UNKNOWN"]:
            var result: Dictionary = M.perform_site_action(state,id,action)
            assert(result["valid"] == (M.site_action(state,id) == action))
            if result["valid"]:
                legal_sites += 1
            comparisons += 1
        route.clear()
    assert(state == frozen)

func _advance(state: Dictionary, result: Dictionary) -> Dictionary:
    assert(result["valid"] and M.valid(result["state"]))
    var next: Dictionary = result["state"]
    assert(state != next)
    assert(Store.save(next,PATH) and Store.load(PATH) == next)
    _verify_preview(next)
    return next

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    _cleanup()
    var initial: Dictionary = M.start()
    assert(Store.load_report(PATH) == {"state":{},"recovered":false,"exists":false})
    var recon: Dictionary = Recon.start()
    _write(OTHER,Recon.encode(recon))
    var other_before: String = FileAccess.get_file_as_string(OTHER)
    assert(not Store.save(recon,PATH) and not Store.save(initial,OTHER))
    assert(Store.load(OTHER).is_empty())
    for path in ["user://tarvoka_campaign_c03_../x.json","user://tarvoka_campaign_c03_.json",
            "user://tarvoka_campaign_c03_test.json.bak","user://tarvoka_campaign_c01_v1.json",
            "user://tarvoka_battle_v1.json","user://tarvoka_campaign_c03_a.b.json"]:
        assert(not Store.save(initial,path) and Store.load(path).is_empty())
    assert(not Disk.valid_path(PATH,"c01"))
    assert(Store.save(initial,PATH))
    _verify_preview(initial)
    var state: Dictionary = _advance(initial,M.move(initial,"C03_E1",Vector2i(3,3)))
    var first_move: Dictionary = state.duplicate(true)
    assert(Store.load(PATH+".bak").is_empty())
    _write(PATH,"{")
    var recovered: Dictionary = Store.load_report(PATH)
    assert(recovered["recovered"] and recovered["state"] == initial)
    assert(Store.save(first_move,PATH) and Store.load(PATH) == first_move)
    assert(Recon.decode(FileAccess.get_file_as_string(OTHER)) == recon)
    state = _advance(state,M.move(state,"C03_E2",Vector2i(4,5)))
    state = _advance(state,M.move(state,"C03_G1",Vector2i(3,5)))
    state = _advance(state,M.move(state,"C03_G2",Vector2i(5,2)))
    state = _advance(state,M.end_turn(state))
    state = _advance(state,M.move(state,"C03_E1",M.SUBSTATION))
    state = _advance(state,M.move(state,"C03_E2",M.HOSPITAL))
    assert(M.site_action(state,"C03_E2").is_empty())
    state = _advance(state,M.perform_site_action(state,"C03_E1","substation"))
    assert(M.site_action(state,"C03_E2") == "hospital")
    state = _advance(state,M.perform_site_action(state,"C03_E2","hospital"))
    state = _advance(state,M.move(state,"C03_G1",Vector2i(5,5)))
    state = _advance(state,M.move(state,"C03_G2",M.ARCHIVE))
    state = _advance(state,M.perform_site_action(state,"C03_G2","archive"))
    state = _advance(state,M.end_turn(state))
    state = _advance(state,M.move(state,"C03_G1",M.EVACUATION))
    state = _advance(state,M.perform_site_action(state,"C03_G1","evacuation"))
    assert(state["status"] == "completed" and M.narrative_flags(state).size() == 3)
    assert(Store.save(state,PATH))
    # Bound oversized primary, then recover the valid completed backup.
    _write(PATH,"x".repeat(Disk.MAX_BYTES+1))
    recovered = Store.load_report(PATH)
    assert(recovered["recovered"] and recovered["state"] == state)
    assert(Store.save(initial,PATH) and Store.load(PATH) == initial)
    assert(FileAccess.get_file_as_string(OTHER) == other_before)
    var invalid: Dictionary = initial.duplicate(true)
    invalid["turn"] = 99
    assert(not Store.save(invalid,PATH) and Store.load(PATH) == initial)
    # Simulate an unopenable temp path. Prior validated primary must survive.
    var temp_abs: String = ProjectSettings.globalize_path(PATH+".tmp")
    assert(DirAccess.make_dir_absolute(temp_abs) == OK)
    assert(not Store.save(first_move,PATH) and Store.load(PATH) == initial)
    assert(DirAccess.remove_absolute(temp_abs) == OK)
    _cleanup()
    assert(comparisons == 6800 and legal_moves > 0 and legal_sites > 0)
    print("PASS C03 presentation parity: %d exact movement/site previews, %d legal moves, %d legal site actions" % [comparisons,legal_moves,legal_sites])
    print("PASS C03 disk checkpoints: validated resume, corrupt/oversized recovery, isolated namespace and failed-write preservation")
    quit(0)
