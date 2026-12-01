extends RefCounted
class_name TarvokaCampaignEvacuationStore

const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const Mission = preload("res://scripts/core/CampaignEvacuationMission.gd")
const DEFAULT_PATH := "user://tarvoka_campaign_c05_v1.json"

static func load_report(path: String = DEFAULT_PATH) -> Dictionary:
    return Disk.load_report(path,"c05",Mission.decode)

static func load(path: String = DEFAULT_PATH) -> Dictionary:
    return load_report(path)["state"]

static func save(state: Dictionary, path: String = DEFAULT_PATH) -> bool:
    return Disk.save(state,path,"c05",Mission.encode,Mission.decode)
