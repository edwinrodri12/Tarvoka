extends RefCounted
class_name TarvokaCampaignReconStore

# Same public API and V1 checkpoint paths; all chapter transactions now
# use the validated shared disk implementation instead of divergent copies.
const Mission = preload("res://scripts/core/CampaignReconMission.gd")
const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const DEFAULT_PATH := "user://tarvoka_campaign_c02_v1.json"
const MAX_BYTES := Disk.MAX_BYTES

static func _valid_path(path: String) -> bool:
    return Disk.valid_path(path,"c02")

static func load_report(path: String = DEFAULT_PATH) -> Dictionary:
    return Disk.load_report(path,"c02",Mission.decode)

static func load(path: String = DEFAULT_PATH) -> Dictionary:
    return load_report(path)["state"]

static func save(state: Dictionary, path: String = DEFAULT_PATH) -> bool:
    return Disk.save(state,path,"c02",Mission.encode,Mission.decode)
