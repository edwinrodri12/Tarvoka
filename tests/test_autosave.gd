extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Store = preload("res://scripts/core/SaveStore.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var folder := "user://tarvoka_autosave_qa_" + str(OS.get_process_id()) + "_" + str(Time.get_ticks_usec())
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)) == OK)
    var path := folder + "/auto.json"
    var manual := folder + "/manual.json"
    var board = Board.new()
    board.size = Vector2(800, 640)
    root.add_child(board)
    board.ai_enabled = false
    board.autosave_path = path
    board.autosave_enabled = true
    assert(not board.resume_autosave())
    var original: Dictionary = board.state.duplicate(true)
    assert(board.save_game(manual))
    board._tap(Vector2(120, 200))
    board._tap(Vector2(200, 200))
    assert(board.state["units"][0]["pos"] == Vector2i(2, 2))
    var moved: Dictionary = board.state.duplicate(true)
    assert(Store.load(path) == moved)
    assert(Store.load(manual) == original)
    board.finish_turn()
    var next_turn: Dictionary = board.state.duplicate(true)
    assert(Store.load(path) == next_turn)
    board.queue_free()
    # A fresh instance must restore from disk without requiring manual Load.
    var resumed = Board.new()
    resumed.size = Vector2(800, 640)
    root.add_child(resumed)
    resumed.ai_enabled = false
    resumed.autosave_path = path
    resumed.autosave_enabled = true
    assert(resumed.resume_autosave())
    assert(resumed.state == next_turn)
    assert(resumed.selected_id == "")
    resumed.new_game()
    assert(resumed.state == original)
    assert(Store.load(path) == original)
    assert(Store.load(manual) == original)
    # Corrupt autosave must not destroy a valid fresh battle or the manual save.
    var f := FileAccess.open(path, FileAccess.WRITE)
    assert(f != null)
    f.store_string("{corrupt")
    f.close()
    var fresh: Dictionary = resumed.state.duplicate(true)
    assert(not resumed.resume_autosave())
    assert(resumed.state == fresh)
    assert(Store.load(manual) == original)
    resumed.queue_free()
    for suffix in ["", ".bak", ".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
        DirAccess.remove_absolute(ProjectSettings.globalize_path(manual + suffix))
    _check_failed_write_lifecycle(folder)
    _check_failed_reset_retries(folder)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK)
    print("PASS autosave: actions, turn, restart, resume, corrupt data and manual-save isolation")
    quit(0)


# Exercise the actual board action and phase paths, not a mocked store.
func _check_failed_write_lifecycle(folder: String) -> void:
    var path := folder + "/failure_auto.json"
    var manual := folder + "/failure_manual.json"
    var staged := path + ".tmp"
    var board = Board.new()
    board.size = Vector2(800,640)
    root.add_child(board)
    board.ai_enabled = false
    board.autosave_path = path
    board.autosave_enabled = true
    board.new_game()
    var original: Dictionary = board.state.duplicate(true)
    assert(Store.load(path) == original)
    assert(board.autosave_warning.is_empty())
    assert(board.save_game(manual))
    var auto_bytes := FileAccess.get_file_as_string(path)
    var manual_bytes := FileAccess.get_file_as_string(manual)
    assert(not auto_bytes.is_empty() and not manual_bytes.is_empty())

    # An actual directory at the staging path prevents the write before
    # any committed file can be rotated. Tactical movement still works.
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(staged)) == OK)
    board._tap(Vector2(120,200))
    board._tap(Vector2(200,200))
    assert(board.state["units"][0]["pos"] == Vector2i(2,2))
    assert(not board.autosave_warning.is_empty())
    var moved: Dictionary = board.state.duplicate(true)
    assert(moved != original)
    assert(Store.load_report(path) == {"state":original,"recovered":false})
    assert(FileAccess.get_file_as_string(path) == auto_bytes)
    assert(not FileAccess.file_exists(path+".bak"))
    assert(FileAccess.get_file_as_string(manual) == manual_bytes)
    assert(Store.load(manual) == original)

    # A fresh board can still restore the last committed state while
    # the original board retains the move in memory.
    var recovered = Board.new()
    root.add_child(recovered)
    recovered.ai_enabled = false
    recovered.autosave_path = path
    recovered.autosave_enabled = true
    assert(recovered.resume_autosave())
    assert(recovered.state == original and board.state == moved)
    assert(FileAccess.get_file_as_string(path) == auto_bytes)
    assert(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(staged)))
    recovered.queue_free()

    # Removing the obstruction permits a real phase completion to
    # persist current progress and clear the warning without a manual save.
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(staged)) == OK)
    board.finish_turn()
    var next_turn: Dictionary = board.state.duplicate(true)
    assert(next_turn["faction"] == 1 and next_turn != moved)
    assert(next_turn["units"][0]["pos"] == Vector2i(2,2))
    assert(board.autosave_warning.is_empty())
    assert(Store.load(path) == next_turn)
    assert(Store._load_single(path+".bak") == original)
    assert(not FileAccess.file_exists(staged))
    assert(FileAccess.get_file_as_string(manual) == manual_bytes)
    assert(Store.load(manual) == original)

    # The next board restores the completed phase, never the failed
    # intermediate write. Both reads must leave committed bytes untouched.
    var next_bytes := FileAccess.get_file_as_string(path)
    var resumed = Board.new()
    root.add_child(resumed)
    resumed.ai_enabled = false
    resumed.autosave_path = path
    resumed.autosave_enabled = true
    assert(resumed.resume_autosave())
    assert(resumed.state == next_turn and resumed.selected_id.is_empty())
    assert(FileAccess.get_file_as_string(path) == next_bytes)
    assert(FileAccess.get_file_as_string(path+".bak") == auto_bytes)
    assert(FileAccess.get_file_as_string(manual) == manual_bytes)
    resumed.queue_free()
    board.queue_free()
    for slot in [path,manual]:
        for suffix in ["",".bak",".tmp"]:
            if FileAccess.file_exists(slot+suffix):
                assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix)) == OK)
    print("PASS autosave failure lifecycle: real move, warning, committed recovery, turn retry and manual isolation")


