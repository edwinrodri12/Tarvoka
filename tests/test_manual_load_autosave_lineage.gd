extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Saved = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Profile.begin([Saved.AUTO_PATH,Saved.MANUAL_PATH,"user://tarvoka_display_preferences_v1.cfg"]):
        push_error("Manual load lineage QA requires a pre-start isolated profile")
        quit(1)
        return
    var folder := "user://qa_manual_lineage_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)) == OK)
    for mode in ["manual","recovered","blocked","disabled","auto","rejected"]:
        _check_board(folder,str(mode))
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK)
    await _check_confirmed_menu()
    assert(Profile.finish())
    print("PASS manual load recovery lineage: six board cases and real menu confirmation, canceled/rejected load safe, manual source bytes unchanged")
    quit(0)

func _corrupt(path: String) -> void:
    var f := FileAccess.open(path,FileAccess.WRITE)
    assert(f != null)
    f.store_string("{broken")
    f.close()

func _check_board(folder: String, mode: String) -> void:
    var auto_path: String = folder+"/"+mode+"_auto.json"
    var manual: String = folder+"/"+mode+"_manual.json"
    var staged: String = auto_path+".tmp"
    var backup: String = auto_path+".bak"
    var board = Board.new()
    root.add_child(board)
    board.ai_enabled = false
    board.autosave_path = auto_path
    board.autosave_enabled = true
    board.new_game()
    var initial: Dictionary = board.state.duplicate(true)
    board.finish_turn()
    var old: Dictionary = board.state.duplicate(true)
    assert(old != initial and Store.load(auto_path) == old)
    assert(Store._load_single(backup) == initial)
    var old_bytes := FileAccess.get_file_as_string(auto_path)
    var backup_bytes := FileAccess.get_file_as_string(backup)
    var manual_prior: Dictionary = initial.duplicate(true)
    manual_prior["units"][2]["hp"] = 7
    var manual_latest: Dictionary = manual_prior.duplicate(true)
    manual_latest["units"][2]["hp"] = 6
    assert(Store.save(manual_prior,manual,false))
    assert(Store.save(manual_latest,manual))
    if mode in ["recovered","rejected"]:
        _corrupt(manual)
    if mode == "rejected":
        _corrupt(manual+".bak")
    var manual_bytes := FileAccess.get_file_as_string(manual)
    var manual_backup_bytes := FileAccess.get_file_as_string(manual+".bak")
    var expected: Dictionary = manual_prior if mode == "recovered" else manual_latest
    if mode == "blocked":
        assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(staged)) == OK)
    elif mode == "disabled":
        board.autosave_enabled = false
    if mode == "rejected":
        assert(not board.load_game(manual))
        assert(board.state == old and not board._autosave_reset_pending)
        assert(FileAccess.get_file_as_string(auto_path) == old_bytes)
        assert(FileAccess.get_file_as_string(backup) == backup_bytes)
    elif mode == "auto":
        assert(board.load_game(auto_path))
        assert(board.state == old and not board._autosave_reset_pending)
        assert(Store._load_single(backup) == old)
    else:
        assert(board.load_game(manual))
        assert(board.state == expected)
        if mode in ["blocked","disabled"]:
            assert(board._autosave_reset_pending)
            assert(FileAccess.get_file_as_string(auto_path) == old_bytes)
            assert(FileAccess.get_file_as_string(backup) == backup_bytes)
            if mode == "blocked":
                assert(not board.autosave_warning.is_empty())
                assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(staged)) == OK)
            else:
                assert(board.autosave_warning.is_empty())
                board.autosave_enabled = true
            board.finish_turn()
        assert(not board._autosave_reset_pending and board.autosave_warning.is_empty())
        var first: Dictionary = board.state.duplicate(true)
        assert(Store.load_report(auto_path) == {"state":first,"recovered":false})
        assert(not FileAccess.file_exists(backup))
        _corrupt(auto_path)
        assert(Store.load(auto_path).is_empty())
        assert(board._write_autosave())
        var first_bytes := FileAccess.get_file_as_string(auto_path)
        board.finish_turn()
        assert(FileAccess.get_file_as_string(backup) == first_bytes)
        _corrupt(auto_path)
        assert(Store.load_report(auto_path) == {"state":first,"recovered":true})
    assert(FileAccess.get_file_as_string(manual) == manual_bytes)
    assert(FileAccess.get_file_as_string(manual+".bak") == manual_backup_bytes)
    assert(not FileAccess.file_exists(staged))
    board.free()
    for slot in [auto_path,manual]:
        for suffix in ["",".bak",".tmp"]:
            if FileAccess.file_exists(slot+suffix):
                assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix)) == OK)

func _check_confirmed_menu() -> void:
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board: Control = main.board
    board.ai_enabled = false
    board.autosave_enabled = true
    board.new_game(0,true)
    var wanted: Dictionary = board.state.duplicate(true)
    assert(board.save_game(Saved.MANUAL_PATH))
    var manual_bytes := FileAccess.get_file_as_string(Saved.MANUAL_PATH)
    board.new_game(0,false)
    board.finish_turn()
    var active: Dictionary = board.state.duplicate(true)
    assert(active != wanted and FileAccess.file_exists(Saved.AUTO_PATH+".bak"))
    var active_bytes := FileAccess.get_file_as_string(Saved.AUTO_PATH)
    var backup_bytes := FileAccess.get_file_as_string(Saved.AUTO_PATH+".bak")
    main._show_home_menu()
    main.home_menu.primary_buttons["Partidas guardadas"].pressed.emit()
    var menu: Control = main.saved_matches_menu
    assert(menu.visible)
    menu.slot_buttons["manual"].pressed.emit()
    assert(menu.confirmation_panel.visible and board.state == active)
    menu.cancel_load_button.pressed.emit()
    assert(board.state == active and not board._autosave_reset_pending)
    assert(FileAccess.get_file_as_string(Saved.AUTO_PATH) == active_bytes)
    assert(FileAccess.get_file_as_string(Saved.AUTO_PATH+".bak") == backup_bytes)
    menu.slot_buttons["manual"].pressed.emit()
    menu.confirm_load_button.pressed.emit()
    assert(not menu.visible and board.state == wanted)
    assert(Store.load(Saved.AUTO_PATH) == wanted)
    assert(not FileAccess.file_exists(Saved.AUTO_PATH+".bak"))
    assert(FileAccess.get_file_as_string(Saved.MANUAL_PATH) == manual_bytes)
    board.finish_turn()
    assert(Store._load_single(Saved.AUTO_PATH+".bak") == wanted)
    _corrupt(Saved.AUTO_PATH)
    assert(Store.load_report(Saved.AUTO_PATH) == {"state":wanted,"recovered":true})
    assert(Store.load(Saved.MANUAL_PATH) == wanted)
    assert(FileAccess.get_file_as_string(Saved.MANUAL_PATH) == manual_bytes)
    main.queue_free()
    await process_frame
