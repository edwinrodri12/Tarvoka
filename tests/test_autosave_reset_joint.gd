extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Store = preload("res://scripts/core/SaveStore.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var folder := "user://tarvoka_joint_reset_qa_" + str(OS.get_process_id()) + "_" + str(Time.get_ticks_usec())
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)) == OK)
    for mode in ["backup_directory","primary_directory"]:
        _check_blocked_promotion(folder,str(mode))
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK)
    print("PASS joint autosave reset promotion: two real blocked promotions preserve prior checkpoint, retry clears lineage and manual bytes stay exact")
    quit(0)

func _check_blocked_promotion(root_path: String, mode: String) -> void:
    var path: String = root_path + "/" + mode + ".json"
    var manual: String = root_path + "/" + mode + "_manual.json"
    var backup: String = path + ".bak"
    var staged: String = path + ".tmp"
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
    var old_bytes := FileAccess.get_file_as_string(path)
    # Obstruct the reset AFTER a valid staging write, rather than preventing
    # staging itself. In both cases a committed old checkpoint still exists.
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(backup)) == OK)
    var blocked: String = backup
    if mode == "primary_directory":
        assert(DirAccess.rename_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(backup)) == OK)
        blocked = path
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(blocked)) == OK)
    var marker := FileAccess.open(blocked+"/marker.txt",FileAccess.WRITE)
    assert(marker != null)
    marker.store_string("keep this obstruction")
    marker.close()
    var old_report: Dictionary = {"state":old,"recovered":mode=="primary_directory"}
    assert(Store.load_report(path) == old_report)
    board.new_game(0,true)
    var unsaved: Dictionary = board.state.duplicate(true)
    assert(unsaved != old and unsaved != initial)
    assert(board._autosave_reset_pending and not board.autosave_warning.is_empty())
    assert(not FileAccess.file_exists(staged))
    assert(Store.load_report(path) == old_report)
    assert(FileAccess.get_file_as_string(blocked+"/marker.txt") == "keep this obstruction")
    assert(FileAccess.get_file_as_string(backup if mode=="primary_directory" else path) == old_bytes)
    # Another real phase cannot accidentally rotate the abandoned campaign
    # into the recovery history while the obstruction is still present.
    board.finish_turn()
    assert(board._autosave_reset_pending and not board.autosave_warning.is_empty())
    assert(Store.load_report(path) == old_report and not FileAccess.file_exists(staged))
    assert(FileAccess.get_file_as_string(manual) == manual_bytes)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked+"/marker.txt")) == OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked)) == OK)
    board.finish_turn()
    var first: Dictionary = board.state.duplicate(true)
    assert(not board._autosave_reset_pending and board.autosave_warning.is_empty())
    assert(Store.load_report(path) == {"state":first,"recovered":false})
    assert(not FileAccess.file_exists(backup) and not FileAccess.file_exists(staged))
    var first_bytes := FileAccess.get_file_as_string(path)
    board.finish_turn()
    assert(Store.load(path) == board.state)
    assert(FileAccess.get_file_as_string(backup) == first_bytes)
    var corrupt := FileAccess.open(path,FileAccess.WRITE)
    assert(corrupt != null)
    corrupt.store_string("{corrupt after successful reset")
    corrupt.close()
    assert(Store.load_report(path) == {"state":first,"recovered":true})
    assert(board.resume_autosave() and board.state == first)
    assert(Store.load(manual) == initial and FileAccess.get_file_as_string(manual) == manual_bytes)
    board.free()
    for slot in [path,manual]:
        for suffix in ["",".bak",".tmp"]:
            if FileAccess.file_exists(slot+suffix):
                assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix)) == OK)
