extends RefCounted
class_name TarvokaAudioPreferences

const FILE_PATH := "user://tarvoka_audio_v1.cfg"
const VERSION := 1
const FIELDS := ["master","music","effects"]

static func defaults() -> Dictionary:
    return {"master":75,"music":45,"effects":70}

static func valid(values: Dictionary) -> bool:
    if values.size()!=FIELDS.size():
        return false
    for key in FIELDS:
        if not values.get(key) is int or values[key]<0 or values[key]>100:
            return false
    return true

# The caller may isolate a QA profile, but never supply arbitrary paths.
static func valid_path(path: String) -> bool:
    if not path.begins_with("user://"):
        return false
    var leaf: String=path.substr(7)
    return leaf.ends_with(".cfg") and leaf.length()>4 and not leaf.contains("/") and not leaf.contains("\\") and not leaf.contains("..") and not leaf.contains(":")

static func read(path: String=FILE_PATH) -> Dictionary:
    var result: Dictionary=defaults()
    if not valid_path(path) or not FileAccess.file_exists(path):
        return result
    var config:=ConfigFile.new()
    if config.load(path)!=OK:
        return result
    var version: Variant=config.get_value("audio","version",-1)
    if not version is int or version!=VERSION:
        return result
    for key in FIELDS:
        var value: Variant=config.get_value("audio",key,result[key])
        if value is int and value>=0 and value<=100:
            result[key]=value
    return result

static func write(values: Dictionary,path: String=FILE_PATH) -> bool:
    if not valid(values) or not valid_path(path):
        return false
    var config:=ConfigFile.new()
    config.set_value("audio","version",VERSION)
    for key in FIELDS:
        config.set_value("audio",key,values[key])
    # Same-directory promotion: never erase the committed file before writing.
    var temporary: String=path+".tmp"
    if config.save(temporary)!=OK:
        return false
    var err: Error=DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(path))
    if err!=OK:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
        return false
    return true
