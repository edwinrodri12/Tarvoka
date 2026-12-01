extends RefCounted
class_name TarvokaCampaignReconStore

const Mission = preload("res://scripts/core/CampaignReconMission.gd")
const DEFAULT_PATH := "user://tarvoka_campaign_c02_v1.json"
const MAX_BYTES := 262144

# Strict namespace: no path separators, traversal, C01 or skirmish collisions.
static func _valid_path(path: String) -> bool:
    if not path.begins_with("user://tarvoka_campaign_c02_") or not path.ends_with(".json"):
        return false
    var suffix: String = path.trim_prefix("user://tarvoka_campaign_c02_").trim_suffix(".json")
    if suffix.is_empty() or suffix.length() > 64:
        return false
    for i in range(suffix.length()):
        var n: int = suffix.unicode_at(i)
        if not ((n >= 48 and n <= 57) or (n >= 65 and n <= 90) or (n >= 97 and n <= 122) or n in [45,95]):
            return false
    return true

static func _read(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        return {}
    var file := FileAccess.open(path,FileAccess.READ)
    if file == null:
        return {}
    if file.get_length() > MAX_BYTES:
        file.close()
        return {}
    var raw: String = file.get_as_text()
    file.close()
    return Mission.decode(raw)

static func load_report(path: String = DEFAULT_PATH) -> Dictionary:
    if not _valid_path(path):
        return {"state":{},"recovered":false,"exists":false}
    var exists: bool = FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak")
    var current: Dictionary = _read(path)
    if not current.is_empty():
        return {"state":current,"recovered":false,"exists":true}
    var backup: Dictionary = _read(path+".bak")
    return {"state":backup,"recovered":not backup.is_empty(),"exists":exists}

static func load(path: String = DEFAULT_PATH) -> Dictionary:
    return load_report(path)["state"]

static func save(state: Dictionary, path: String = DEFAULT_PATH) -> bool:
    if not _valid_path(path):
        return false
    var raw: String = Mission.encode(state)
    if raw.is_empty() or raw.to_utf8_buffer().size() > MAX_BYTES:
        return false
    var temp: String = path+".tmp"
    var backup: String = path+".bak"
    var file := FileAccess.open(temp,FileAccess.WRITE)
    if file == null:
        return false
    file.store_string(raw)
    file.flush()
    var written: Error = file.get_error()
    file.close()
    var temp_abs: String = ProjectSettings.globalize_path(temp)
    var main_abs: String = ProjectSettings.globalize_path(path)
    var backup_abs: String = ProjectSettings.globalize_path(backup)
    if written != OK or _read(temp) != state:
        DirAccess.remove_absolute(temp_abs)
        return false
    var prior_valid: bool = not _read(path).is_empty()
    if prior_valid:
        if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup_abs) != OK:
            DirAccess.remove_absolute(temp_abs)
            return false
        if DirAccess.rename_absolute(main_abs,backup_abs) != OK:
            DirAccess.remove_absolute(temp_abs)
            return false
    elif FileAccess.file_exists(path) and DirAccess.remove_absolute(main_abs) != OK:
        DirAccess.remove_absolute(temp_abs)
        return false
    if DirAccess.rename_absolute(temp_abs,main_abs) != OK:
        if prior_valid:
            DirAccess.rename_absolute(backup_abs,main_abs)
        DirAccess.remove_absolute(temp_abs)
        return false
    return _read(path) == state
