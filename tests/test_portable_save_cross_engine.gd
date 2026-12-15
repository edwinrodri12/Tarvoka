extends SceneTree

# Three distinct processes on two engine versions; this is desktop portable
# serialization QA, not a replacement for a physical Android app update.
const Store = preload("res://scripts/core/SaveStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Display = preload("res://scripts/ui/DisplayPreferences.gd")
const Audio = preload("res://scripts/audio/AudioPreferences.gd")
const FOLDER := "user://cross_engine_fixture"
const MANUAL := FOLDER + "/manual.json"
const AUTO := FOLDER + "/auto.json"
const RECOVERY := FOLDER + "/recover.json"
const DISPLAY := FOLDER + "/display.cfg"
# The legacy audio store intentionally permits only a direct user:// file.
const AUDIO := "user://cross_engine_audio_fixture.cfg"
const PHASE_MARKER := FOLDER + "/phase.txt"
const OLD_DISPLAY := {"isometric":true,"battery_saver":false,"minimap_enabled":true,"ai_detailed":false}
const NEW_DISPLAY := {"isometric":false,"battery_saver":true,"minimap_enabled":false,"ai_detailed":true}
const OLD_AUDIO := {"master":0,"music":35,"effects":90}

func _initialize() -> void:
    call_deferred("_run")

func _state(hp: int) -> Dictionary:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units := [
        {"id":"a","faction":0,"hp":10,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"b","faction":1,"hp":8,"pos":Vector2i(8,5),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    var result: Dictionary = Session.start(units,terrain)
    result["units"][0]["hp"] = hp
    return result

func _write(path: String, value: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string(value)
    file.flush()
    file.close()
    assert(FileAccess.get_file_as_string(path)==value)

func _check_phase(auto_hp: int, previous_hp: int, display_values: Dictionary) -> void:
    assert(Store.load_report(MANUAL)=={"state":_state(10),"recovered":false})
    assert(Store.load_report(AUTO)=={"state":_state(auto_hp),"recovered":false})
    assert(Store.load(AUTO+".bak")=={}) # backup suffix is not a public slot
    assert(FileAccess.file_exists(AUTO+".bak"))
    var backup_bytes := FileAccess.get_file_as_string(AUTO+".bak")
    var codec = preload("res://scripts/core/SaveCodec.gd")
    assert(codec.decode(backup_bytes)==_state(previous_hp))
    assert(Store.load_report(RECOVERY)=={"state":_state(10),"recovered":true})
    assert(FileAccess.get_file_as_string(RECOVERY)=="invalid interrupted primary")
    assert(Display.load_config(false,DISPLAY)==display_values)
    assert(Audio.read(AUDIO)==OLD_AUDIO)
    for path in [MANUAL,AUTO,RECOVERY,DISPLAY,AUDIO]:
        assert(not FileAccess.file_exists(path+".tmp"))

func _run() -> void:
    var phase := OS.get_environment("TARVOKA_CROSS_ENGINE_PHASE")
    var approved := OS.get_environment("TARVOKA_CROSS_ENGINE_ROOT")
    var profile := OS.get_user_data_dir().simplify_path()
    if approved.is_empty() or not approved.is_absolute_path() or not profile.begins_with(approved.simplify_path()+"/") or not ProjectSettings.globalize_path(FOLDER).simplify_path().begins_with(profile+"/"):
        push_error("Cross-engine fixture requires an explicit isolated XDG profile")
        quit(1)
        return
    var version: Dictionary = Engine.get_version_info()
    assert(version["major"]==4)
    if phase=="write43":
        assert(version["minor"]==3)
        assert(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(FOLDER)))
        assert(not FileAccess.file_exists(AUDIO))
        assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))==OK)
        assert(Store.save(_state(10),MANUAL))
        assert(Store.save(_state(10),AUTO))
        assert(Store.save(_state(9),AUTO))
        assert(Store.save(_state(10),RECOVERY))
        assert(Store.save(_state(9),RECOVERY))
        _write(RECOVERY,"invalid interrupted primary")
        assert(Display.save_config(OLD_DISPLAY,DISPLAY))
        assert(Audio.write(OLD_AUDIO,AUDIO))
        _check_phase(9,10,OLD_DISPLAY)
        _write(PHASE_MARKER,"written43")
    elif phase=="upgrade48":
        assert(version["minor"]==8)
        assert(FileAccess.get_file_as_string(PHASE_MARKER)=="written43")
        _check_phase(9,10,OLD_DISPLAY)
        var untouched: Dictionary = {}
        for path in [MANUAL,RECOVERY,RECOVERY+".bak",AUDIO]:
            untouched[path]=FileAccess.get_file_as_bytes(path)
        assert(Store.save(_state(8),AUTO))
        assert(Display.save_config(NEW_DISPLAY,DISPLAY))
        _check_phase(8,9,NEW_DISPLAY)
        for path in untouched:
            assert(FileAccess.get_file_as_bytes(path)==untouched[path])
        _write(PHASE_MARKER,"updated48")
    elif phase=="rollback43":
        assert(version["minor"]==3)
        assert(FileAccess.get_file_as_string(PHASE_MARKER)=="updated48")
        _check_phase(8,9,NEW_DISPLAY)
        _write(PHASE_MARKER,"read43")
    else:
        push_error("Unexpected cross-engine fixture phase")
        quit(1)
        return
    print("PASS cross-engine portable save and preferences: "+phase)
    quit(0)
