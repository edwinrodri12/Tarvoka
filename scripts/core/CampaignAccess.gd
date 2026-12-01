extends RefCounted
class_name TarvokaCampaignAccess

const First = preload("res://scripts/core/CampaignMission.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const ReconStore = preload("res://scripts/core/CampaignReconStore.gd")
const Recon = preload("res://scripts/core/CampaignReconMission.gd")
const C01_ARCHIVE := "user://tarvoka_campaign_c01_completed_v1.json"
const C02_ARCHIVE := "user://tarvoka_campaign_c02_completed_v1.json"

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
