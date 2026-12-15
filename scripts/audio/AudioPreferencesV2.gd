extends RefCounted
class_name TarvokaAudioPreferencesV2

# Isolated reference for the joint release owner. Not wired into Main,
# AudioDirector, Settings or the standalone SFX mixer in this branch.
const PATH: String="user://tarvoka_audio_v2.cfg"
const LEGACY_AUDIO: String="user://tarvoka_audio_v1.cfg"
const LEGACY_SFX: String="user://tarvoka_sfx_v1.cfg"
const FIELDS: Array[String]=["master","music","effects","ambience"]
const DEFAULTS: Dictionary={"master":75,"music":45,"effects":80,"ambience":65}

static func valid_path(path: String) -> bool:
    if not path.begins_with("user://"):
        return false
    var leaf: String=path.substr(7)
    return leaf.ends_with(".cfg") and leaf.length()>4 and not leaf.contains("/") and not leaf.contains("\\") and not leaf.contains("..") and not leaf.contains(":")

static func valid_level(value: Variant) -> bool:
    return value is int and int(value)>=0 and int(value)<=100

static func valid(values: Dictionary) -> bool:
    if values.size()!=FIELDS.size():
        return false
    for key in FIELDS:
        if not valid_level(values.get(key)):
            return false
    return true

static func _exists(path: String) -> bool:
    return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path))

static func _decode_v2(path: String) -> Dictionary:
    var config:=ConfigFile.new()
    if config.load(path)!=OK:
        return {}
    var sections: PackedStringArray=config.get_sections()
    if sections.size()!=1 or sections[0]!="audio":
        return {}
    if config.get_section_keys("audio").size()!=FIELDS.size()+1:
        return {}
    var version: Variant=config.get_value("audio","version",-1)
    if not version is int or int(version)!=2:
        return {}
    var values: Dictionary={}
    for key in FIELDS:
        values[key]=config.get_value("audio",key,null) if config.has_section_key("audio",key) else null
    return values if valid(values) else {}

# Legacy files are read only. A missing or invalid field never masks a
# valid value in the other profile; wrong versions are not guessed.
static func _legacy(path: String,fields: Array[String]) -> Dictionary:
    if not _exists(path):
        return {"status":"missing","values":{}}
    var config:=ConfigFile.new()
    if config.load(path)!=OK:
        return {"status":"invalid","values":{}}
    var version: Variant=config.get_value("audio","version",-1)
    if not version is int or int(version)!=1:
        return {"status":"invalid","values":{}}
    var values: Dictionary={}
    for key in fields:
        if not config.has_section_key("audio",key):
            continue
        var value: Variant=config.get_value("audio",key)
        if valid_level(value):
            values[key]=value
    var status: String="valid" if values.size()==fields.size() else ("partial" if not values.is_empty() else "invalid")
    return {"status":status,"values":values}

# Verify the same-directory temporary file before promotion. Do not erase
# the previous committed profile first; the caller must apply only on true.
static func write(values: Dictionary,path: String=PATH) -> bool:
    if not valid(values) or not valid_path(path) or path in [LEGACY_AUDIO,LEGACY_SFX]:
        return false
    var temporary: String=path+".tmp"
    var absolute: String=ProjectSettings.globalize_path(temporary)
    if DirAccess.dir_exists_absolute(absolute) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
        return false
    var config:=ConfigFile.new()
    config.set_value("audio","version",2)
    for key in FIELDS:
        config.set_value("audio",key,values[key])
    if config.save(temporary)!=OK:
        if FileAccess.file_exists(temporary):
            DirAccess.remove_absolute(absolute)
        return false
    if _decode_v2(temporary)!=values or DirAccess.rename_absolute(absolute,ProjectSettings.globalize_path(path))!=OK:
        if FileAccess.file_exists(temporary):
            DirAccess.remove_absolute(absolute)
        return false
    return true

# Deterministic proposed migration policy:
# - a valid V2 profile always wins, including explicit zeroes;
# - legacy master/music come from the music profile, ambience from SFX;
# - for conflicting explicit effects, the detailed tactical SFX profile wins;
# - fresh install does not create a file until the first explicit change;
# - corrupt V2 is reported, never silently replaced by legacy or defaults.
# No legacy file is renamed, deleted or written. A failed migration returns
# read-only proposed legacy values and ok=false; it is not a committed V2.
static func open_or_migrate(path: String=PATH,legacy_audio: String=LEGACY_AUDIO,legacy_sfx: String=LEGACY_SFX) -> Dictionary:
    if not valid_path(path) or not valid_path(legacy_audio) or not valid_path(legacy_sfx) or path==legacy_audio or path==legacy_sfx or legacy_audio==legacy_sfx or path in [LEGACY_AUDIO,LEGACY_SFX]:
        return {"ok":false,"status":"invalid_path","values":DEFAULTS.duplicate()}
    if _exists(path):
        var saved: Dictionary=_decode_v2(path)
        if saved.is_empty():
            return {"ok":false,"status":"invalid_v2","values":DEFAULTS.duplicate()}
        return {"ok":true,"status":"existing","values":saved}
    var audio: Dictionary=_legacy(legacy_audio,["master","music","effects"])
    var sfx: Dictionary=_legacy(legacy_sfx,["effects","ambience"])
    var values: Dictionary=DEFAULTS.duplicate()
    var origins: Dictionary={}
    for key in FIELDS:
        origins[key]="default"
        if audio["values"].has(key):
            values[key]=audio["values"][key]
            origins[key]="legacy_audio"
        if sfx["values"].has(key):
            values[key]=sfx["values"][key]
            origins[key]="legacy_sfx"
    var result: Dictionary={"ok":true,"status":"defaults","values":values,"origins":origins,"legacy_audio":audio["status"],"legacy_sfx":sfx["status"]}
    if not audio["values"].is_empty() or not sfx["values"].is_empty():
        result["ok"]=write(values,path)
        result["status"]="migrated" if result["ok"] else "migration_pending"
    return result
