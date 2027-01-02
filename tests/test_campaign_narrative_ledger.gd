extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const Evac = preload("res://scripts/core/CampaignEvacuationMission.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const Supply = preload("res://scripts/core/CampaignLogisticsMission.gd")
const EvacStore = preload("res://scripts/core/CampaignEvacuationStore.gd")
const SupplyStore = preload("res://scripts/core/CampaignLogisticsStore.gd")
const C05_ARCHIVE := "user://tarvoka_campaign_c05_completed_v1.json"
const C06_ARCHIVE := "user://tarvoka_campaign_c06_completed_v1.json"

func _step(result: Dictionary) -> Dictionary:
    assert(result["valid"])
    return result["state"]

func _evacuation(road: bool) -> Dictionary:
    var s: Dictionary = Evac.start()
    s = _step(Evac.move(s,"C05_N",Evac.POSTS["north"]))
    s = _step(Evac.capture(s,"C05_N","north"))
    s = _step(Evac.move(s,"C05_S",Evac.POSTS["south"]))
    s = _step(Evac.capture(s,"C05_S","south"))
    s = _step(Evac.choose_route(s,"road" if road else "forest"))
    if road:
        s = _step(Evac.escort(s,Civil.IDS[0],"C05_G",Vector2i(2,4)))
        s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Vector2i(3,4)))
        s = _step(Evac.end_turn(s))
        s = _step(Evac.escort(s,Civil.IDS[0],"C05_G",Evac.EXIT))
        s = _step(Evac.move(s,"C05_R",Vector2i(3,5)))
        s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Vector2i(2,4)))
        s = _step(Evac.end_turn(s))
        s = _step(Evac.move(s,"C05_R",Vector2i(2,5)))
        s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Evac.EXIT))
    else:
        for i in range(3):
            var north: Array = [Vector2i(3,2),Vector2i(2,2),Vector2i(1,2)]
            var south: Array = [Vector2i(3,6),Vector2i(2,6),Vector2i(1,6)]
            var group1: Array = [Vector2i(2,3),Vector2i(1,3),Evac.EXIT]
            var group2: Array = [Vector2i(2,5),Vector2i(1,5),Evac.EXIT]
            if i > 0:
                s = _step(Evac.end_turn(s))
            s = _step(Evac.move(s,"C05_G",north[i]))
            s = _step(Evac.move(s,"C05_R",south[i]))
            s = _step(Evac.escort(s,Civil.IDS[0],"C05_G",group1[i]))
            s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",group2[i]))
    assert(Evac.earned_profiles(s) == ["G02"])
    return s

