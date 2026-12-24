extends RefCounted
class_name TarvokaCampaignAccess

const First = preload("res://scripts/core/CampaignMission.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const ReconStore = preload("res://scripts/core/CampaignReconStore.gd")
const Recon = preload("res://scripts/core/CampaignReconMission.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const Convoy = preload("res://scripts/core/CampaignConvoyMission.gd")
const ConvoyStore = preload("res://scripts/core/CampaignConvoyStore.gd")
const Evacuation = preload("res://scripts/core/CampaignEvacuationMission.gd")
const EvacuationStore = preload("res://scripts/core/CampaignEvacuationStore.gd")
const Supply = preload("res://scripts/core/CampaignLogisticsMission.gd")
const SupplyStore = preload("res://scripts/core/CampaignLogisticsStore.gd")
const Harbor = preload("res://scripts/core/CampaignHarborMission.gd")
const HarborStore = preload("res://scripts/core/CampaignHarborStore.gd")
const Pass = preload("res://scripts/core/CampaignPassMission.gd")
const PassStore = preload("res://scripts/core/CampaignPassStore.gd")
const Depot = preload("res://scripts/core/CampaignDepotMission.gd")
const DepotStore = preload("res://scripts/core/CampaignDepotStore.gd")
const Crossing = preload("res://scripts/core/CampaignCrossingMission.gd")
const CrossingStore = preload("res://scripts/core/CampaignCrossingStore.gd")
const Bridge = preload("res://scripts/core/CampaignBridgeMission.gd")
const BridgeStore = preload("res://scripts/core/CampaignBridgeStore.gd")
const Valley = preload("res://scripts/core/CampaignValleyMission.gd")
const ValleyStore = preload("res://scripts/core/CampaignValleyStore.gd")
const Refinery = preload("res://scripts/core/CampaignRefineryMission.gd")
const RefineryStore = preload("res://scripts/core/CampaignRefineryStore.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const Progression = preload("res://scripts/core/CampaignProgression.gd")
const Help = preload("res://scripts/core/CampaignHelp.gd")
const C13_ARCHIVE := "user://tarvoka_campaign_c13_completed_v1.json"
const C12_ARCHIVE := "user://tarvoka_campaign_c12_completed_v1.json"
const C11_ARCHIVE := "user://tarvoka_campaign_c11_completed_v1.json"
const C10_ARCHIVE := "user://tarvoka_campaign_c10_completed_v1.json"
const C09_ARCHIVE := "user://tarvoka_campaign_c09_completed_v1.json"
const C08_ARCHIVE := "user://tarvoka_campaign_c08_completed_v1.json"
const C07_ARCHIVE := "user://tarvoka_campaign_c07_completed_v1.json"
const C06_ARCHIVE := "user://tarvoka_campaign_c06_completed_v1.json"
const C05_ARCHIVE := "user://tarvoka_campaign_c05_completed_v1.json"
const C01_ARCHIVE := "user://tarvoka_campaign_c01_completed_v1.json"
const C02_ARCHIVE := "user://tarvoka_campaign_c02_completed_v1.json"
const C03_ARCHIVE := "user://tarvoka_campaign_c03_completed_v1.json"
const C04_ARCHIVE := "user://tarvoka_campaign_c04_completed_v1.json"

# Archive the completed checkpoint separately from the replay slot. No
# changes to normal skirmish progression, no flags granted by menu clicks.
static func remember_c01(state: Dictionary, archive: String = C01_ARCHIVE) -> bool:
    if First.available_unlocks(state) != ["G01"]:
        return false
    var existing: Dictionary = FirstStore.load(archive)
    if First.available_unlocks(existing) == ["G01"]:
        return true
    return FirstStore.save(state,archive)

static func remember_c02(state: Dictionary, archive: String = C02_ARCHIVE) -> bool:
    if Recon.available_unlocks(state) != ["G03"]:
        return false
    if Recon.available_unlocks(ReconStore.load(archive)) == ["G03"]:
        return true
    return ReconStore.save(state,archive)

# A replay, failure, or corrupt current slot must not remove an earned
# introduction. Only a validated completed mission can satisfy this gate.
static func has_completed_c02(c02: String = ReconStore.DEFAULT_PATH,
        completion: String = C02_ARCHIVE) -> bool:
    return Recon.available_unlocks(ReconStore.load(c02)) == ["G03"] or \
        Recon.available_unlocks(ReconStore.load(completion)) == ["G03"]

static func can_start_c02(c01: String = FirstStore.DEFAULT_PATH,
        c02: String = ReconStore.DEFAULT_PATH, archive: String = C01_ARCHIVE,
        completion: String = C02_ARCHIVE) -> bool:
    if Help.passed(1):
        return true
    if not ReconStore.load(c02).is_empty() or has_completed_c02(c02,completion):
        return true # Existing progress or an earned completion can be replayed.
    return First.available_unlocks(FirstStore.load(c01)) == ["G01"] or \
        First.available_unlocks(FirstStore.load(archive)) == ["G01"]

# Keep the first actual completed rescue as the narrative record. Replays
# do not silently replace the original optional-archive decision.
static func remember_c03(state: Dictionary, archive: String = C03_ARCHIVE) -> bool:
    if Rescue.available_unlocks(state) != ["G05"]:
        return false
    if Rescue.available_unlocks(RescueStore.load(archive)) == ["G05"]:
        return true
    return RescueStore.save(state,archive)

static func has_completed_c03(c03: String = RescueStore.DEFAULT_PATH,
        completion: String = C03_ARCHIVE) -> bool:
    return Rescue.available_unlocks(RescueStore.load(c03)) == ["G05"] or \
        Rescue.available_unlocks(RescueStore.load(completion)) == ["G05"]

static func can_start_c03(c02: String = ReconStore.DEFAULT_PATH,
        completion_c02: String = C02_ARCHIVE, c03: String = RescueStore.DEFAULT_PATH,
        completion_c03: String = C03_ARCHIVE) -> bool:
    if Help.passed(2):
        return true
    if not RescueStore.load(c03).is_empty() or has_completed_c03(c03,completion_c03):
        return true
    return has_completed_c02(c02,completion_c02)

static func remember_c04(state: Dictionary, archive: String = C04_ARCHIVE) -> bool:
    if Convoy.available_unlocks(state) != ["G04"]:
        return false
    if Convoy.available_unlocks(ConvoyStore.load(archive)) == ["G04"]:
        return true
    return ConvoyStore.save(state,archive)

static func has_completed_c04(c04: String = ConvoyStore.DEFAULT_PATH,
        completion: String = C04_ARCHIVE) -> bool:
    return Convoy.available_unlocks(ConvoyStore.load(c04)) == ["G04"] or \
        Convoy.available_unlocks(ConvoyStore.load(completion)) == ["G04"]

static func can_start_c04(c03: String = RescueStore.DEFAULT_PATH,
        completion_c03: String = C03_ARCHIVE, c04: String = ConvoyStore.DEFAULT_PATH,
        completion_c04: String = C04_ARCHIVE) -> bool:
    if Help.passed(3):
        return true
    if not ConvoyStore.load(c04).is_empty() or has_completed_c04(c04,completion_c04):
        return true
    return has_completed_c03(c03,completion_c03)

static func remember_c05(state: Dictionary, archive: String = C05_ARCHIVE) -> bool:
    if Evacuation.earned_profiles(state) != ["G02"]:
        return false
    if Evacuation.earned_profiles(EvacuationStore.load(archive)) == ["G02"]:
        return true
    return EvacuationStore.save(state,archive)

static func has_completed_c05(c05: String = EvacuationStore.DEFAULT_PATH,
        completion: String = C05_ARCHIVE) -> bool:
    return Evacuation.earned_profiles(EvacuationStore.load(c05)) == ["G02"] or \
        Evacuation.earned_profiles(EvacuationStore.load(completion)) == ["G02"]

static func can_start_c05(c04: String = ConvoyStore.DEFAULT_PATH,
        completion_c04: String = C04_ARCHIVE, c05: String = EvacuationStore.DEFAULT_PATH,
        completion_c05: String = C05_ARCHIVE) -> bool:
    if Help.passed(4):
        return true
    if not EvacuationStore.load(c05).is_empty() or has_completed_c05(c05,completion_c05):
        return true
    return has_completed_c04(c04,completion_c04)

static func remember_c06(state: Dictionary, archive: String = C06_ARCHIVE) -> bool:
    if Supply.available_unlocks(state) != ["G16"]:
        return false
    if Supply.available_unlocks(SupplyStore.load(archive)) == ["G16"]:
        return true
    return SupplyStore.save(state,archive)

static func has_completed_c06(c06: String = SupplyStore.DEFAULT_PATH,
        completion: String = C06_ARCHIVE) -> bool:
    return Supply.available_unlocks(SupplyStore.load(c06)) == ["G16"] or \
        Supply.available_unlocks(SupplyStore.load(completion)) == ["G16"]

static func can_start_c06(c05: String = EvacuationStore.DEFAULT_PATH,
        completion_c05: String = C05_ARCHIVE, c06: String = SupplyStore.DEFAULT_PATH,
        completion_c06: String = C06_ARCHIVE) -> bool:
    if Help.passed(5):
        return true
    if not SupplyStore.load(c06).is_empty() or has_completed_c06(c06,completion_c06):
        return true
    return has_completed_c05(c05,completion_c05)

static func remember_c07(state: Dictionary, archive: String = C07_ARCHIVE) -> bool:
    if Harbor.available_unlocks(state) != ["M01"]:
        return false
    if Harbor.available_unlocks(HarborStore.load(archive)) == ["M01"]:
        return true
    return HarborStore.save(state,archive)

static func can_start_c07(c06: String = SupplyStore.DEFAULT_PATH,
        completion_c06: String = C06_ARCHIVE, c07: String = HarborStore.DEFAULT_PATH,
        completion_c07: String = C07_ARCHIVE) -> bool:
    if Help.passed(6):
        return true
    return not HarborStore.load(c07).is_empty() or has_completed_c07(c07,completion_c07) or has_completed_c06(c06,completion_c06)

static func has_completed_c07(c07: String = HarborStore.DEFAULT_PATH,
        completion: String = C07_ARCHIVE) -> bool:
    return Harbor.available_unlocks(HarborStore.load(c07)) == ["M01"] or \
        Harbor.available_unlocks(HarborStore.load(completion)) == ["M01"]

static func remember_c08(state: Dictionary, archive: String = C08_ARCHIVE) -> bool:
    if Pass.available_unlocks(state) != ["G06"]:
        return false
    if Pass.available_unlocks(PassStore.load(archive)) == ["G06"]:
        return true
    return PassStore.save(state,archive)

static func can_start_c08(c07: String = HarborStore.DEFAULT_PATH,
        completion_c07: String = C07_ARCHIVE, c08: String = PassStore.DEFAULT_PATH,
        completion_c08: String = C08_ARCHIVE) -> bool:
    if Help.passed(7):
        return true
    return not PassStore.load(c08).is_empty() or has_completed_c08(c08,completion_c08) or has_completed_c07(c07,completion_c07)

static func has_completed_c08(c08: String = PassStore.DEFAULT_PATH,
        completion: String = C08_ARCHIVE) -> bool:
    return Pass.available_unlocks(PassStore.load(c08)) == ["G06"] or \
        Pass.available_unlocks(PassStore.load(completion)) == ["G06"]

static func remember_c09(state: Dictionary, archive: String = C09_ARCHIVE) -> bool:
    if Depot.available_unlocks(state) != ["G11"]:
        return false
    if Depot.available_unlocks(DepotStore.load(archive)) == ["G11"]:
        return true
    return DepotStore.save(state,archive)

static func can_start_c09(c08: String = PassStore.DEFAULT_PATH,
        completion_c08: String = C08_ARCHIVE, c09: String = DepotStore.DEFAULT_PATH,
        completion_c09: String = C09_ARCHIVE) -> bool:
    if Help.passed(8):
        return true
    return not DepotStore.load(c09).is_empty() or has_completed_c09(c09,completion_c09) or has_completed_c08(c08,completion_c08)

static func has_completed_c09(c09: String = DepotStore.DEFAULT_PATH,
        completion: String = C09_ARCHIVE) -> bool:
    return Depot.available_unlocks(DepotStore.load(c09)) == ["G11"] or \
        Depot.available_unlocks(DepotStore.load(completion)) == ["G11"]

static func remember_c10(state: Dictionary, archive: String = C10_ARCHIVE) -> bool:
    if not Crossing.completed(state):
        return false
    return Crossing.completed(CrossingStore.load(archive)) or CrossingStore.save(state,archive)

static func can_start_c10(c09: String = DepotStore.DEFAULT_PATH,
        completion_c09: String = C09_ARCHIVE, c10: String = CrossingStore.DEFAULT_PATH,
        completion_c10: String = C10_ARCHIVE) -> bool:
    if Help.passed(9):
        return true
    return not CrossingStore.load(c10).is_empty() or has_completed_c10(c10,completion_c10) or has_completed_c09(c09,completion_c09)

static func has_completed_c10(c10: String = CrossingStore.DEFAULT_PATH,
        completion: String = C10_ARCHIVE) -> bool:
    return Crossing.completed(CrossingStore.load(c10)) or Crossing.completed(CrossingStore.load(completion))

static func remember_c11(state: Dictionary, archive: String = C11_ARCHIVE) -> bool:
    if Bridge.available_unlocks(state) != ["G07"]:
        return false
    if Bridge.available_unlocks(BridgeStore.load(archive)) == ["G07"]:
        return true
    return BridgeStore.save(state,archive)

static func can_start_c11(c10: String = CrossingStore.DEFAULT_PATH,
        completion_c10: String = C10_ARCHIVE, c11: String = BridgeStore.DEFAULT_PATH,
        completion_c11: String = C11_ARCHIVE) -> bool:
    if Help.passed(10):
        return true
    return not BridgeStore.load(c11).is_empty() or has_completed_c11(c11,completion_c11) or has_completed_c10(c10,completion_c10)

static func has_completed_c11(c11: String = BridgeStore.DEFAULT_PATH,
        completion: String = C11_ARCHIVE) -> bool:
    return Bridge.available_unlocks(BridgeStore.load(c11)) == ["G07"] or \
        Bridge.available_unlocks(BridgeStore.load(completion)) == ["G07"]

static func remember_c12(state: Dictionary, archive: String = C12_ARCHIVE) -> bool:
    if Valley.earned_profiles(state) != ["G08"]:
        return false
    if Valley.earned_profiles(ValleyStore.load(archive)) == ["G08"]:
        return true
    return ValleyStore.save(state,archive)

static func can_start_c12(c11: String = BridgeStore.DEFAULT_PATH,
        completion_c11: String = C11_ARCHIVE, c12: String = ValleyStore.DEFAULT_PATH,
        completion_c12: String = C12_ARCHIVE) -> bool:
    if Help.passed(11):
        return true
    return not ValleyStore.load(c12).is_empty() or has_completed_c12(c12,completion_c12) or has_completed_c11(c11,completion_c11)

static func has_completed_c12(c12: String = ValleyStore.DEFAULT_PATH,
        completion: String = C12_ARCHIVE) -> bool:
    return Valley.earned_profiles(ValleyStore.load(c12)) == ["G08"] or \
        Valley.earned_profiles(ValleyStore.load(completion)) == ["G08"]

static func remember_c13(state: Dictionary, archive: String = C13_ARCHIVE) -> bool:
    if Refinery.earned_profiles(state) != ["G09"]:
        return false
    if Refinery.earned_profiles(RefineryStore.load(archive)) == ["G09"]:
        return true
    return RefineryStore.save(state,archive)

static func can_start_c13(c12: String = ValleyStore.DEFAULT_PATH,
        completion_c12: String = C12_ARCHIVE, c13: String = RefineryStore.DEFAULT_PATH,
        completion_c13: String = C13_ARCHIVE) -> bool:
    if Help.passed(12):
        return true
    return not RefineryStore.load(c13).is_empty() or has_completed_c13(c13,completion_c13) or has_completed_c12(c12,completion_c12)

static func has_completed_c13(c13: String = RefineryStore.DEFAULT_PATH,
        completion: String = C13_ARCHIVE) -> bool:
    return Refinery.earned_profiles(RefineryStore.load(c13)) == ["G09"] or \
        Refinery.earned_profiles(RefineryStore.load(completion)) == ["G09"]

static func remember_scenario(chapter: int, state: Dictionary, archive: String = "") -> bool:
    if not Catalog.completed(chapter,state):
        return false
    var storage := ScenarioStore.new(chapter)
    var path: String = storage.archive_path() if archive.is_empty() else archive
    return Catalog.completed(chapter,storage.load(path)) or storage.save(state,path)

static func can_start_scenario(chapter: int, current: String = "", archive: String = "",
        previous: String = "", previous_archive: String = "") -> bool:
    if Catalog.entry(chapter).is_empty():
        return false
    if Help.passed(chapter-1):
        return true
    var storage := ScenarioStore.new(chapter)
    var archived: String = storage.archive_path() if archive.is_empty() else archive
    if not storage.load(current).is_empty() or Catalog.completed(chapter,storage.load(archived)):
        return true
    if chapter == Catalog.FIRST_CHAPTER:
        return has_completed_c13(
            RefineryStore.DEFAULT_PATH if previous.is_empty() else previous,
            C13_ARCHIVE if previous_archive.is_empty() else previous_archive)
    var prerequisite := ScenarioStore.new(chapter-1)
    var previous_completed: String = prerequisite.archive_path() if previous_archive.is_empty() else previous_archive
    return Catalog.completed(chapter-1,prerequisite.load(previous)) or Catalog.completed(chapter-1,prerequisite.load(previous_completed))

static func scenario_scene(chapter: int) -> String:
    return Catalog.entry(chapter)["scene"] if can_start_scenario(chapter) else ""

# Read-only campaign presentation, based exclusively on validated checkpoints.
# Planned introductions in CampaignProgression are not earned awards.
static func progress_snapshot() -> Dictionary:
    return _progress_window(1,Progression.CHAPTER_COUNT)

# Include the previous chapter for the gate at each act boundary. The map
# needs no later saves and reads each displayed status only once.
static func act_status(act: int) -> Dictionary:
    var first := clampi(act,0,4)*10+1
    return _progress_window(maxi(1,first-1),first+9)["status"]

static func _progress_window(first: int, last: int) -> Dictionary:
    var progress := {"completed":[],"earned":[],"earned_profiles":[],"status":{}}
    if first < Catalog.FIRST_CHAPTER:
        progress = _legacy_progress()
    var completed: Array = progress["completed"]
    var statuses: Dictionary = progress["status"]
    for chapter in range(maxi(first,Catalog.FIRST_CHAPTER),mini(last,Catalog.LAST_CHAPTER)+1):
        var storage := ScenarioStore.new(chapter)
        var archived: Dictionary = storage.load(storage.archive_path())
        var done := Catalog.completed(chapter,archived)
        var live: Dictionary = {} if done else storage.load()
        if done or Catalog.completed(chapter,live):
            completed.append(chapter)
            var award: Dictionary = Progression.introductions(chapter)
            progress["earned"].append_array(award["families"])
            progress["earned_profiles"].append_array(award["profiles"])
            statuses[chapter] = "completed"
        else:
            statuses[chapter] = "available" if not live.is_empty() or chapter-1 in completed or Help.passed(chapter-1) else "locked"
    for chapter in range(Catalog.LAST_CHAPTER+1,last+1):
        statuses[chapter] = "planned"
    return progress

static func _legacy_progress() -> Dictionary:
    var current: Array = [FirstStore.load(),ReconStore.load(),RescueStore.load(),ConvoyStore.load(),EvacuationStore.load(),SupplyStore.load(),HarborStore.load(),PassStore.load(),DepotStore.load(),CrossingStore.load(),BridgeStore.load(),ValleyStore.load(),RefineryStore.load()]
    var archive: Array = [FirstStore.load(C01_ARCHIVE),ReconStore.load(C02_ARCHIVE),RescueStore.load(C03_ARCHIVE),ConvoyStore.load(C04_ARCHIVE),EvacuationStore.load(C05_ARCHIVE),SupplyStore.load(C06_ARCHIVE),HarborStore.load(C07_ARCHIVE),PassStore.load(C08_ARCHIVE),DepotStore.load(C09_ARCHIVE),CrossingStore.load(C10_ARCHIVE),BridgeStore.load(C11_ARCHIVE),ValleyStore.load(C12_ARCHIVE),RefineryStore.load(C13_ARCHIVE)]
    var codecs: Array[Callable] = [First.available_unlocks,Recon.available_unlocks,Rescue.available_unlocks,Convoy.available_unlocks,Evacuation.earned_profiles,Supply.available_unlocks,Harbor.available_unlocks,Pass.available_unlocks,Depot.available_unlocks,Crossing.completed,Bridge.available_unlocks,Valley.earned_profiles,Refinery.earned_profiles]
    var expected: Array = ["G01","G03","G05","G04","G02","G16","M01","G06","G11","","G07","G08","G09"]
    var completed: Array = []
    var earned: Array = []
    var earned_profiles: Array = []
    var statuses := {}
    for i in range(expected.size()):
        var chapter: int = i+1
        var award = true if expected[i].is_empty() else [expected[i]]
        var done: bool = codecs[i].call(archive[i]) == award or codecs[i].call(current[i]) == award
        if done:
            completed.append(chapter)
            if chapter in [5,12,13]:
                earned_profiles.append(expected[i])
            elif not expected[i].is_empty():
                earned.append(expected[i])
            statuses[chapter] = "completed"
        elif chapter == 1 or not current[i].is_empty() or (chapter-1) in completed or Help.passed(chapter-1):
            statuses[chapter] = "available"
        else:
            statuses[chapter] = "locked"
    return {"completed":completed,"earned":earned,"earned_profiles":earned_profiles,"status":statuses}
