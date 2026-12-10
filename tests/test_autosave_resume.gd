extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")

func _initialize() -> void:
    call_deferred("_run")

# Simulate a finger held on a friendly unit while a save is loaded.
# The delayed release belongs to the OLD battle, not to the restored one.
func _held_touch(board: Control) -> InputEventScreenTouch:
    var down := InputEventScreenTouch.new()
    down.index = 3
    down.position = Vector2(120,200)
    down.pressed = true
    board._gui_input(down)
    assert(board.touch_active and board._touch_points.has(3))
    var up := InputEventScreenTouch.new()
    up.index = down.index
    up.position = down.position
    up.pressed = false
    return up

func _assert_input_reset(board: Control, release: InputEventScreenTouch,
        expected_state: Dictionary) -> void:
    assert(not board.touch_active)
    assert(board.touch_finger_index == -1)
    assert(board._touch_points.is_empty())
    assert(board._pinch_distance == 0.0)
    assert(board._site_overlay_key == -1 and board._site_overlay_snapshot.is_empty())
    assert(board._alert_marker_cache_key == -1 and board._alert_marker_snapshot.is_empty())
    assert(board._threat_preview_key == -1 and board._threat_preview_snapshot.is_empty())
    assert(board._compare_signature == -1)
    assert(board._ambient_accum == 0.0)
    board._gui_input(release)
    assert(board.selected_id.is_empty())
    assert(board.pending_order.is_empty())
    assert(board.state == expected_state)

func _seed_transient_cache(board: Control) -> void:
    board._site_overlay_key = 123
    board._site_overlay_snapshot = [{"stale":true}]
    board._alert_marker_cache_key = 123
    board._alert_marker_snapshot = [{"stale":true}]
    board._threat_preview_key = 123
    board._threat_preview_snapshot = {"stale":true}
    board._compare_signature = 123
    board._ambient_accum = 0.1

func _run() -> void:
    var folder := "user://tarvoka_resume_qa_" + str(OS.get_process_id()) + "_" + str(Time.get_ticks_usec())
    assert(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)) == OK)
    var path := folder + "/auto.json"
    assert(not FileAccess.file_exists(path))
    var source = Board.new()
    source.size = Vector2(800, 640)
    root.add_child(source)
    source.autosave_path = path
    source.autosave_enabled = true

    # State only, not UI selection, is written after a legal action.
    source._tap(Vector2(120, 200))
    assert(not FileAccess.file_exists(path))
    source._tap(Vector2(200, 200))
    assert(FileAccess.file_exists(path))
    var first_snapshot: Dictionary = source.state.duplicate(true)
    assert(SaveStore.load(path) == first_snapshot)

    # A new scene can restore the previous game, not a starting game.
    var restored = Board.new()
    restored.size = Vector2(800, 640)
    root.add_child(restored)
    restored.autosave_path = path
    restored.autosave_enabled = true
    assert(restored.resume_autosave())
    assert(restored.state == first_snapshot)
    assert(restored.selected_id == "")
    assert(restored.message == "Partida recuperada automaticamente.")

    # AI turn ends and the auto file contains the complete updated state.
    restored.finish_turn()
    assert(int(restored.state["faction"]) == 0)
    var after_ai: Dictionary = restored.state.duplicate(true)
    assert(SaveStore.load(path) == after_ai)

    # A terminal save remains terminal when resumed; no phantom AI action.
    var completed: Dictionary = after_ai.duplicate(true)
    for unit in completed["units"]:
        if int(unit["faction"]) == 1:
            unit["hp"] = 0
    completed["winner"] = 0
    assert(SaveStore.save(completed, path))
    var final_board = Board.new()
    final_board.size = Vector2(800, 640)
    root.add_child(final_board)
    final_board.autosave_path = path
    final_board.autosave_enabled = true
    assert(final_board.resume_autosave())
    assert(final_board.state == completed)
    final_board.finish_turn()
    assert(final_board.state == completed)

    # New Game replaces only the autosave; the manual save file is separate.
    final_board.new_game()
    assert(final_board.state["winner"] == -1)
    assert(final_board.state["units"][0]["pos"] == Vector2i(1, 2))
    assert(SaveStore.load(path) == final_board.state)
    assert(SaveStore.DEFAULT_PATH != path)

    # Invalid/missing saves never overwrite the live battle.
    var still_playing: Dictionary = final_board.state.duplicate(true)
    final_board.autosave_path = folder + "/missing.json"
    assert(not final_board.resume_autosave())
    assert(final_board.state == still_playing)

    # Failed loads preserve the current interaction, valid ones cancel it.
    final_board.autosave_enabled = false
    final_board.set_isometric(false)
    final_board.set_battery_saver(true)
    final_board.threat_preview_enabled = true
    var delayed_release: InputEventScreenTouch = _held_touch(final_board)
    _seed_transient_cache(final_board)
    assert(not final_board.load_game(final_board.autosave_path))
    assert(final_board.touch_active and final_board._touch_points.has(3))
    assert(final_board._site_overlay_key == 123)
    assert(final_board.state == still_playing)
    var previous_readout: Array = final_board._site_overlay_snapshot
    assert(final_board.load_game(path))
    _assert_input_reset(final_board,delayed_release,still_playing)
    assert(previous_readout == [{"stale":true}])
    assert(final_board.battery_saver and final_board.threat_preview_enabled)

    # The same reset applies when reusing a board for autosave recovery.
    final_board.autosave_path = path
    delayed_release = _held_touch(final_board)
    _seed_transient_cache(final_board)
    assert(final_board.resume_autosave())
    _assert_input_reset(final_board,delayed_release,still_playing)
    # And a deliberate new game must not keep old tactical readouts.
    delayed_release = _held_touch(final_board)
    _seed_transient_cache(final_board)
    final_board.new_game()
    _assert_input_reset(final_board,delayed_release,final_board.state.duplicate(true))
    assert(final_board.battery_saver and final_board.threat_preview_enabled)
    print("PASS restore transient input: manual, autosave, new game, rejected load and immutable old readout")
    for suffix in ["",".bak",".tmp"]:
        if FileAccess.file_exists(path+suffix):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix)) == OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK)

    final_board.queue_free()
    restored.queue_free()
    source.queue_free()
    print("PASS autosave: action, AI turn, resume, terminal game, reset and missing file")
    quit(0)