func _supply(copy: bool) -> Dictionary:
    var s: Dictionary = Supply.start()
    s = _step(Supply.move(s,Supply.TRUCK,Vector2i(4,3)))
    s = _step(Supply.supply(s,Supply.RECIPIENTS[0]))
    if copy:
        s = _step(Supply.end_turn(s))
    s = _step(Supply.decide(s,"copied" if copy else "priority"))
    s = _step(Supply.end_turn(s))
    s = _step(Supply.move(s,Supply.TRUCK,Vector2i(7,3)))
    s = _step(Supply.end_turn(s))
    s = _step(Supply.move(s,Supply.TRUCK,Vector2i(8,4)))
    s = _step(Supply.supply(s,Supply.RECIPIENTS[1]))
    s = _step(Supply.end_turn(s))
    s = _step(Supply.move(s,Supply.TRUCK,Vector2i(5,5)))
    s = _step(Supply.end_turn(s))
    s = _step(Supply.move(s,Supply.TRUCK,Supply.BASE))
    assert(Supply.available_unlocks(s) == ["G16"])
    return s

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    var road: Dictionary = _evacuation(true)
    var forest: Dictionary = _evacuation(false)
    var copied: Dictionary = _supply(true)
    var priority: Dictionary = _supply(false)
    var current: Array = [{},{},Rescue.start(),{},road,copied,{},{},{},{},{},{},{}]
    var archive: Array = [{},{},{},{},forest,priority,{},{},{},{},{},{},{}]
    for chapter in range(current.size(),Ledger.CHAPTER_COUNT):
        current.append({})
        archive.append({})
    var before: Array = [current.duplicate(true),archive.duplicate(true)]
    var result: Dictionary = Ledger.from_states(current,archive)
    assert(result["completed"] == [5,6] and result["flags"] == ["c05_evacuacion_completa","c06_entregas_completadas"])
    assert(result["chapters"][5]["decision"] == {"route":"forest","road_lost":false})
    assert(result["chapters"][6]["decision"] == {"maintenance_record":"priority"})
    assert(result["chapters"][5]["source"] == "archive" and result["chapters"][6]["source"] == "archive")
    assert(result["evidence"]["meridian_integrity"] == ["c06_entregas_completadas"])
    assert(result["evidence"]["transparency"].is_empty())
    assert(Ledger.supply_briefing(road,forest).contains("menos ayuda"))
    assert(Ledger.supply_briefing(forest,road).contains("quedó abierta"))
    result["chapters"][5]["flags"].append("fake")
    result["chapters"][6]["decision"]["maintenance_record"] = "fake"
    assert(current == before[0] and archive == before[1])
    var corrupt: Dictionary = forest.duplicate(true)
    corrupt["events_seen"].clear()
    var fallback: Dictionary = Ledger.record_for(5,road,corrupt)
    assert(fallback["source"] == "current" and "c05_corredor_conservado" in fallback["flags"])
    assert(Ledger.record_for(5,Evac.start(),corrupt).is_empty())
    assert(Ledger.record_for(7,road,forest).is_empty() and Ledger.from_states([],[]).is_empty())
    assert(Ledger.supply_briefing(Evac.start(),{}).is_empty())
    var reverse: Dictionary = Ledger.from_states(archive,current)
    assert("c05_corredor_conservado" in reverse["evidence"]["meridian_integrity"])
    assert(reverse["evidence"]["transparency"] == ["c06_documentos_duplicados"])
    var paths: Array = [EvacStore.DEFAULT_PATH,SupplyStore.DEFAULT_PATH,C05_ARCHIVE,C06_ARCHIVE]
    for path in paths:
        assert(not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".bak"),"Use an isolated empty test profile")
    assert(EvacStore.save(road) and EvacStore.save(forest,C05_ARCHIVE))
    assert(SupplyStore.save(copied) and SupplyStore.save(priority,C06_ARCHIVE))
    var bytes: Array = []
    for path in paths:
        bytes.append(FileAccess.get_file_as_string(path))
    assert(Ledger.snapshot(0)["completed"].is_empty())
    assert(Ledger.snapshot(5)["completed"] == [5])
    var persisted: Dictionary = Ledger.snapshot()
    assert(persisted["completed"] == [5,6] and persisted["flags"] == before_flags())
    assert(persisted["chapters"][5]["source"] == "archive" and persisted["chapters"][6]["source"] == "archive")
    for i in range(paths.size()):
        assert(FileAccess.get_file_as_string(paths[i]) == bytes[i])
        DirAccess.remove_absolute(ProjectSettings.globalize_path(paths[i]))
    # A decodable nonterminal archive must not shadow a completed live slot.
    assert(EvacStore.save(road) and EvacStore.save(Evac.start(),C05_ARCHIVE))
    assert(Ledger.snapshot(5)["chapters"][5]["source"] == "current")
    for path in [EvacStore.DEFAULT_PATH,C05_ARCHIVE]:
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
    print("PASS campaign narrative ledger: real archived choices override replay, invalid archives fall back, evidence categories and read-only disk snapshots")
    quit(0)

func before_flags() -> Array:
    return ["c05_evacuacion_completa","c06_entregas_completadas"]
