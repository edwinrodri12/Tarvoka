extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Profile.begin(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]):
        push_error("Autosave reset intent QA requires a pre-start isolated profile")
        quit(1)
        return
    var folder := "user://qa_reset_intent_" + str(OS.get_process_id()) + "_" + str(Time.get_ticks_usec())
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)) == OK)
    for mode in ["disabled_new","resume_primary","resume_backup","resume_missing","resume_ai"]:
        _check_lifecycle(folder,str(mode))
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK)
    assert(Profile.finish())
    print("PASS autosave reset intent lifecycle: five cases, disabled reset, primary and backup restore, refused restore and renewed AI failure")
    quit(0)

func _corrupt(path: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string("{broken")
    file.close()

func _check_lifecycle(folder: String, mode: String) -> void:
    var path: String = folder+"/"+mode+".json"
    var manual: String = folder+"/"+mode+"_manual.json"
    var backup: String = path+".bak"
    var staged: String = path+".tmp"
    var board = Board.new()
    root.add_child(board)
    board.size = Vector2(800,640)
    board.ai_enabled = false
    board.autosave_path = path
    board.autosave_enabled = true
    board.new_game()
    var initial: Dictionary = board.state.duplicate(true)
    assert(board.save_game(manual))
    var manual_bytes := FileAccess.get_file_as_string(manual)
    board.finish_turn()
    var old: Dictionary = board.state.duplicate(true)
    assert(old != initial and Store.load(path) == old)
    assert(Store._load_single(backup) == initial)
    if mode == "resume_backup" or mode == "resume_missing":
        _corrupt(path)
    if mode == "resume_missing":
        _corrupt(backup)
    var old_bytes := FileAccess.get_file_as_string(path)
    var backup_bytes := FileAccess.get_file_as_string(backup)
    if mode == "disabled_new":
        board.autosave_enabled = false
        board.new_game(0,true)
        assert(board.state != initial and board.state != old)
        assert(board._autosave_reset_pending and board.autosave_warning.is_empty())
        assert(FileAccess.get_file_as_string(path) == old_bytes)
        assert(FileAccess.get_file_as_string(backup) == backup_bytes)
        board.autosave_enabled = true
        board.finish_turn()
        assert(Store.load(path) == board.state)
        assert(not FileAccess.file_exists(backup))
        assert(not board._autosave_reset_pending and board.autosave_warning.is_empty())
    else:
        assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(staged)) == OK)
        board.new_game(0,true)
        var unsaved: Dictionary = board.state.duplicate(true)
        assert(unsaved != initial and unsaved != old)
        assert(board._autosave_reset_pending and not board.autosave_warning.is_empty())
        var warning: String = board.autosave_warning
        if mode == "resume_missing":
            assert(not board.resume_autosave())
            assert(board.state == unsaved and board._autosave_reset_pending and board.autosave_warning == warning)
        elif mode == "resume_ai":
            assert(old["faction"] == 1)
            board.ai_enabled = true
            assert(board.resume_autosave())
            assert(not board._autosave_reset_pending and not board.autosave_warning.is_empty())
            assert(board.state != old and not board._ai_running)
        else:
            assert(board.resume_autosave())
            assert(board.state == (initial if mode == "resume_backup" else old))
            assert(not board._autosave_reset_pending and board.autosave_warning.is_empty())
        assert(FileAccess.get_file_as_string(path) == old_bytes)
        assert(FileAccess.get_file_as_string(backup) == backup_bytes)
        assert(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(staged)))
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(staged)) == OK)
        assert(board._write_autosave())
        assert(Store.load(path) == board.state and board.autosave_warning.is_empty())
        if mode == "resume_missing":
            assert(not FileAccess.file_exists(backup))
        else:
            assert(Store._load_single(backup) == (initial if mode == "resume_backup" else old))
    assert(not board._autosave_reset_pending and not FileAccess.file_exists(staged))
    assert(Store.load(manual) == initial and FileAccess.get_file_as_string(manual) == manual_bytes)
    board.free()
    for slot in [path,manual]:
        for suffix in ["",".bak",".tmp"]:
            if FileAccess.file_exists(slot+suffix):
                assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix)) == OK)
