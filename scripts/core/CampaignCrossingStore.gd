extends RefCounted

const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const Mission = preload("res://scripts/core/CampaignCrossingMission.gd")
const DEFAULT_PATH := "user://tarvoka_campaign_c10_v1.json"

static func load_report(path: String = DEFAULT_PATH) -> Dictionary:
    return Disk.load_report(path,"c10",Mission.decode)

static func load(path: String = DEFAULT_PATH) -> Dictionary:
    return load_report(path)["state"]

static func save(state: Dictionary, path: String = DEFAULT_PATH) -> bool:
    return Disk.save(state,path,"c10",Mission.encode,Mission.decode)
