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
    if not ConvoyStore.load(c04).is_empty() or has_completed_c04(c04,completion_c04):
        return true
    return has_completed_c03(c03,completion_c03)
