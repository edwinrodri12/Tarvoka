extends RefCounted
class_name TarvokaDisplayPreferences

const FILE_PATH := "user://tarvoka_display_preferences_v1.cfg"
const VERSION := 1
const FIELDS := ["isometric","battery_saver","minimap_enabled","ai_detailed"]

# These settings are deliberately separate from SaveStore and SaveCodec;
# changing a visual preference cannot affect AI, fog, economy or battle saves.
static func defaults(mobile: bool = false) -> Dictionary:
    return {"isometric":mobile,"battery_saver":false,"minimap_enabled":true,"ai_detailed":false}

# Preserve legitimate nested QA slots, but reject aliases and traversal.
static func _valid_path(path: String) -> bool:
    if not path.begins_with("user://") or not path.ends_with(".cfg"):
        return false
    var relative := path.substr(7)
    if relative.contains("\\") or relative.contains(":"):
        return false
    for segment in relative.split("/"):
        if segment.is_empty() or segment in [".", ".."]:
            return false
    return relative.get_file().length() > 4

static func load_config(mobile: bool = false, path: String = FILE_PATH) -> Dictionary:
    var values: Dictionary = defaults(mobile)
    if not _valid_path(path) or not FileAccess.file_exists(path):
        return values
    var config := ConfigFile.new()
    if config.load(path) != OK:
        return values
    var version: Variant = config.get_value("display","version",-1)
    if not (version is int) or version != VERSION:
        return values
    for key in FIELDS:
        if not config.has_section_key("display",key):
            continue
        var content: Variant = config.get_value("display",key)
        if content is bool:
            values[key] = content
    return values

static func _verified_stage(path: String, expected: Dictionary) -> bool:
    var config := ConfigFile.new()
    if config.load(path) != OK:
        return false
    var sections := config.get_sections()
    if sections.size() != 1 or sections[0] != "display":
        return false
    if config.get_section_keys("display").size() != FIELDS.size() + 1:
        return false
    var version: Variant = config.get_value("display","version",-1)
    if not version is int or version != VERSION:
        return false
    for key in FIELDS:
        var value: Variant = config.get_value("display",key,null)
        if not value is bool or value != expected[key]:
            return false
    return true

static func save_config(values: Dictionary, path: String = FILE_PATH) -> bool:
    if not _valid_path(path):
        return false
    var normalized: Dictionary = values.duplicate()
    # Legacy callers and v1 files retain the original fast behavior.
    if not normalized.has("ai_detailed"):
        normalized["ai_detailed"] = false
    for key in FIELDS:
        if not normalized.has(key) or not normalized[key] is bool:
            return false

    var destination := ProjectSettings.globalize_path(path)
    var temporary := path + ".tmp"
    var staging := ProjectSettings.globalize_path(temporary)
    if DirAccess.dir_exists_absolute(destination) or DirAccess.dir_exists_absolute(staging):
        return false
    # Only a genuinely missing file is safe to treat as absent. A denied
    # read must not silently become replacement of the previous profile.
    var previous := FileAccess.open(path,FileAccess.READ)
    if previous == null:
        if FileAccess.get_open_error() != ERR_FILE_NOT_FOUND:
            return false
    else:
        previous.close()

    var config := ConfigFile.new()
    config.set_value("display","version",VERSION)
    for key in FIELDS:
        config.set_value("display",key,normalized[key])
    # Single-writer, same-directory promotion. Keep the original until
    # the staging file has been reopened and its schema/values verified.
    if config.save(temporary) != OK or not _verified_stage(temporary,normalized):
        if FileAccess.file_exists(temporary):
            DirAccess.remove_absolute(staging)
        return false
    if DirAccess.rename_absolute(staging,destination) != OK:
        DirAccess.remove_absolute(staging)
        return false
    return true
