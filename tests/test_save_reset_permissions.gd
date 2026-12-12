extends SceneTree

const Store = preload("res://scripts/core/SaveStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const FIXTURE_ROOT := "user://reset_permission_qa"
const CASES := [
    "protected_backup_corrupt", "protected_backup_only", "protected_backup_valid",
    "protected_primary_corrupt", "protected_primary_valid", "backup_directory",
    "success_valid", "success_recovered", "success_backup_only",
    "success_invalid", "success_empty"
]
const PLAYER_SLOTS := [
    "user://tarvoka_autosave_v1.json",
    "user://tarvoka_battle_v1.json",
    "user://tarvoka_display_preferences_v1.cfg"
]

func _initialize() -> void:
    if not Profile.begin(PLAYER_SLOTS):
        push_error("Reset permission QA requires a pre-start isolated profile")
        quit(1)
        return
    var args := OS.get_cmdline_user_args()
    assert(args.size() == 1 and args[0] in ["prepare","verify"])
    var map: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        map.append(row)
    var units: Array = [
        {"id":"a","faction":0,"hp":10,"pos":Vector2i(1,2),"move_points":3,"attack":5,"defense":0,"cover":0,"acted":false},
        {"id":"b","faction":1,"hp":8,"pos":Vector2i(8,5),"move_points":3,"attack":4,"defense":0,"cover":0,"acted":false}
    ]
    var prior: Dictionary = Session.start(units,map)
    var latest: Dictionary = prior.duplicate(true)
    latest["units"][0]["hp"] = 9
    var intended: Dictionary = prior.duplicate(true)
    intended["units"][0]["hp"] = 7
    if args[0] == "prepare":
        _prepare(prior,latest)
    else:
        _verify(prior,latest,intended)
    assert(Profile.finish())
    quit(0)

func _write(path: String, raw: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string(raw)
    file.close()

func _prepare(prior: Dictionary, latest: Dictionary) -> void:
    assert(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(FIXTURE_ROOT)))
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(FIXTURE_ROOT)) == OK)
    for name in CASES:
        var folder: String = FIXTURE_ROOT.path_join(str(name))
        assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)) == OK)
        var path: String = folder.path_join("battle.json")
        assert(Store.save(prior,folder.path_join("manual.json")))
        if name in ["protected_backup_corrupt","protected_primary_corrupt","success_recovered","success_invalid"]:
            _write(path,"{broken")
        elif name in ["protected_backup_valid","protected_primary_valid","success_valid","backup_directory"]:
            _write(path,Codec.encode(latest))
        if name == "backup_directory":
            assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(path+".bak")) == OK)
            _write(path+".bak/marker.txt","do not remove")
        elif name == "success_invalid":
            _write(path+".bak","{broken backup")
        elif name != "success_empty":
            _write(path+".bak",Codec.encode(prior))
        if str(name).begins_with("protected_"):
            _write(folder.path_join("permission-probe.txt"),"permission probe")
    print("RESET_PERMISSION_FIXTURE_DIR="+ProjectSettings.globalize_path(FIXTURE_ROOT))
    print("PASS reset permission fixture: eleven isolated cases prepared with real snapshots")

func _verify(prior: Dictionary, latest: Dictionary, intended: Dictionary) -> void:
    assert(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(FIXTURE_ROOT)))
    var rejected := 0
    var accepted := 0
    for name in CASES:
        var folder: String = FIXTURE_ROOT.path_join(str(name))
        var path: String = folder.path_join("battle.json")
        var manual: String = folder.path_join("manual.json")
        var backup: String = path+".bak"
        var manual_bytes := FileAccess.get_file_as_string(manual)
        assert(Store.load(manual) == prior)
        var prior_state: Dictionary = Store.load(path)
        if str(name).begins_with("protected_"):
            # A root-owned probe in a root-owned sticky directory establishes
            # actual unlink denial, rather than assuming chmod worked.
            var probe: String = folder.path_join("permission-probe.txt")
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(probe)) != OK)
            assert(FileAccess.get_file_as_string(probe) == "permission probe")
        var should_succeed: bool = str(name).begins_with("success_")
        assert(Store.save(intended,path,false) == should_succeed)
        assert(not FileAccess.file_exists(path+".tmp"))
        assert(FileAccess.get_file_as_string(manual) == manual_bytes)
        assert(Store.load(manual) == prior)
        if should_succeed:
            assert(Store.load_report(path) == {"state":intended,"recovered":false})
            assert(not FileAccess.file_exists(backup))
            _write(path,"{new battle corrupted")
            assert(Store.load_report(path) == {"state":{},"recovered":false})
            accepted += 1
        else:
            assert(not prior_state.is_empty())
            assert(Store.load(path) == prior_state)
            if name in ["protected_backup_corrupt","protected_backup_only","protected_primary_corrupt"]:
                assert(Store.load_report(path) == {"state":prior,"recovered":true})
                assert(FileAccess.get_file_as_string(backup) == Codec.encode(prior))
            elif name == "protected_backup_valid":
                assert(Store.load(path) == latest)
                assert(FileAccess.get_file_as_string(backup) == Codec.encode(prior))
            elif name == "protected_primary_valid":
                assert(Store.load(path) == latest)
            elif name == "backup_directory":
                assert(FileAccess.get_file_as_string(backup+"/marker.txt") == "do not remove")
            rejected += 1
    assert(rejected == 6 and accepted == 5)
    print("PASS reset promotion permissions: six refused replacements preserve valid checkpoint; five successful resets cannot recover old campaigns")
