extends RefCounted

const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const Mission = preload("res://scripts/core/CampaignValleyMission.gd")
const DEFAULT_PATH := "user://tarvoka_campaign_c12_v1.json"

static func load_report(path: String = DEFAULT_PATH) -> Dictionary:
    return Disk.load_report(path,"c12",Mission.decode)

static func load(path: String = DEFAULT_PATH) -> Dictionary:
    return load_report(path)["state"]

static func save(state: Dictionary, path: String = DEFAULT_PATH) -> bool:
    return Disk.save(state,path,"c12",Mission.encode,Mission.decode)
