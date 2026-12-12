extends RefCounted

const Disk = preload("res://scripts/core/CampaignCheckpointDisk.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")

var chapter: int

func _init(chapter_number: int) -> void:
    chapter = chapter_number

func current_path() -> String:
    return "user://tarvoka_campaign_c%02d_v1.json" % chapter

func archive_path() -> String:
    return "user://tarvoka_campaign_c%02d_completed_v1.json" % chapter

func load_report(path: String = "") -> Dictionary:
    var rules: GDScript = Catalog.mission(chapter)
    if rules == null:
        return {"state":{},"recovered":false,"exists":false}
    return Disk.load_report(
        current_path() if path.is_empty() else path,"c%02d" % chapter,
        func(raw: String): return rules.decode(raw))

func load(path: String = "") -> Dictionary:
    return load_report(path)["state"]

func save(state: Dictionary, path: String = "") -> bool:
    var rules: GDScript = Catalog.mission(chapter)
    if rules == null:
        return false
    return Disk.save(
        state,current_path() if path.is_empty() else path,"c%02d" % chapter,
        func(value: Dictionary): return rules.encode(value),
        func(raw: String): return rules.decode(raw))
