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
    _check_ai_checkpoint_replay_matrix(folder)
    for suffix in ["",".bak",".tmp"]:
        if FileAccess.file_exists(path+suffix):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix)) == OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK)

    final_board.queue_free()
    restored.queue_free()
    source.queue_free()
    print("PASS autosave: action, AI turn, resume, terminal game, reset and missing file")
    quit(0)


# Capture authoritative actions only: pacing-specific visual metadata is not
# part of the portable battle state or the replay contract.
func _record_actions(board: Control, actions: Array) -> void:
    board.tactical_action_committed.connect(func(facts: Dictionary):
        actions.append({"kind":facts["kind"],"unit_id":facts["unit_id"],
            "result":facts["result"].duplicate(true)}))

func _write_checkpoint_fixture(path: String, contents: String) -> void:
    var file := FileAccess.open(path,FileAccess.WRITE)
    assert(file != null)
    file.store_string(contents)
    file.close()

func _check_ai_checkpoint_replay_matrix(folder: String) -> void:
    var cases := 0
    # Small real battles with three rule combinations, including fog, relays
    # and finite economy/weather. Do not change the approved AI decisions.
    for mode in range(3):
        var fast = Board.new()
        root.add_child(fast)
        fast.new_game(0,true,mode==1,mode==1,false,mode==2,false,0,0,
            Vector2i(10,8),{},"rain" if mode==2 else "clear",mode==2)
        var initial: Dictionary = fast.state.duplicate(true)
        var reference_actions: Array = []
        var reference_phases: Array = []
        _record_actions(fast,reference_actions)
        fast.tactical_phase_completed.connect(func(side: int): reference_phases.append(side))
        fast.finish_turn()
        var expected: Dictionary = fast.state.duplicate(true)
        var expected_report: String = fast.last_enemy_turn_report
        assert(reference_actions.size() > 0 and reference_phases == [0,1])
        assert(expected["faction"] == 0)
        fast.free()

        for interrupted in [0,1]:
            for fallback in [false,true]:
                var path := folder + "/ai_%d_%d_%d.json" % [mode,interrupted,int(fallback)]
                var manual := path.trim_suffix(".json") + "_manual.json"
                assert(SaveStore.save(initial,manual,false))
                var manual_bytes := FileAccess.get_file_as_string(manual)
                var paced = Board.new()
                root.add_child(paced)
                paced.state = initial.duplicate(true)
                paced.autosave_path = path
                paced.autosave_enabled = true
                paced.set_ai_detailed(true)
                paced.finish_turn()
                assert(paced._ai_running)
                var checkpoint: Dictionary = SaveStore.load(path)
                assert(checkpoint["faction"] == 1)
                var checkpoint_bytes := FileAccess.get_file_as_string(path)
                if interrupted == 1:
                    assert(paced._advance_ai_action())
                    assert(paced.state == reference_actions[0]["result"]["state"])
                assert(paced._ai_running and not paced.save_game(manual))
                assert(FileAccess.get_file_as_string(path) == checkpoint_bytes)
                assert(FileAccess.get_file_as_string(manual) == manual_bytes)
                assert(SaveStore.load(path) == checkpoint)
                # Destroy the interrupted instance; nothing can finish its
                # remaining animation or save on behalf of the replacement.
                paced.free()

                if fallback:
                    assert(DirAccess.rename_absolute(ProjectSettings.globalize_path(path),
                        ProjectSettings.globalize_path(path+".bak")) == OK)
                    _write_checkpoint_fixture(path,"{broken")
                    # A valid but uncommitted future state must not win
                    # recovery over the last committed AI-phase checkpoint.
                    var staged := path.trim_suffix(".json")+"_stage.json"
                    assert(SaveStore.save(expected,staged,false))
                    assert(DirAccess.rename_absolute(ProjectSettings.globalize_path(staged),
                        ProjectSettings.globalize_path(path+".tmp")) == OK)
                    assert(SaveStore.load_report(path) == {"state":checkpoint,"recovered":true})

                var recovered = Board.new()
                root.add_child(recovered)
                recovered.autosave_path = path
                recovered.autosave_enabled = true
                recovered.set_ai_detailed(true)
                var replay_actions: Array = []
                var replay_phases: Array = []
                _record_actions(recovered,replay_actions)
                recovered.tactical_phase_completed.connect(func(side: int): replay_phases.append(side))
                assert(recovered.resume_autosave())
                assert(not recovered._ai_running and recovered.state == expected)
                assert(replay_actions == reference_actions and replay_phases == [1])
                assert(recovered.last_enemy_turn_report == expected_report)
                assert(recovered.autosave_warning.is_empty())
                assert(SaveStore.load_report(path) == {"state":expected,"recovered":false})
                assert(FileAccess.get_file_as_string(path+".bak") == checkpoint_bytes)
                assert(not FileAccess.file_exists(path+".tmp"))
                assert(FileAccess.get_file_as_string(manual) == manual_bytes)
                var completed_bytes := FileAccess.get_file_as_string(path)
                recovered.free()

                # Reopening the completed human checkpoint must not replay
                # any enemy action, advance another phase or rewrite saves.
                var reopened = Board.new()
                root.add_child(reopened)
                reopened.autosave_path = path
                reopened.autosave_enabled = true
                var duplicate_actions: Array = []
                var duplicate_phases: Array = []
                _record_actions(reopened,duplicate_actions)
                reopened.tactical_phase_completed.connect(func(side: int): duplicate_phases.append(side))
                assert(reopened.resume_autosave())
                assert(reopened.state == expected and not reopened._ai_running)
                assert(duplicate_actions.is_empty() and duplicate_phases.is_empty())
                assert(FileAccess.get_file_as_string(path) == completed_bytes)
                assert(FileAccess.get_file_as_string(path+".bak") == checkpoint_bytes)
                assert(FileAccess.get_file_as_string(manual) == manual_bytes)
                reopened.free()
                for slot in [path,manual]:
                    for suffix in ["",".bak",".tmp"]:
                        if FileAccess.file_exists(slot+suffix):
                            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix)) == OK)
                cases += 1
    assert(cases == 12)
    print("PASS AI checkpoint replay matrix: 12 interrupted phases, exact actions, backup recovery and no duplicate replay")
