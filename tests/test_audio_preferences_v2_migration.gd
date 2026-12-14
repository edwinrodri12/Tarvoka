extends SceneTree
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const V2: String="user://qa_joint_v2.cfg"
const MUSIC: String="user://qa_joint_music.cfg"
const SFX: String="user://qa_joint_sfx.cfg"
var failures: int=0
var checks: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("Unified audio migration: "+label)

func _legacy(path: String,values: Dictionary,version: Variant=1) -> void:
    var cfg:=ConfigFile.new()
    cfg.set_value("audio","version",version)
    for key in values:
        cfg.set_value("audio",key,values[key])
    check(cfg.save(path)==OK,"write isolated fixture "+path)

func _remove(path: String) -> void:
    if FileAccess.file_exists(path):
        check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path))==OK,"remove test-only "+path)

func _reset() -> void:
    for path in [V2,MUSIC,SFX]:
        _remove(path)
        _remove(path+".tmp")

func _open() -> Dictionary:
    return Prefs.open_or_migrate(V2,MUSIC,SFX)

func _run() -> void:
    _reset()
    var fresh: Dictionary=_open()
    check(fresh["ok"] and fresh["status"]=="defaults" and fresh["values"]=={"master":75,"music":45,"effects":80,"ambience":65},"fresh install defaults")
    check(not FileAccess.file_exists(V2),"read-only fresh navigation makes no profile")
    _legacy(MUSIC,{"master":0,"music":35,"effects":20})
    _legacy(SFX,{"effects":90,"ambience":0})
    var original_music: PackedByteArray=FileAccess.get_file_as_bytes(MUSIC)
    var original_sfx: PackedByteArray=FileAccess.get_file_as_bytes(SFX)
    var migrated: Dictionary=_open()
    check(migrated["ok"] and migrated["status"]=="migrated" and migrated["values"]=={"master":0,"music":35,"effects":90,"ambience":0},"legacy conflict uses explicit tactical effects, both zeroes preserved")
    check(migrated["origins"]=={"master":"legacy_audio","music":"legacy_audio","effects":"legacy_sfx","ambience":"legacy_sfx"},"explicit field provenance")
    check(FileAccess.get_file_as_bytes(MUSIC)==original_music and FileAccess.get_file_as_bytes(SFX)==original_sfx,"legacy bytes unchanged")
    var old_v2: PackedByteArray=FileAccess.get_file_as_bytes(V2)
    _legacy(SFX,{"effects":5,"ambience":100})
    var existing: Dictionary=_open()
    check(existing["ok"] and existing["status"]=="existing" and existing["values"]==migrated["values"],"valid V2 wins over subsequent old writes")
    check(FileAccess.get_file_as_bytes(V2)==old_v2,"read does not rewrite valid V2")
    var changed: Dictionary={"master":100,"music":0,"effects":0,"ambience":45}
    check(Prefs.write(changed,V2) and _open()["values"]==changed,"explicit verified replacement")
    check(not FileAccess.file_exists(V2+".tmp"),"successful replacement removes temp file")
    _reset()
    _legacy(MUSIC,{"master":55,"music":70,"effects":15})
    check(_open()["values"]=={"master":55,"music":70,"effects":15,"ambience":65},"music-only migration")
    _reset()
    _legacy(SFX,{"effects":0,"ambience":15})
    check(_open()["values"]=={"master":75,"music":45,"effects":0,"ambience":15},"SFX-only migration")
    _reset()
    _legacy(MUSIC,{"master":55,"music":"45","effects":30})
    _legacy(SFX,{"effects":101,"ambience":10})
    var partial: Dictionary=_open()
    check(partial["status"]=="migrated" and partial["legacy_audio"]=="partial" and partial["legacy_sfx"]=="partial","partial legacy classification")
    check(partial["values"]=={"master":55,"music":45,"effects":30,"ambience":10},"invalid field does not mask other explicit legacy value")
    _reset()
    _legacy(MUSIC,{"master":0,"music":0,"effects":0},9)
    _legacy(SFX,{"effects":false,"ambience":65.0},"1")
    check(_open()["status"]=="defaults" and not FileAccess.file_exists(V2),"wrong version and invalid data ignored without write")
    _reset()
    _legacy(MUSIC,{"master":55,"music":60,"effects":40})
    _legacy(SFX,{"effects":75,"ambience":15})
    original_music=FileAccess.get_file_as_bytes(MUSIC)
    original_sfx=FileAccess.get_file_as_bytes(SFX)
    var blocked: String=ProjectSettings.globalize_path(V2+".tmp")
    check(DirAccess.make_dir_absolute(blocked)==OK,"obstruct migration promotion")
    var pending: Dictionary=_open()
    check(not pending["ok"] and pending["status"]=="migration_pending" and pending["values"]=={"master":55,"music":60,"effects":75,"ambience":15},"failed migration reports read-only proposal")
    check(not FileAccess.file_exists(V2) and FileAccess.get_file_as_bytes(MUSIC)==original_music and FileAccess.get_file_as_bytes(SFX)==original_sfx,"failed migration preserves legacy bytes and no V2")
    check(DirAccess.remove_absolute(blocked)==OK,"unblock migration")
    check(_open()["status"]=="migrated","successful migration retry")
    old_v2=FileAccess.get_file_as_bytes(V2)
    check(DirAccess.make_dir_absolute(blocked)==OK,"obstruct committed profile update")
    check(not Prefs.write(changed,V2) and FileAccess.get_file_as_bytes(V2)==old_v2,"failed update preserves exact V2")
    check(DirAccess.remove_absolute(blocked)==OK,"unblock update")
    check(Prefs.write(changed,V2) and _open()["values"]==changed,"successful update retry")
    _legacy(V2,{"master":1,"music":2,"effects":3,"ambience":4},99)
    var corrupt: PackedByteArray=FileAccess.get_file_as_bytes(V2)
    var invalid: Dictionary=_open()
    check(not invalid["ok"] and invalid["status"]=="invalid_v2" and FileAccess.get_file_as_bytes(V2)==corrupt,"invalid V2 never silently replaced")
    check(not Prefs.write({"master":0,"music":0,"effects":0},V2),"missing field rejected")
    check(not Prefs.write({"master":0,"music":0,"effects":0,"ambience":0,"extra":0},V2),"extra field rejected")
    check(not Prefs.write({"master":0,"music":0,"effects":0,"ambience":false},V2),"bool rejected")
    check(not Prefs.write({"master":0,"music":0,"effects":0,"ambience":0.0},V2),"float rejected")
    check(not Prefs.write({"master":0,"music":0,"effects":0,"ambience":-1},V2),"out of range rejected")
    check(not Prefs.write(changed,Prefs.LEGACY_AUDIO) and not Prefs.write(changed,Prefs.LEGACY_SFX),"canonical legacy output paths blocked")
    check(not Prefs.write(changed,"user://../outside.cfg") and not Prefs.write(changed,"res://outside.cfg"),"non-flat or external path rejected")
    check(Prefs.open_or_migrate(MUSIC,MUSIC,SFX)["status"]=="invalid_path","input-output alias rejected")
    check(Prefs.open_or_migrate(V2,MUSIC,MUSIC)["status"]=="invalid_path","legacy alias rejected")
    check(FileAccess.get_file_as_bytes(V2)==corrupt and FileAccess.get_file_as_bytes(MUSIC)==original_music and FileAccess.get_file_as_bytes(SFX)==original_sfx,"all rejections preserve exact prior files")
    check(Prefs.write(changed,V2) and _open()["status"]=="existing","explicit user change can replace malformed profile")
    _reset()
    print("Unified audio migration: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
