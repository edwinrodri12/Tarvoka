extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const M = preload("res://scripts/core/CampaignReconMission.gd")
const Store = preload("res://scripts/core/CampaignReconStore.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const PATH := "user://tarvoka_campaign_c02_test_shared_disk.json"
const OTHER := "user://tarvoka_campaign_c03_test_shared_disk.json"

func _cleanup() -> void:
    for path in [PATH,OTHER]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _write(path: String,raw: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string(raw)
    file.close()

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    _cleanup()
    var initial: Dictionary = M.start()
    var first: Dictionary = M.move(initial,"C02_S1",Vector2i(4,3))["state"]
    assert(M.valid(first))
    # Simulate files written by the released V1 store: no new wire envelope,
    # migration marker, renamed file or metadata mutation is permitted.
    var old_wire: String = M.encode(first)
    _write(PATH,old_wire)
    _write(PATH+".bak",M.encode(initial))
    assert(Store.load(PATH) == first)
    assert(FileAccess.get_file_as_string(PATH) == old_wire)
    var rescue: Dictionary = Rescue.start()
    assert(RescueStore.save(rescue,OTHER))
    var other_before: String = FileAccess.get_file_as_string(OTHER)
    assert(not Store.save(rescue,PATH) and not Store.save(first,OTHER))
    assert(Store.load(OTHER).is_empty())
    assert(Store.save(first,PATH))
    assert(FileAccess.get_file_as_string(PATH) == old_wire)
    _write(PATH,"x".repeat(Store.MAX_BYTES+1))
    assert(Store.load_report(PATH) == {"state":first,"recovered":true,"exists":true})
    assert(Store.save(initial,PATH) and Store.load(PATH) == initial)
    # A failed temporary-file write cannot touch either valid chapter slot.
    var temp_abs: String = ProjectSettings.globalize_path(PATH+".tmp")
    assert(DirAccess.make_dir_absolute(temp_abs) == OK)
    assert(not Store.save(first,PATH) and Store.load(PATH) == initial)
    assert(DirAccess.remove_absolute(temp_abs) == OK)
    _write(PATH,"{")
    assert(Store.load_report(PATH)["state"] == first)
    assert(FileAccess.get_file_as_string(OTHER) == other_before)
    assert(RescueStore.load(OTHER) == rescue)
    for path in ["user://tarvoka_campaign_c02_.json","user://tarvoka_campaign_c02_../x.json",
            "user://tarvoka_campaign_c02_test.json.bak","user://tarvoka_campaign_c02_bad.name.json",OTHER]:
        assert(not Store._valid_path(path) and not Store.save(initial,path) and Store.load(path).is_empty())
    _cleanup()
    print("PASS C02 shared disk: legacy byte parity, oversized/corrupt backup recovery, failed-write preservation and C03 isolation")
    quit(0)