# An intentional reset must remain a reset across failed saves. Restoring
# the previous committed autosave explicitly is different from continuing
# the new in-memory battle or loading a separate manual snapshot.
func _check_failed_reset_retries(folder: String) -> void:
    var checked := 0
    for mode in ["continue","resume","menu_auto","manual"]:
        var path: String = folder + "/reset_" + str(mode) + ".json"
        var manual: String = folder + "/reset_" + str(mode) + "_manual.json"
        var staged: String = path + ".tmp"
        var board = Board.new()
        root.add_child(board)
        board.size = Vector2(800,640)
        board.ai_enabled = false
        board.autosave_path = path
        board.autosave_enabled = true
        board.new_game()
        var original: Dictionary = board.state.duplicate(true)
        assert(board.save_game(manual))
        board._tap(Vector2(120,200))
        board._tap(Vector2(200,200))
        var old: Dictionary = board.state.duplicate(true)
        assert(old != original and Store.load(path) == old)
        assert(Store._load_single(path+".bak") == original)
        var old_bytes := FileAccess.get_file_as_string(path)
        var backup_bytes := FileAccess.get_file_as_string(path+".bak")
        var manual_bytes := FileAccess.get_file_as_string(manual)
        # Actual filesystem obstruction: a failed first reset and a failed
        # subsequent phase must preserve both committed old files.
        assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(staged)) == OK)
        board.new_game(0,true)
        assert(board.state != old and board.state != original)
        assert(board._autosave_reset_pending and not board.autosave_warning.is_empty())
        board.finish_turn()
        assert(board._autosave_reset_pending and not board.autosave_warning.is_empty())
        assert(FileAccess.get_file_as_string(path) == old_bytes)
        assert(FileAccess.get_file_as_string(path+".bak") == backup_bytes)
        assert(FileAccess.get_file_as_string(manual) == manual_bytes)
        assert(not board.load_game(folder+"/missing_reset.json"))
        assert(board._autosave_reset_pending)
        if mode == "resume":
            assert(board.resume_autosave())
            assert(board.state == old and not board._autosave_reset_pending)
        elif mode == "menu_auto":
            assert(board.load_game(path))
            assert(board.state == old and not board._autosave_reset_pending)
            assert(not board.autosave_warning.is_empty())
        elif mode == "manual":
            assert(board.load_game(manual))
            assert(board.state == original and board._autosave_reset_pending)
            assert(not board.autosave_warning.is_empty())
        # Temporarily disabling writes cannot consume the pending reset.
        board.autosave_enabled = false
        assert(not board._write_autosave())
        assert(board._autosave_reset_pending == (mode not in ["resume","menu_auto"]))
        board.autosave_enabled = true
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(staged)) == OK)
        board.finish_turn()
        var first: Dictionary = board.state.duplicate(true)
        assert(not board._autosave_reset_pending and board.autosave_warning.is_empty())
        assert(Store.load_report(path) == {"state":first,"recovered":false})
        if mode in ["resume","menu_auto"]:
            assert(Store._load_single(path+".bak") == old)
        else:
            assert(not FileAccess.file_exists(path+".bak"))
        assert(not FileAccess.file_exists(staged))
        # After the retry commits, normal recovery history starts with
        # this new checkpoint, never a different battle's stale backup.
        var first_bytes := FileAccess.get_file_as_string(path)
        board.finish_turn()
        assert(Store.load(path) == board.state)
        assert(FileAccess.get_file_as_string(path+".bak") == first_bytes)
        var corrupt := FileAccess.open(path,FileAccess.WRITE)
        assert(corrupt != null)
        corrupt.store_string("{broken primary")
        corrupt.close()
        assert(Store.load_report(path) == {"state":first,"recovered":true})
        assert(board.resume_autosave() and board.state == first)
        assert(FileAccess.get_file_as_string(manual) == manual_bytes)
        assert(Store.load(manual) == original)
        board.free()
        for slot in [path,manual]:
            for suffix in ["",".bak",".tmp"]:
                if FileAccess.file_exists(slot+suffix):
                    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix)) == OK)
        checked += 1
    assert(checked == 4)
    print("PASS autosave reset retry: four real blocked resets, explicit restores, manual isolation and new recovery history")
