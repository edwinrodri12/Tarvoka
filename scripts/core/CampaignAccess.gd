extends RefCounted
class_name TarvokaCampaignAccess

const First = preload("res://scripts/core/CampaignMission.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const ReconStore = preload("res://scripts/core/CampaignReconStore.gd")
const C01_ARCHIVE := "user://tarvoka_campaign_c01_completed_v1.json"

# Archive the completed checkpoint separately from the replay slot. No
# changes to normal skirmish progression, no flags granted by menu clicks.
static func remember_c01(state: Dictionary, archive: String = C01_ARCHIVE) -> bool:
    if First.available_unlocks(state) != ["G01"]:
        return false
    var existing: Dictionary = FirstStore.load(archive)
    if First.available_unlocks(existing) == ["G01"]:
        return true
    return FirstStore.save(state,archive)

static func can_start_c02(c01: String = FirstStore.DEFAULT_PATH,
        c02: String = ReconStore.DEFAULT_PATH, archive: String = C01_ARCHIVE) -> bool:
    if not ReconStore.load(c02).is_empty():
        return true # An existing valid C02 checkpoint may always be resumed.
    return First.available_unlocks(FirstStore.load(c01)) == ["G01"] or \
        First.available_unlocks(FirstStore.load(archive)) == ["G01"]
