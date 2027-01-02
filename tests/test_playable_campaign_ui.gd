extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Chapter = preload("res://scripts/ui/CampaignChapter01.gd")
const Main = preload("res://scripts/ui/Main.gd")
const Mission = preload("res://scripts/core/CampaignMission.gd")
const Store = preload("res://scripts/core/CampaignStore.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const NativeTerrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Weather = preload("res://scripts/core/Weather.gd")

const CAMPAIGN_TEST := "user://tarvoka_campaign_c01_test_ui.json"
const SKIRMISH_TEST := "user://tarvoka_battle_test_story.json"

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_test")

func _cleanup(path: String) -> void:
    for suffix in ["",".tmp",".bak"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func _touch_native(view: Control, index: int, point: Vector2, pressed: bool, canceled: bool = false) -> void:
    var event := InputEventScreenTouch.new()
    event.index = index
    event.position = point
    event.pressed = pressed
    event.canceled = canceled
    view._on_input(event)

func _test_native_gestures(screen: Control) -> void:
    var view: Control = screen.native_board
    var cell := Vector2i(1,2)
    # Where the tile is seen: the full screen flattens the relief.
    var world: Vector3 = view.scene.transform*(NativeTerrain.world_at(cell)+Vector3.UP*NativeTerrain.height_at(view.cells,cell))
    var point: Vector2 = view.camera.unproject_position(world)*view.holder.size/Vector2(view.preview.size)
    assert(view.pick_cell(point)==cell)
    var extent: Vector2 = view.holder.size
    for outside in [Vector2(-0.01,point.y),Vector2(extent.x,point.y),Vector2(point.x,-0.01),Vector2(point.x,extent.y),Vector2(NAN,point.y),Vector2(point.x,INF)]:
        assert(view.pick_cell(outside)==Vector2i(-1,-1))
    var picks: Array[Vector2i] = []
    var record: Callable = func(value: Vector2i): picks.append(value)
    view.cell_pressed.connect(record)
    var before: Dictionary = screen.board.state.duplicate(true)
    var start_focus: Vector3 = view.focus
    var start_zoom: float = view.zoom_factor
    for value in [NAN,INF,-1.0,0.0]:
        view.set_zoom_factor(value)
    view._pan_by(Vector2(NAN,0))
    var wheel := InputEventMouseButton.new()
    wheel.button_index = MOUSE_BUTTON_WHEEL_UP
    wheel.position = point
    wheel.pressed = true
    wheel.canceled = true
    view._on_input(wheel)
    assert(view.focus==start_focus and view.zoom_factor==start_zoom)
    _touch_native(view,0,point,true)
    var substitute := Camera3D.new()
    view.preview.add_child(substitute)
    substitute.make_current()
    assert(view.pick_cell(point)==Vector2i(-1,-1))
    view.set_zoom_factor(2.0)
    view._pan_by(Vector2(50,0))
    _touch_native(view,0,point,false)
    assert(view._touch_points.is_empty() and picks.is_empty())
    view.camera.make_current()
    substitute.free()
    assert(view.pick_cell(point)==cell)
    _touch_native(view,0,point,true)
    assert(view._touch_points.size()==1)
    view._last_input_extent=Vector2.ZERO
    view._resize_target()
    _touch_native(view,0,point,false)
    assert(view._touch_points.is_empty() and picks.is_empty())
    assert(view.focus==start_focus and view.zoom_factor==start_zoom)
    _touch_native(view,0,point,true)
    _touch_native(view,0,point,false,true)
    assert(picks.is_empty())
    _touch_native(view,0,point,true)
    view._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    _touch_native(view,0,point,false)
    assert(picks.is_empty() and view._touch_points.is_empty())
    _touch_native(view,0,point,true)
    _touch_native(view,0,Vector2(NAN,point.y),false)
    assert(picks.is_empty() and view._touch_points.is_empty())
    _touch_native(view,0,point,true)
    _touch_native(view,1,point+Vector2(40,0),true)
    var drag := InputEventScreenDrag.new()
    drag.index = 1
    drag.position = point+Vector2(80,0)
    view._on_input(drag)
    assert(view.zoom_factor>1.0)
    _touch_native(view,1,drag.position,false)
    _touch_native(view,0,point,false)
    assert(picks.is_empty())
    view.frame_map()
    _touch_native(view,0,point,true)
    _touch_native(view,0,point+Vector2(1,0),true)
    assert(view._touch_suppressed and view._touch_origin==point)
    _touch_native(view,0,point,false)
    assert(picks.is_empty())
    _touch_native(view,0,Vector2(-0.01,point.y),true)
    assert(view._touch_points.is_empty())
    _touch_native(view,0,Vector2(0.01,point.y),false)
    assert(picks.is_empty())
    var desktop := InputEventMouseButton.new()
    desktop.button_index = MOUSE_BUTTON_LEFT
    desktop.position = point
    desktop.pressed = true
    view._on_input(desktop)
    assert(view._pressed)
    desktop.pressed = false
    desktop.canceled = true
    view._on_input(desktop)
    assert(not view._pressed and picks.is_empty())
    desktop.canceled = false
    desktop.pressed = true
    view._on_input(desktop)
    _touch_native(view,0,point,true)
    assert(not view._pressed)
    _touch_native(view,0,point,false,true)
    desktop.pressed = false
    view._on_input(desktop)
    assert(picks.is_empty())
    _touch_native(view,0,point,true)
    _touch_native(view,0,point,false)
    assert(picks==[cell])
    var mouse := InputEventMouseButton.new()
    mouse.device = InputEvent.DEVICE_ID_EMULATION
    mouse.button_index = MOUSE_BUTTON_LEFT
    mouse.position = point
    mouse.pressed = true
    view._on_input(mouse)
    mouse.pressed = false
    view._on_input(mouse)
    assert(picks==[cell] and screen.board.state==before)
    view.cell_pressed.disconnect(record)

func _test() -> void:
    _cleanup(CAMPAIGN_TEST)
    _cleanup(SKIRMISH_TEST)
    var normal_battle: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,1),"line"),
        Roles.make_unit("X",1,Vector2i(8,6),"line")],
        Scenarios.terrain(0))
    assert(SaveStore.save(normal_battle,SKIRMISH_TEST))
    var skirmish_before: String = FileAccess.get_file_as_string(SKIRMISH_TEST)

    var screen := Chapter.new()
    screen.checkpoint_path = CAMPAIGN_TEST
    root.add_child(screen)
    # The scene file gives the screen its size; here only the script is used.
    screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await process_frame
    assert(screen.board != null)
    assert(screen.board.iso_enabled)
    assert(screen.board.autosave_enabled == false)
    assert(screen.board.campaign_markers == [Vector2i(4,2),Vector2i(5,5)])
    assert(screen.mission["id"] == "C01")
    assert(screen.mission["status"] == "active")
    assert(screen.mission["events_seen"] == ["C01_START"])
    assert(screen.objective_label.text.contains("balizas"))
    assert(screen.progress_label.text.contains("0/2"))
    assert(screen.dialogue_label.text.contains("PACTO ESCARLATA"))
    assert(Store.load(CAMPAIGN_TEST) == screen.mission)
    var original_c01: String = FileAccess.get_file_as_string(CAMPAIGN_TEST)
    var initial_transcript: String = screen.radio_history.transcript_label.text
    assert(screen.radio_history.visible and not screen.radio_history.transcript_label.visible)
    screen.radio_history.toggle.pressed.emit()
    assert(screen.radio_history.transcript_label.visible and initial_transcript.contains("PACTO ESCARLATA"))
    assert(not initial_transcript.contains("Nudo Siete"))
    assert(FileAccess.get_file_as_string(CAMPAIGN_TEST)==original_c01)
    screen.radio_history.toggle.pressed.emit()
    assert(not screen.radio_history.transcript_label.visible)
    screen.use_native_3d = true
    screen._sync_native()
    await process_frame
    assert(screen.native_board.visible and screen.native_board.scene != null)
    assert(screen.native_board.scene.get_meta("render_stats")["units"]["fallback_markers"] == 0)
    var before_native: Dictionary = screen.board.state.duplicate(true)
    _test_native_gestures(screen)
    # Apply a visual-only night/rain fixture without touching the mission.
    var weather_field: Dictionary = before_native.duplicate(true)
    weather_field["weather"] = Weather.RAIN
    var native: Control = screen.native_board
    var old_touch: Vector2 = native.holder.size*0.5
    _touch_native(native,0,old_touch,true)
    assert(native._touch_points.size()==1)
    assert(native.sync_board(weather_field,"",Vector2i(-1,-1),{},{},{},false,0,{},true))
    assert(native._touch_points.is_empty())
    _touch_native(native,0,old_touch,false)
    assert(screen.board.state==before_native)
    native._climate.advance(2.0,false)
    assert(native._climate.mode==Weather.RAIN and native._climate.weights().x==1.0)
    assert(native.preview.get_node("CampaignSun").light_energy<0.45)
    assert(screen.board.state==before_native)
    screen._sync_native()
    assert(screen.board.state == before_native)
    assert(FileAccess.get_file_as_string(CAMPAIGN_TEST) == original_c01)
    screen.use_native_3d = false
    screen._sync_native()
    assert(not screen.native_board.visible)
    for invalid in ["user://tarvoka_campaign_c02_test_isolation.json",
            "user://tarvoka_campaign_c03_test_isolation.json",
            "user://tarvoka_campaign_c04_test_isolation.json",
            "user://tarvoka_campaign_c01_../test.json","user://tarvoka_campaign_c01_.json",
            "user://tarvoka_campaign_c01_dot.name.json",SKIRMISH_TEST,CAMPAIGN_TEST+".bak"]:
        assert(not Store.save(screen.mission,invalid) and Store.load(invalid).is_empty())
    assert(FileAccess.get_file_as_string(CAMPAIGN_TEST) == original_c01)
    assert(FileAccess.get_file_as_string(SKIRMISH_TEST) == skirmish_before)
    print("PASS C01 save isolation: foreign chapters and invalid namespaces rejected")
    assert(not screen.end_button.disabled)

    # Commit a real move using the board's existing authoritative Session.
    screen.board.selected_id = "C01_N1"
    var legal: Dictionary = {"unit_id":"C01_N1","cell":Vector2i(1,3),"kind":"move","target_id":""}
    assert(screen.board._commit_order(legal))
    assert(Store.load(CAMPAIGN_TEST) == screen.mission)
    var moved := false
    for u in screen.board.state["units"]:
        if str(u["id"]) == "C01_N1":
            moved = u["pos"] == Vector2i(1,3)
    assert(moved)
    assert(FileAccess.get_file_as_string(SKIRMISH_TEST) == skirmish_before)
    assert(not screen.board.campaign_locked)
    screen.queue_free()
    await process_frame

    var resumed := Chapter.new()
    resumed.checkpoint_path = CAMPAIGN_TEST
    root.add_child(resumed)
    await process_frame
    assert(resumed.mission["status"] == "active")
    assert(resumed.mission["events_seen"] == ["C01_START"])
    assert(resumed.board.state == resumed.mission["battle"])
    assert(resumed.notice_label.text.contains("reanudado"))
    assert(resumed.radio_history.transcript_label.text==initial_transcript and not resumed.radio_history.transcript_label.visible)
    assert(FileAccess.get_file_as_string(SKIRMISH_TEST) == skirmish_before)

    # Exercise actual turn transitions through Session (without AI moving
    # the markers), and pass the confirmed phases through board signals.
    var setup: Dictionary = resumed.board.state.duplicate(true)
    setup["units"][0]["pos"] = Vector2i(4,2)
    setup["units"][1]["pos"] = Vector2i(5,5)
    var blue: Dictionary = Session.end_turn(setup)
    assert(blue["valid"])
    resumed.board.state = blue["state"]
    resumed.board.tactical_phase_completed.emit(0)
    assert(resumed.mission["status"] == "holding")
    assert(resumed.mission["hold_pending"])
    assert(Store.load(CAMPAIGN_TEST) == resumed.mission)
    var red: Dictionary = Session.end_turn(resumed.board.state)
    assert(red["valid"])
    resumed.board.state = red["state"]
    resumed.board.tactical_phase_completed.emit(1)
    assert(resumed.mission["status"] == "completed")
    assert(resumed.board.campaign_locked)
    assert(Mission.available_unlocks(resumed.mission) == ["G01"])
    assert(resumed.progress_label.text.contains("VICTORIA"))
    assert(resumed.dialogue_label.text.contains("ALIANZA NORTE"))
    assert(resumed.radio_history.transcript_label.text.contains("mantengamos abiertas"))
    var terminal_transcript: String = resumed.radio_history.transcript_label.text
    assert(resumed.end_button.disabled)
    assert(Store.load(CAMPAIGN_TEST) == resumed.mission)
    assert(FileAccess.get_file_as_string(SKIRMISH_TEST) == skirmish_before)
    resumed.queue_free()
    await process_frame

    var finished := Chapter.new()
    finished.checkpoint_path = CAMPAIGN_TEST
    root.add_child(finished)
    await process_frame
    assert(finished.mission["status"] == "completed")
    assert(finished.board.campaign_locked)
    assert(finished.progress_label.text.contains("VICTORIA"))
    assert(finished.radio_history.transcript_label.text==terminal_transcript)
    # Explicit replay does not delete the skirmish checkpoint.
    finished.radio_history.toggle.pressed.emit()
    assert(finished.radio_history.transcript_label.visible)
    # A blocked transaction must preserve the completed mission and its
    # visible radio history instead of starting an unsaved new battle.
    var completed_before: Dictionary = finished.mission.duplicate(true)
    var board_before: Dictionary = finished.board.state.duplicate(true)
    var completed_bytes: PackedByteArray = FileAccess.get_file_as_bytes(CAMPAIGN_TEST)
    var blocked: String = ProjectSettings.globalize_path(CAMPAIGN_TEST+".tmp")
    assert(DirAccess.make_dir_absolute(blocked)==OK)
    finished._start_fresh()
    assert(finished.mission==completed_before and finished.board.state==board_before)
    assert(finished.radio_history.transcript_label.visible and finished.radio_history.transcript_label.text==terminal_transcript)
    assert(FileAccess.get_file_as_bytes(CAMPAIGN_TEST)==completed_bytes and finished.notice_label.text.contains("No se pudo guardar"))
    assert(DirAccess.remove_absolute(blocked)==OK)
    finished._start_fresh()
    assert(not finished.radio_history.transcript_label.visible and finished.radio_history.transcript_label.text==initial_transcript)
    assert(finished.mission["status"] == "active")
    assert(finished.mission["events_seen"] == ["C01_START"])
    assert(FileAccess.get_file_as_string(SKIRMISH_TEST) == skirmish_before)
    var valid_start: String = FileAccess.get_file_as_string(CAMPAIGN_TEST)
    finished.queue_free()
    await process_frame
    _cleanup(CAMPAIGN_TEST)
    var invalid_file := FileAccess.open(CAMPAIGN_TEST,FileAccess.WRITE)
    assert(invalid_file!=null)
    invalid_file.store_string("{}")
    invalid_file.close()
    var review := Chapter.new()
    review.checkpoint_path = CAMPAIGN_TEST
    root.add_child(review)
    await process_frame
    assert(review.mission.is_empty() and review.board.campaign_locked and not review.board.visible)
    assert(review.end_button.disabled and review.restart_button.text=="INICIAR DE NUEVO")
    assert(FileAccess.get_file_as_string(CAMPAIGN_TEST)=="{}")
    review._ask_restart()
    assert(review._restart_pending)
    review.restart_dialog.hide()
    review.restart_dialog.canceled.emit()
    assert(not review._restart_pending and review.mission.is_empty())
    review.restart_dialog.confirmed.emit()
    assert(FileAccess.get_file_as_string(CAMPAIGN_TEST)=="{}")
    review._ask_restart()
    assert(review._restart_pending)
    var repaired := FileAccess.open(CAMPAIGN_TEST,FileAccess.WRITE)
    assert(repaired!=null)
    repaired.store_string(valid_start)
    repaired.close()
    review.restart_dialog.hide()
    review.restart_dialog.confirmed.emit()
    assert(review.mission.is_empty() and review.restart_button.text=="REANUDAR")
    assert(FileAccess.get_file_as_string(CAMPAIGN_TEST)==valid_start)
    review._ask_restart()
    assert(not review.mission.is_empty() and review.board.visible and not review.board.campaign_locked)
    assert(FileAccess.get_file_as_string(CAMPAIGN_TEST)==valid_start)
    assert(FileAccess.get_file_as_string(SKIRMISH_TEST)==skirmish_before)
    review.queue_free()
    await process_frame
    print("PASS C01 guarded restart: failed save, unreadable checkpoint, stale confirmation and safe resume")

    # The main menu must present a live entry point instead of an inert label.
    var menu := Main.new()
    root.add_child(menu)
    await process_frame
    assert(menu.campaign_button != null)
    assert(menu.campaign_button.text.contains("HISTORIA"))
    assert(menu.campaign_button.visible)
    menu.queue_free()
    await process_frame
    _cleanup(CAMPAIGN_TEST)
    _cleanup(SKIRMISH_TEST)
    print("PASS C01 radio history: read-only transcript, resume, terminal history and reset")
    print("Playable Campaign C01: UI, turn bridge, dialogue, victory and isolated save PASS.")
    quit()
