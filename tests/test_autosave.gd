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
