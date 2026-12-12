extends Control

# CI-only scene. Both versions use real production storage and rules.
# The isolated Android package is different from the playable game's ID.
const BUILD_PHASE := 1
const SOURCE_COMMIT := "same-revision-qa"
const Store = preload("res://scripts/core/SaveStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Preferences = preload("res://scripts/ui/DisplayPreferences.gd")
const AUTO := "user://tarvoka_autosave_v1.json"
const MARKER := "user://update_qa_v2.json"
const PREFS := {"isometric":false,"battery_saver":true,"minimap_enabled":false,"ai_detailed":true}

var failures: Array[String] = []

func _ready() -> void:
    call_deferred("_run")

func check(ok: bool, message: String) -> bool:
    if not ok:
        failures.append(message)
        push_error("UPDATE_ANDROID_QA_CHECK: " + message)
    return ok

func _initial() -> Dictionary:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units := [
        {"id":"a","faction":0,"hp":10,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"c","faction":0,"hp":9,"pos":Vector2i(1,4),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"b","faction":1,"hp":8,"pos":Vector2i(8,5),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    return Session.start(units, terrain)

func _move(state: Dictionary, unit: String, destination: Vector2i) -> Dictionary:
    var result: Dictionary = Session.move(state, unit, destination)
    if not check(result.get("valid",false), "legal move " + unit):
        return {}
    return result["state"]

func _hashes() -> Dictionary:
    var result: Dictionary = {}
    for path in [Store.DEFAULT_PATH,AUTO,AUTO+".bak",Preferences.FILE_PATH]:
        result[path.get_file()] = FileAccess.get_sha256(path)
    return result

func _write_json(path: String, data: Dictionary) -> bool:
    var file := FileAccess.open(path,FileAccess.WRITE)
    if file == null:
        return false
    file.store_string(JSON.stringify(data))
    file.flush()
    var error := file.get_error()
    file.close()
    return error == OK

func _finish(stage: String) -> void:
    var report := {"schema":1,"stage":stage,"build_phase":BUILD_PHASE,
        "status":"PASS" if failures.is_empty() else "FAIL","source_commit":SOURCE_COMMIT,
        "runtime_os":OS.get_name(),"android_feature":OS.has_feature("android"),
        "physical_phone":false,"hashes":_hashes(),"failures":failures}
    if not _write_json("user://update_qa_" + stage + "_receipt.json",report):
        failures.append("receipt write failed")
    print("UPDATE_ANDROID_QA_REPORT " + JSON.stringify(report))
    print("UPDATE_ANDROID_QA_PASS " + stage if failures.is_empty() else "UPDATE_ANDROID_QA_FAIL " + stage)
    get_tree().quit(0 if failures.is_empty() else 1)

func _run() -> void:
    var stage := "seed" if BUILD_PHASE == 1 else ("relaunch" if FileAccess.file_exists(MARKER) else "upgrade")
    if not check(OS.get_name()=="Android" and OS.has_feature("android"),"must run on Android"):
        _finish(stage)
        return
    var initial: Dictionary = _initial()
    var moved: Dictionary = _move(initial,"a",Vector2i(2,2))
    var advanced: Dictionary = _move(moved,"c",Vector2i(2,4))
    if not check(not initial.is_empty() and not moved.is_empty() and not advanced.is_empty(),"three valid states"):
        _finish(stage)
        return
    if stage == "seed":
        for path in [Store.DEFAULT_PATH,AUTO,AUTO+".bak",Preferences.FILE_PATH,MARKER]:
            check(not FileAccess.file_exists(path),"fresh test package: " + path)
        if failures.is_empty():
            check(Store.save(initial,Store.DEFAULT_PATH,false),"create independent manual save")
            check(Store.save(initial,AUTO,false),"create autosave")
            check(Store.save(moved,AUTO),"rotate autosave and retain backup")
            check(Preferences.save_config(PREFS),"store nondefault preferences")
    elif stage == "upgrade":
        # No writes until the new APK has read the exact previous snapshots.
        check(Store.load(Store.DEFAULT_PATH)==initial,"manual save survived installation")
        var loaded: Dictionary = Store.load_report(AUTO)
        check(loaded=={"state":moved,"recovered":false},"autosave survived installation")
        check(Store._load_single(AUTO+".bak")==initial,"backup survived installation")
        check(Preferences.load_config(true)==PREFS,"preferences survived installation")
        if failures.is_empty():
            var resumed_action: Dictionary = _move(loaded["state"],"c",Vector2i(2,4))
            check(resumed_action==advanced,"action uses decoded previous autosave")
            if failures.is_empty():
                check(Store.save(resumed_action,AUTO),"commit legal action after upgrade")
    else:
        check(Store.load(Store.DEFAULT_PATH)==initial,"manual save survived second process")
        check(Store.load_report(AUTO)=={"state":advanced,"recovered":false},"updated autosave survived second process")
        check(Store._load_single(AUTO+".bak")==moved,"updated backup survived second process")
        check(Preferences.load_config(true)==PREFS,"preferences survived second process")
    if stage == "seed":
        check(Store.load(Store.DEFAULT_PATH)==initial,"seed manual roundtrip")
        check(Store.load_report(AUTO)=={"state":moved,"recovered":false},"seed autosave roundtrip")
        check(Store._load_single(AUTO+".bak")==initial,"seed backup roundtrip")
    elif stage == "upgrade":
        check(Store.load(Store.DEFAULT_PATH)==initial,"manual remains independent")
        check(Store.load_report(AUTO)=={"state":advanced,"recovered":false},"post-upgrade autosave roundtrip")
        check(Store._load_single(AUTO+".bak")==moved,"post-upgrade backup roundtrip")
    check(Preferences.load_config(true)==PREFS,"preferences exact")
    check(not FileAccess.file_exists(AUTO+".tmp"),"no uncommitted temporary autosave")
    for digest in _hashes().values():
        check(digest.length()==64,"complete file digest")
    if stage == "upgrade" and failures.is_empty():
        check(_write_json(MARKER,{"schema":1,"phase":BUILD_PHASE}),"commit relaunch marker")
    _finish(stage)
