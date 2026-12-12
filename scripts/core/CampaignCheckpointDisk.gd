extends RefCounted
class_name TarvokaCampaignCheckpointDisk

# Shared mission disk transaction. A chapter may only use its own namespace;
# callers supply the chapter codec, so incompatible mission state is rejected.
const MAX_BYTES := 262144

static func valid_path(path: String, chapter: String) -> bool:
    var id: int = chapter.trim_prefix("c").to_int()
    if id < 2 or id > 50 or chapter != ("c%02d" % id):
        return false
    var prefix: String = "user://tarvoka_campaign_"+chapter+"_"
    if not path.begins_with(prefix) or not path.ends_with(".json"):
        return false
    var suffix: String = path.trim_prefix(prefix).trim_suffix(".json")
    if suffix.is_empty() or suffix.length() > 64:
        return false
    for i in range(suffix.length()):
        var n: int = suffix.unicode_at(i)
        if not ((n >= 48 and n <= 57) or (n >= 65 and n <= 90) or (n >= 97 and n <= 122) or n in [45,95]):
            return false
    return true

static func _read(path: String, decode: Callable) -> Dictionary:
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
    return decode.call(raw)

static func load_report(path: String, chapter: String, decode: Callable) -> Dictionary:
    if not valid_path(path,chapter):
        return {"state":{},"recovered":false,"exists":false}
    var exists: bool = FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak")
    var current: Dictionary = _read(path,decode)
    if not current.is_empty():
        return {"state":current,"recovered":false,"exists":true}
    var backup: Dictionary = _read(path+".bak",decode)
    return {"state":backup,"recovered":not backup.is_empty(),"exists":exists}

static func save(state: Dictionary, path: String, chapter: String, encode: Callable, decode: Callable) -> bool:
    if not valid_path(path,chapter):
        return false
    var raw: String = encode.call(state)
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
    if written != OK or _read(temp,decode) != state:
        DirAccess.remove_absolute(temp_abs)
        return false
    var prior_valid: bool = not _read(path,decode).is_empty()
    # An invalid primary is never rotated onto a valid backup.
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
            # If restoration also fails, the good checkpoint still resides in
            # .bak and load_report can recover it. Never delete that backup.
            DirAccess.rename_absolute(backup_abs,main_abs)
        DirAccess.remove_absolute(temp_abs)
        return false
    if _read(path,decode) != state:
        # A successful rename is insufficient if disk readback fails.
        # Prefer the previous validated checkpoint on the next launch.
        DirAccess.remove_absolute(main_abs)
        if prior_valid:
            DirAccess.rename_absolute(backup_abs,main_abs)
        return false
    return true
