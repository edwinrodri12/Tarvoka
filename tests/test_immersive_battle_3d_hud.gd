extends SceneTree

const Storage = preload("res://tests/helpers/ExternalQaProfile.gd")

const Hints = preload("res://scripts/core/TacticalHints.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Orders = preload("res://scripts/ui/Battle3DOrders.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Storage.begin(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg", "user://tarvoka_3d_replace_ci.json", "user://tarvoka_3d_replace_missing_ci.json"]):
        push_error("immersive_battle_3d_hud QA requires a pre-start isolated profile; use tools/run_isolated_godot_qa.py")
        quit(1)
        return
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main.board.require_order_confirmation = true
    # Deterministic live match; fog + real economy exercise the HUD.
    main.board.new_game(0,false,true,false,false,true,false,0,0,Vector2i(10,8))
    var baseline: Dictionary = main.board.state.duplicate(true)
    # Respect a disabled minimap even on lazy creation of the 3D view.
    main._minimap_preference = false
    main._apply_minimap_visibility()
    main._open_battle_3d()
    var view: Control = main.battle_3d_view
    assert(not view.immersive_hud.radar_panel.visible)
    assert(view.immersive_hud.camera_buttons.visible)
    main._minimap_preference = true
    main._apply_minimap_visibility()
    assert(view.immersive_hud.radar_panel.visible)
    assert(main.immersive_battle_hud.radar_panel.visible)
    assert(main.board.state == baseline)
    assert(view != null and view.visible)
    assert(view._live_board == main.board and view._immersive_mode)
    assert(view.holder.offset_top == 0 and view.holder.offset_bottom == 0)
    assert(not view._legacy_header.visible and not view._legacy_footer.visible)
    var hud: Control = view.immersive_hud
    assert(hud.visible and hud.board == main.board)
    assert(hud.radar.board == main.board)
    await process_frame
    await process_frame
    # The radar follows the actual 3D camera, not the unused 2D zoom/pan.
    var old_focus: Vector3 = view._look_at
    var old_zoom: float = view._camera_size
    var old_yaw: float = view._yaw
    view._camera_size = 7.0
    view._look_at = Vector3(10.8,0.0,8.4)
    view._yaw = 0.0
    view._refresh_camera()
    var first_outline: PackedVector2Array = hud.radar.current_viewport_corners()
    assert(first_outline.size() >= 4 and first_outline[0] == first_outline[-1])
    var original_grid: PackedVector2Array = hud.radar._projected_viewport.duplicate()
    assert(original_grid.size() == 4)
    var center := Vector2.ZERO
    for point in original_grid:
        center += point
    center /= 4.0
    assert(center.distance_to(Vector2(5,4)) < 0.2)
    var previous_pan: Vector2 = main.board.view_pan
    main.board.view_pan += Vector2(500,300)
    assert(hud.radar.current_viewport_corners() == first_outline)
    main.board.view_pan = previous_pan
    view._look_at.x += 2.4
    view._refresh_camera()
    assert(hud.radar._projected_viewport != original_grid)
    assert(hud.radar.current_viewport_corners() != first_outline)
    view._look_at = old_focus
    view._camera_size = old_zoom
    view._yaw = old_yaw
    view._refresh_camera()
    assert(main.board.state == baseline)
    assert(hud.faction_crest.texture != null)
    assert(hud.menu_button.custom_minimum_size.y >= 44)
    assert(hud.end_turn_button.custom_minimum_size.y >= 44)
    assert(hud.credits_label.text.contains("CR."))
    assert(hud.weather_label.text != "")
    assert(hud.idle_label.visible)
    assert(not hud.order_panel.visible)
    assert(view._three_d_shortcuts.visible)
    hud.reflow_for_size(Vector2(915,412))
    assert(hud.compact_phone)
    assert(not hud.camera_buttons.vertical)
    # The shared HUD now reserves the native themed button height rather
    # than assuming a 45px row. Check the spacing invariant, not old pixels.
    var camera_height: float = 45.0
    for camera_button in hud.camera_buttons.get_children():
        camera_height = maxf(camera_height,camera_button.get_combined_minimum_size().y)
    assert(hud.camera_buttons.offset_bottom-hud.camera_buttons.offset_top >= camera_height-0.01)
    assert(hud.camera_buttons.offset_top-hud.radar_panel.offset_bottom >= 8.0)
    assert(412+hud.unit_panel.offset_top-hud.camera_buttons.offset_bottom >= 8.0)
    assert(hud.radar_panel.offset_bottom <= 150)
    hud.reflow_for_size(Vector2(780,360))
    assert(hud.end_turn_button.offset_bottom <= -9)
    assert(not hud.camera_buttons.vertical)
    # Camera controls must remain separated from the card at phone sizes.
    assert(360+hud.unit_panel.offset_top-hud.camera_buttons.offset_bottom >= 8.0)
    hud.reflow_for_size(Vector2(640,300))
    assert(300+hud.unit_panel.offset_top-hud.camera_buttons.offset_bottom >= 8.0)
    hud.reflow_for_size(Vector2(560,280))
    assert(280+hud.unit_panel.offset_top-hud.camera_buttons.offset_bottom >= 8.0)
    assert(hud.radar_panel.offset_bottom-hud.radar_panel.offset_top >= 40.0)
    hud.reflow_for_size(Vector2(780,360))
    assert(hud.camera_buttons.get_child_count() == 3)
    for camera_button in hud.camera_buttons.get_children():
        assert(camera_button.custom_minimum_size.x >= 44)
        assert(camera_button.custom_minimum_size.y >= 44)
    hud.reflow_for_size(Vector2(1600,900))
    assert(not hud.compact_phone)
    assert(hud.camera_buttons.vertical)
    hud.reflow_for_size(Vector2(780,360))
    assert(main.board.state == baseline)

    var chosen: Dictionary = {}
    var landing := Vector2i(-1,-1)
    for unit in baseline["units"]:
        if not unit is Dictionary or int(unit.get("faction",-1)) != 0:
            continue
        var legal: Dictionary = Hints.for_unit(baseline,str(unit.get("id",""))).get("moves",{})
        if not legal.is_empty():
            chosen = unit
            landing = legal.keys()[0]
            break
    assert(not chosen.is_empty() and landing.x >= 0)
    var start: Vector2i = chosen["pos"]
    _assert_cancelled_3d_tap(main.board,view,start)
    assert(view.tap_battle_cell(start)) # Select unit directly on 3D map.
    assert(str(main.board.selected_id) == str(chosen["id"]))
    assert(hud.unit_panel.visible)
    assert(hud.unit_stats.text.contains("PV "))
    assert(main.board.state == baseline)
    _check_shared_hud_pending_safety(main,view,chosen,landing)
    var before_preview_camera: Vector3 = view._look_at
    _assert_cancelled_3d_tap(main.board,view,landing)
    assert(view.tap_battle_cell(landing)) # Preview only.
    # V17 must not recenter between the first and second tap of an action.
    assert(view._look_at.is_equal_approx(before_preview_camera))
    assert(view._cursor.material_override.albedo_color ==
        Color("#5BD8FF"))
    assert(not main.board.pending_order.is_empty())
    assert(view._order_quote.get("valid",false))
    assert(hud.order_panel.visible)
    assert(hud.order_title.text.contains("MOVER"))
    assert(hud.end_turn_button.disabled)
    assert(main.board.state == baseline)
    _assert_cancelled_3d_tap(main.board,view,landing,true)
    # Reject a malformed attempted replacement without invalidating a
    # real pending order, live board link, camera, or scene.
    var pending_scene_id: int = view._scene.get_instance_id()
    var pending_quote: Dictionary = view._order_quote.duplicate(true)
    var pending_command: Dictionary = main.board.pending_order.duplicate(true)
    assert(not view.open_from_state({"terrain":[]},str(chosen["id"]),1))
    assert(not view.open_from_state(baseline,str(chosen["id"]),0))
    assert(view.visible and view._immersive_mode and view._live_board == main.board)
    assert(view._scene.get_instance_id() == pending_scene_id)
    assert(view._order_quote == pending_quote)
    assert(main.board.pending_order == pending_command)
    assert(view._look_at.is_equal_approx(before_preview_camera))
    assert(main.board.state == baseline)
    # On-map X cancels only the preview, preserves unit selection and turn.
    hud.order_cancel.pressed.emit()
    assert(view._cursor.material_override.albedo_color ==
        Color("#E9C96B"))
    assert(main.board.pending_order.is_empty())
    assert(str(main.board.selected_id) == str(chosen["id"]))
    assert(not hud.order_panel.visible)
    assert(main.board.state == baseline)

    view._toggle_ranges()
    assert(not view._ranges_visible and view._ranges_node == null)
    assert(view.tap_battle_cell(landing)) # New preview.
    assert(view._look_at.is_equal_approx(before_preview_camera))
    assert(main.board.state == baseline)
    # Real viewport projection and a fresh non-cancelled touch confirm.
    var confirm_point: Vector2 = _point_for_3d_cell(view,landing)
    _send_3d_touch(view,23,confirm_point,true)
    _send_3d_touch(view,23,confirm_point,false)
    assert(view._touch_points.is_empty())
    assert(main.board.pending_order.is_empty())
    assert(main.board.state != baseline)
    var after_pos := Vector2i(-1,-1)
    for unit in main.board.state["units"]:
        if unit is Dictionary and str(unit.get("id","")) == str(chosen["id"]):
            after_pos = unit["pos"]
    assert(after_pos == landing)
    assert(not view._ranges_visible and view._ranges_node == null)
    assert(not view._order_quote.get("valid",false))
    var committed: Dictionary = main.board.state.duplicate(true)
    _send_3d_touch(view,23,confirm_point,false)
    _send_3d_touch(view,23,confirm_point,false,true)
    assert(main.board.state == committed)
    print("PASS canceled 3D tactical touch: projected selection, preview, confirmation, both pinch cancellations and fresh legal move")
    # Real command center from 3D, with proper exit and no duplicate layers.
    hud.menu_button.pressed.emit()
    assert(not view.visible)
    assert(main.command_menu.visible)
    assert(main.board.state["units"] != baseline["units"])
    main.command_menu.hide()

    # Battery mode must be reversible both during play and across reopening.
    var budget_state: Dictionary = main.board.state.duplicate(true)
    main.board.set_battery_saver(true)
    main._open_battle_3d()
    assert(view.visible and not view._climate._sun.shadow_enabled)
    var budget_scene_id: int = view._scene.get_instance_id()
    main.board.set_battery_saver(false)
    view._process(0.0)
    assert(view._climate._sun.shadow_enabled)
    assert(view._scene.get_instance_id() == budget_scene_id)
    assert(main.board.state == budget_state)
    main.board.set_battery_saver(true)
    view._process(0.0)
    assert(not view._climate._sun.shadow_enabled)
    view.close_view()
    main.board.set_battery_saver(false)
    main._open_battle_3d()
    assert(view._climate._sun.shadow_enabled)
    assert(main.board.state == budget_state)
    view.close_view()

    # Real detailed enemy phases must advance a live 3D battlefield without
    # requiring an extra player tap. Drive the native process explicitly so
    # timing is deterministic even on a slow headless runner.
    var observed_actions := 0
    var hidden_actions := 0
    main.board.set_process(false)
    main.board.ai_enabled = true
    main.board.set_ai_detailed(true)
    for fog_mode in [false,true]:
        main.board.new_game(0,false,fog_mode)
        main._open_battle_3d()
        assert(view.visible)
        assert(view._ranges_visible)
        view._toggle_ranges()
        view._end_turn_3d()
        assert(main.board._ai_running)
        assert(not view._ranges_visible and view._ranges_node == null)
        # Keep a finger held across asynchronous scene rebuilds. Its
        # eventual release must remain a camera gesture, not a new order.
        var held_point: Vector2 = view.holder.size*0.5
        var down := InputEventScreenTouch.new()
        down.index = 17
        down.position = held_point
        down.pressed = true
        view._on_viewport_input(down)
        assert(view._touch_points.has(17))
        var phase_focus: Vector3 = view._look_at
        var phase_zoom: float = view._camera_size
        var phase_yaw: float = view._yaw
        var before_tap: Dictionary = main.board.state.duplicate(true)
        assert(not view.tap_battle_cell(Vector2i(1,2)))
        assert(main.board.state == before_tap)
        for step in range(40):
            if not main.board._ai_running:
                break
            var old_scene_id: int = view._scene.get_instance_id()
            var before_step: Dictionary = main.board.state.duplicate(true)
            main.board._process(1.0)
            var after_step: Dictionary = main.board.state.duplicate(true)
            var running: bool = main.board._ai_running
            var observable: bool = main.board._ai_last_action_observable
            main._process(0.0)
            assert(main.board.state == after_step)
            if running and after_step != before_step:
                if observable:
                    observed_actions += 1
                    assert(view._state_snapshot == after_step)
                    assert(view._scene.get_instance_id() != old_scene_id)
                    assert(view._touch_points.has(17))
                    assert(view._touch_suppressed)
                    assert(not view._ranges_visible and view._ranges_node == null)
                    # Continue panning after the rebuild, using the same
                    # finger. No camera snap, stale selection or order.
                    if observed_actions == 1:
                        var drag := InputEventScreenDrag.new()
                        drag.index = 17
                        drag.relative = Vector2(24,12)
                        drag.position = held_point+drag.relative
                        view._on_viewport_input(drag)
                        assert(not view._look_at.is_equal_approx(phase_focus))
                        assert(main.board.state == after_step)
                        phase_focus = view._look_at
                        held_point = drag.position
                else:
                    hidden_actions += 1
                    assert(view._scene.get_instance_id() == old_scene_id)
            if not running:
                break
        assert(not main.board._ai_running)
        if int(main.board.state.get("winner",-1)) == -1:
            assert(view.visible and view._state_snapshot == main.board.state)
            assert(view._look_at.is_equal_approx(phase_focus))
            assert(is_equal_approx(view._camera_size,phase_zoom))
            assert(is_equal_approx(view._yaw,phase_yaw))
            assert(not view.immersive_hud.end_turn_button.disabled)
            assert(view._touch_points.has(17))
            assert(view._touch_suppressed)
            var final_state: Dictionary = main.board.state.duplicate(true)
            var selected_before_release: String = main.board.selected_id
            var pending_before_release: Dictionary = main.board.pending_order.duplicate(true)
            var release := InputEventScreenTouch.new()
            release.index = 17
            release.position = held_point
            release.pressed = false
            view._on_viewport_input(release)
            assert(view._touch_points.is_empty())
            assert(main.board.state == final_state)
            assert(main.board.selected_id == selected_before_release)
            assert(main.board.pending_order == pending_before_release)
        else:
            assert(not view.visible)
        view.close_view()
    assert(observed_actions > 0)
    assert(hidden_actions > 0)
    # Switching presentation mode mid-phase synchronously completes the
    # same enemy turn. Main must refresh without a tap or extra end turn.
    main.board.new_game(0,false,true)
    main._open_battle_3d()
    view._end_turn_3d()
    assert(main.board._ai_running)
    var fast_focus: Vector3 = view._look_at
    # No Main process between open/end-turn and fast completion. The final
    # summary can equal the last match; the new view must invalidate its key.
    main.board.set_ai_detailed(false)
    assert(not main.board._ai_running)
    var fast_final: Dictionary = main.board.state.duplicate(true)
    # Force the precise cache-hit failure even if another UI field changed.
    # The view owns its own sync lifecycle, while the Main HUD stays cached.
    main._unit_summary_cache_key = main._battle_summary_key()
    assert(main._unit_summary_cache_key==main._battle_summary_key())
    var previous_summary_refreshes: int = main.unit_summary_refresh_count
    assert(view._live_sync_key == null)
    main._process(0.0)
    assert(main.unit_summary_refresh_count == previous_summary_refreshes)
    assert(main.board.state == fast_final)
    if int(fast_final.get("winner",-1)) == -1:
        assert(view.visible and view._state_snapshot == fast_final)
        assert(view._look_at.is_equal_approx(fast_focus))
        assert(not view.immersive_hud.end_turn_button.disabled)
        view.close_view()
    else:
        assert(not view.visible)
    print("PASS live 3D detailed AI: visible refresh, hidden-action suppression, final sync and camera preservation")

    # A pending 2D order cannot be silently adopted or discarded when
    # changing renderer. The player resolves it in the original view.
    main.board.ai_enabled = false
    main.board.new_game(0,false,true)
    var transition_state: Dictionary = main.board.state.duplicate(true)
    var transition_unit: String = ""
    var transition_cell := Vector2i(-1,-1)
    for item in transition_state["units"]:
        if int(item.get("faction",-1)) != 0:
            continue
        var legal: Dictionary = Hints.for_unit(transition_state,str(item["id"])).get("moves",{})
        if not legal.is_empty():
            transition_unit = str(item["id"])
            transition_cell = legal.keys()[0]
            break
    assert(not transition_unit.is_empty())
    main.board.selected_id = transition_unit
    main.board._request_order(transition_cell,{})
    var original_order: Dictionary = main.board.pending_order.duplicate(true)
    assert(not original_order.is_empty())
    main._open_battle_3d()
    assert(not view.visible)
    assert(not view.open_from_board(main.board))
    assert(main.board.pending_order == original_order)
    assert(main.board.state == transition_state)
    assert(main.board.selected_id == transition_unit)
    # Explicit cancellation is still available in the originating UI.
    main.board.pending_order.clear()
    main._open_battle_3d()
    assert(view.visible and main.board.state == transition_state)
    view.close_view()

    # Detached callers must never obtain an opposing unit's exact position
    # through the selection cursor or range hint, even if given its ID.
    main.board.new_game(0,false,true)
    var fog_state: Dictionary = main.board.state.duplicate(true)
    # Both faction identities are checked independently of whose turn it is.
    for viewer in [0,1]:
        assert(view._friendly_selection(fog_state,"",viewer) == "")
        assert(view._friendly_selection(fog_state,"unknown-id",viewer) == "")
        for item in fog_state["units"]:
            var expected_id: String = str(item["id"]) if int(item["faction"]) == viewer and int(item["hp"]) > 0 else ""
            assert(view._friendly_selection(fog_state,str(item["id"]),viewer) == expected_id)
    var hidden_enemy: Dictionary = {}
    for item in fog_state["units"]:
        if int(item.get("faction",-1)) == 1 and not Visibility.is_unit_visible(fog_state,0,str(item.get("id",""))):
            hidden_enemy = item
            break
    assert(not hidden_enemy.is_empty())
    assert(view.open_from_state(fog_state,str(hidden_enemy["id"]),0))
    assert(view._selected_cell != hidden_enemy["pos"])
    assert(view._selected_hint_unit_id != str(hidden_enemy["id"]))
    assert(not view._immersive_mode and view.visible)
    var safe_scene_id: int = view._scene.get_instance_id()
    var safe_cell: Vector2i = view._selected_cell
    var safe_focus: Vector3 = view._look_at
    var safe_hint: String = view._selected_hint_unit_id
    assert(not view.open_from_state({"terrain":[]},str(hidden_enemy["id"]),1))
    assert(not view.open_from_state({"terrain":"malformed"},str(hidden_enemy["id"]),1))
    assert(view.visible and view._scene.get_instance_id() == safe_scene_id)
    assert(view._viewing_side == 0 and view._selected_cell == safe_cell)
    assert(view._selected_hint_unit_id == safe_hint)
    assert(view._look_at.is_equal_approx(safe_focus))
    assert(view._state_snapshot == fog_state)
    assert(main.board.state == fog_state)
    assert(view.open_from_state(fog_state,"",0))
    assert(view._scene.get_instance_id() != safe_scene_id)
    assert(is_instance_valid(view._cursor) and is_instance_valid(view._ranges_node))
    view.close_view()
    print("PASS 3D opening safety: hidden selection rejected and malformed terrain leaves existing preview intact")

    # Win a real battle by confirming a legal attack in the foreground
    # 3D viewport. The rebuilt viewport must not cover the results modal.
    main.board.ai_enabled = false
    main.board.new_game(0,false,false)
    var victory_units: Array = [
        {"id":"A","faction":0,"hp":10,"pos":Vector2i(1,2),
            "move_points":3,"attack":9,"defense":0,"cover":0,"acted":false},
        {"id":"X","faction":1,"hp":1,"pos":Vector2i(2,2),
            "move_points":3,"attack":5,"defense":0,"cover":0,"acted":false}
    ]
    main.board.state = Session.start(victory_units,Scenarios.terrain(0))
    main._process(0.0)
    main._open_battle_3d()
    assert(view.visible)
    assert(view.tap_battle_cell(Vector2i(1,2)))
    var before_victory: Dictionary = main.board.state.duplicate(true)
    assert(view.tap_battle_cell(Vector2i(2,2)))
    assert(main.board.state == before_victory)
    assert(view.tap_battle_cell(Vector2i(2,2)))
    assert(int(main.board.state.get("winner",-1)) == 0)
    var finished_match: Dictionary = main.board.state.duplicate(true)
    main._process(0.0)
    assert(main.results_panel.visible and main.results_scrim.visible)
    assert(not view.visible and view._live_board == null)
    assert(view.preview.render_target_update_mode == SubViewport.UPDATE_DISABLED)
    assert(main.board.state == finished_match)
    main.results_panel.map_requested.emit()
    main._process(0.0)
    assert(not main.results_panel.visible)
    # Reopening the final terrain is still allowed, with orders locked.
    main._open_battle_3d()
    assert(view.visible and view.immersive_hud.end_turn_button.disabled)
    main._process(0.0)
    assert(view.visible and not main.results_panel.visible)
    main._open_results_screen()
    assert(not view.visible and main.results_panel.visible)
    main.results_panel.new_battle_requested.emit()
    assert(main.skirmish_setup.visible and not main.results_panel.visible)
    assert(not view.visible and main.board.state == finished_match)
    main.skirmish_setup.hide()
    main._open_results_screen()
    main.results_panel.home_requested.emit()
    assert(main.home_menu.visible and not view.visible)
    assert(not main.results_panel.visible and main.board.state == finished_match)
    print("PASS terminal 3D navigation: real victory, foreground released, read-only review, new battle and home")

    # Closing an old 3D scene after a successful load must not recenter
    # the restored 2D battlefield on an unrelated old inspection cell.
    main.home_menu.hide()
    main.board.new_game(0,false,true)
    var load_path := "user://tarvoka_3d_replace_ci.json"
    var rejected_path := "user://tarvoka_3d_replace_missing_ci.json"
    for suffix in ["",".bak",".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(load_path+suffix))
        DirAccess.remove_absolute(ProjectSettings.globalize_path(rejected_path+suffix))
    assert(main.board.save_game(load_path))
    var saved_state: Dictionary = main.board.state.duplicate(true)
    main._open_battle_3d()
    assert(view.visible)
    assert(view.inspect_cell(Vector2i(8,5),false))
    var old_scene: int = view._scene.get_instance_id()
    assert(not main._load_game(rejected_path))
    assert(view.visible and view._scene.get_instance_id() == old_scene)
    assert(main.board.state == saved_state)
    var focus_events: Array[Vector2i] = []
    view.focus_requested.connect(func(cell: Vector2i): focus_events.append(cell))
    assert(main._load_game(load_path))
    assert(not view.visible and view._live_board == null)
    assert(focus_events.is_empty())
    assert(main.board.view_pan == Vector2.ZERO and main.board.iso_pan == Vector2.ZERO)
    assert(main.board.state == saved_state)
    # Invalid setup must preserve the live scene; a confirmed replacement
    # releases it without emitting the previous map's inspection focus.
    main._open_battle_3d()
    assert(view.visible)
    assert(view.inspect_cell(Vector2i(8,5),false))
    var setup_scene: int = view._scene.get_instance_id()
    main.roster_picker.select(0)
    main.economy_picker.select(1)
    main._confirm_new_game()
    assert(view.visible and view._scene.get_instance_id() == setup_scene)
    assert(main.board.state == saved_state and focus_events.is_empty())
    main.economy_picker.select(0)
    main._confirm_new_game()
    assert(not view.visible and view._live_board == null)
    assert(focus_events.is_empty())
    assert(int(main.board.state.get("winner",-1)) == -1)
    assert(main.board.view_pan == Vector2.ZERO and main.board.iso_pan == Vector2.ZERO)
    for suffix in ["",".bak",".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(load_path+suffix))
    print("PASS 3D replacement: rejected load preserves scene, successful restore suppresses stale focus")

    _check_layered_enemy_map(main,view)
    _check_equal_replacement_3d_map(main,view)

    view.queue_free()
    main.board.autosave_enabled = false
    main.queue_free()
    await process_frame
    if not Storage.finish():
        push_error("immersive_battle_3d_hud QA profile changed during test")
        quit(1)
        return
    print("PASS immersive_battle_3d_hud profile isolation: live Main and disk fixtures use temporary player data")
    print("PASS immersive 3D HUD V16: fog-safe stats, 780x360 layout, on-map two-tap real move, cancel/no mutation, command return")
    quit(0)

# Real live map + actual HUD controls. An alternative must survive a
# second tap and explicit confirmation without changing the chosen ID.
func _check_layered_enemy_map(main:Control,view:Control)->void:
    var board:Control=main.board
    var hud:Control=view.immersive_hud
    var events:Array=[]
    var listener:Callable=func(event:Dictionary): events.append(event)
    board.tactical_action_committed.connect(listener)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var checked:=0
    var committed:=0
    for mode in ["button","tap","cancel","replacement","stale","single"]:
        if view.visible:
            view.close_view()
        var side:int=checked%2
        var origin:=Vector2i(3 if side==0 else 6,3)
        var cell:=origin+Vector2i(1 if side==0 else -1,0)
        var state:Dictionary=Session.start([
            Roles.make_unit("attacker",side,origin,"mobile_aa" if mode=="single" else "fighter"),
            Roles.make_unit("surface",1-side,cell,"line"),
            Roles.make_unit("air",1-side,cell,"fighter")
        ],Scenarios.terrain(0),side,checked%2==0,false,false,true)
        if checked%2==1:
            state["units"].reverse()
        board.state=state
        board.cancel_selection()
        main._open_battle_3d()
        assert(view.visible and view._live_board==board)
        assert(view.tap_battle_cell(origin))
        var before:Dictionary=board.state.duplicate(true)
        var scene_id:int=view._scene.get_instance_id()
        var camera:Vector3=view._look_at
        events.clear()
        assert(view.tap_battle_cell(cell))
        var first:Dictionary=view._order_quote.duplicate(true)
        assert(first.get("valid",false) and board.state==before and events.is_empty())
        if mode=="single":
            assert(first["order"]["target_id"]=="air")
            assert(not hud.attack_target_button.visible and not view._choose_enemy_button.visible)
            hud.attack_target_button.pressed.emit()
            assert(view._order_quote==first and board.state==before and events.is_empty())
            view._cancel_3d_order()
        else:
            assert(hud.attack_target_button.visible and view._choose_enemy_button.visible)
            assert(hud.camp_confirm_button.visible and not hud.camp_confirm_button.disabled)
            assert(hud.attack_target_button.custom_minimum_size.y>=44)
            if mode=="tap":
                view._choose_enemy_button.pressed.emit()
            else:
                hud.attack_target_button.pressed.emit()
            var next:Dictionary=view._order_quote.duplicate(true)
            var target:String=next["order"]["target_id"]
            assert(next.get("valid",false) and target!=first["order"]["target_id"])
            assert(board.pending_order==next["order"] and board.state==before and events.is_empty())
            assert(view._scene.get_instance_id()==scene_id and view._look_at.is_equal_approx(camera))
            assert(hud.order_detail.tooltip_text.contains(target))
            if mode in ["button","tap"]:
                var expected:Dictionary=Session.attack(before,"attacker",target)
                assert(expected["valid"])
                if mode=="button":
                    hud.camp_confirm_button.pressed.emit()
                else:
                    assert(view.tap_battle_cell(cell))
                assert(board.state==expected["state"] and events.size()==1)
                assert(events[0]["result"]["defender_id"]==target)
                assert(board.pending_order.is_empty() and view._order_quote.is_empty())
                committed+=1
            elif mode=="cancel":
                hud.order_cancel.pressed.emit()
                assert(board.state==before and events.is_empty())
                assert(board.pending_order.is_empty() and view._order_quote.is_empty())
            elif mode=="replacement":
                var external:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,"attacker",cell,first["order"]["target_id"]))
                assert(external.get("valid",false) and board.pending_order==external["order"])
                view._sync_immersive_hud()
                assert(not hud.attack_target_button.visible)
                hud.attack_target_button.pressed.emit()
                assert(board.pending_order==external["order"] and board.state==before and events.is_empty())
                assert(not view.tap_battle_cell(cell))
                assert(board.pending_order==external["order"] and view._order_quote.is_empty())
                Orders.cancel_preview(board,external)
            else:
                for unit in board.state["units"]:
                    if unit["id"]==target:
                        unit["hp"]=0
                var stale:Dictionary=board.state.duplicate(true)
                assert(not view.tap_battle_cell(cell))
                assert(board.state==stale and events.is_empty())
                assert(board.pending_order.is_empty() and view._order_quote.is_empty())
        assert(not hud.attack_target_button.visible)
        view.close_view()
        checked+=1
    board.tactical_action_committed.disconnect(listener)
    assert(checked==6 and committed==2)
    print("PASS layered enemy live 3D selector: six actual map scenarios, two exact attacks, stale/replaced denial and camera parity")

# Regression: equal dictionary values do not imply ownership. Exercise both
# actual confirmation entry points, preserving the external preview and scene.
func _check_equal_replacement_3d_map(main:Control,view:Control)->void:
    var board:Control=main.board
    var hud:Control=view.immersive_hud
    var events:Array=[]
    var listener:Callable=func(event:Dictionary): events.append(event)
    board.tactical_action_committed.connect(listener)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var checked:=0
    for side in [0,1]:
        for kind in ["attack","move"]:
            for entry in ["tap","button"]:
                if view.visible:
                    view.close_view()
                var origin:=Vector2i(3 if side==0 else 6,3)
                var enemy_cell:=origin+Vector2i(1 if side==0 else -1,0)
                board.state=Session.start([
                    Roles.make_unit("attacker",side,origin,"fighter"),
                    Roles.make_unit("surface",1-side,enemy_cell,"line"),
                    Roles.make_unit("air",1-side,enemy_cell,"fighter")
                ],Scenarios.terrain(0),side,side==0,false,false,true)
                board.cancel_selection()
                main._open_battle_3d()
                assert(view.visible and view._live_board==board)
                assert(view.tap_battle_cell(origin))
                var cell:Vector2i=enemy_cell
                if kind=="move":
                    var moves:Dictionary=Hints.for_unit(board.state,"attacker")["moves"]
                    assert(not moves.is_empty())
                    cell=moves.keys()[0]
                var before:Dictionary=board.state.duplicate(true)
                var scene_id:int=view._scene.get_instance_id()
                var camera:Vector3=view._look_at
                events.clear()
                assert(view.tap_battle_cell(cell))
                var old:Dictionary=view._order_quote.duplicate(true)
                assert(Orders.owns_preview(board,old) and old["order"]["kind"]==kind)
                var external:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,"attacker",cell,str(old["order"]["target_id"])))
                assert(Orders.owns_preview(board,external) and not Orders.owns_preview(board,old))
                assert(external["order"]==old["order"] and external["state"]==old["state"])
                var pending_ref:Dictionary=board.pending_order
                view._update_order_ui()
                assert(not view._confirm_order_button.visible and not hud.camp_confirm_button.visible)
                assert(not hud.attack_target_button.visible and not view._choose_enemy_button.visible)
                if entry=="tap":
                    assert(not view.tap_battle_cell(cell))
                elif kind=="attack":
                    hud.camp_confirm_button.pressed.emit()
                else:
                    view._confirm_order_button.pressed.emit()
                assert(view._order_quote.is_empty() and board.state==before and events.is_empty())
                assert(is_same(board.pending_order,pending_ref) and Orders.owns_preview(board,external))
                assert(view._scene.get_instance_id()==scene_id and view._look_at.is_equal_approx(camera))
                Orders.cancel_preview(board,external)
                assert(board.pending_order.is_empty())
                view.close_view()
                checked+=1
    board.tactical_action_committed.disconnect(listener)
    assert(checked==8)
    print("PASS 3D equal replacement UI: eight rejected taps or buttons, external ticket preserved, no state or scene mutation")


# Exercise the actual 2D/3D shared HUD projection without executing or
# replacing any order through the real authority. Restore exact references.
func _check_shared_hud_pending_safety(main:Control,view:Control,chosen:Dictionary,landing:Vector2i)->void:
    var board:Control=main.board
    var huds:Array=[main.immersive_battle_hud,view.immersive_hud]
    var state_ref:Dictionary=board.state
    var pending_ref:Dictionary=board.pending_order
    var baseline:Dictionary=state_ref.duplicate(true)
    var old_selected:String=board.selected_id
    var old_ai:bool=board.ai_enabled
    var old_locked:bool=board.campaign_locked
    var old_running:bool=board._ai_running
    var old_compare:bool=board.compare_mode
    var uid:String=str(chosen["id"])
    var scene_id:int=view._scene.get_instance_id()
    var camera:Vector3=view._look_at
    assert(pending_ref.is_empty() and old_selected==uid and not old_ai and not old_locked and not old_running and not old_compare)
    var checked:=0
    var valid_order:Dictionary={"kind":"move","unit_id":uid,"target_id":"","cell":landing}
    board.pending_order=valid_order
    for hud in huds:
        hud.refresh_from_board()
        assert(hud.unit_panel.visible and hud.order_panel.visible)
        assert(hud.order_detail.text.contains("Coste ") and hud.end_turn_button.disabled)
        assert(board.state==baseline and is_same(board.pending_order,valid_order))
        checked+=1
    # All these cells are typed and within the map; the quote itself has
    # expired or is unknown. No affirmative instruction or hidden target
    # may survive a rejected quote. Every nonempty order remains cancellable.
    var expired_checked:=0
    var origin:Vector2i=chosen["pos"]
    for expired in [
        {"kind":"move","unit_id":uid,"target_id":"","cell":origin},
        {"kind":"attack","unit_id":uid,"target_id":"__missing_enemy__","cell":landing},
        {"kind":"deploy_camp","unit_id":uid,"target_id":"__missing_camp__","cell":origin},
        {"kind":"attack_camp","unit_id":uid,"target_id":"__missing_camp__","cell":landing},
        {"kind":"unrecognized","unit_id":uid,"cell":landing},
        {"unit_id":uid,"cell":landing},
        {"kind":17,"unit_id":uid,"cell":landing},
        {"kind":"attack","unit_id":uid,"target_id":"","cell":landing}
    ]:
        board.pending_order=expired
        for hud in huds:
            _assert_denied_hud_quote(hud,board)
            assert(hud.unit_panel.visible and board.state==baseline)
            expired_checked+=1
    board.state=baseline.duplicate(true)
    for unit in board.state["units"]:
        if str(unit.get("id",""))==uid:
            unit["acted"]=true
    for exhausted in [valid_order,{"kind":"attack","unit_id":uid,"target_id":"__missing_enemy__","cell":landing}]:
        board.pending_order=exhausted
        for hud in huds:
            _assert_denied_hud_quote(hud,board)
            assert(hud.unit_panel.visible)
            expired_checked+=1
    board.state=state_ref
    assert(board.state==baseline and expired_checked==20)
    print("PASS shared HUD expired orders: 20 denied projections, cancellation retained and no affirmative stale instruction")
    for kind in ["move","attack","deploy_camp","attack_camp"]:
        for bad_cell in [null,"bad",7,Vector2(2,2),{},Vector2i(-1,0),Vector2i(999,999)]:
            board.pending_order={"kind":kind,"unit_id":uid,"target_id":"foreign","cell":bad_cell}
            for hud in huds:
                _assert_denied_hud_quote(hud,board)
                assert(hud.unit_panel.visible and board.state==baseline)
                checked+=1
    for lock in ["campaign","ai","compare"]:
        board.campaign_locked=lock=="campaign"
        board._ai_running=lock=="ai"
        board.compare_mode=lock=="compare"
        board.pending_order=valid_order
        for hud in huds:
            _assert_denied_hud_quote(hud,board)
            assert(board.state==baseline)
            checked+=1
        board.pending_order={}
        for hud in huds:
            hud.refresh_from_board()
            assert(not hud.order_panel.visible)
            if lock!="compare":
                assert(hud.end_turn_button.disabled and not hud.supply_button.visible)
                assert(hud.end_turn_button.tooltip_text.contains("campaña" if lock=="campaign" else "rival"))
            checked+=1
    board.campaign_locked=false
    board._ai_running=false
    board.compare_mode=false
    board.pending_order={"kind":"move","unit_id":"retired","target_id":"","cell":landing}
    for hud in huds:
        _assert_denied_hud_quote(hud,board)
        checked+=1
    board.state=baseline.duplicate(true)
    for unit in board.state["units"]:
        if str(unit.get("id",""))==uid:
            unit["hp"]=0
    board.pending_order=valid_order
    for hud in huds:
        _assert_denied_hud_quote(hud,board)
        assert(not hud.unit_panel.visible and hud.idle_label.visible and not hud.supply_button.visible)
        checked+=1
    board.state=baseline.duplicate(true)
    board.state["faction"]=1
    board.ai_enabled=true
    var rival:Dictionary={}
    for unit in board.state["units"]:
        if int(unit.get("faction",-1))==1 and int(unit.get("hp",0))>0:
            rival=unit
            break
    assert(not rival.is_empty())
    board.selected_id=str(rival["id"])
    board.pending_order={"kind":"attack","unit_id":board.selected_id,"target_id":uid,"cell":chosen["pos"]}
    for hud in huds:
        _assert_denied_hud_quote(hud,board)
        assert(not hud.unit_panel.visible and hud.idle_label.visible and not hud.supply_button.visible)
        assert(hud.turn_label.text=="TURNO DEL RIVAL")
        checked+=1
    board.state=state_ref
    board.pending_order=pending_ref
    board.selected_id=old_selected
    board.ai_enabled=old_ai
    board.campaign_locked=old_locked
    board._ai_running=old_running
    board.compare_mode=old_compare
    for hud in huds:
        hud.refresh_from_board()
        assert(hud.unit_panel.visible and not hud.order_panel.visible and not hud.end_turn_button.disabled)
    assert(board.state==baseline and is_same(board.state,state_ref) and is_same(board.pending_order,pending_ref))
    assert(view._scene.get_instance_id()==scene_id and view._look_at.is_equal_approx(camera))
    assert(checked==76)
    print("PASS shared HUD pending safety: 76 projections, malformed cells, stale actors, locks and rival privacy")

func _assert_denied_hud_quote(hud:Control,board:Control)->void:
    var state:Dictionary=board.state.duplicate(true)
    var pending:Dictionary=board.pending_order
    var pending_before:Dictionary=pending.duplicate(true)
    hud.refresh_from_board()
    assert(hud.order_panel.visible and hud.order_title.text=="ORDEN NO DISPONIBLE")
    assert(hud.order_detail.text=="Orden ya no disponible" and hud.order_detail.tooltip_text.is_empty())
    assert(hud.camp_confirm_button.disabled and hud.attack_target_button.disabled and not hud.attack_target_button.visible)
    assert(hud.order_cancel.visible and not hud.order_cancel.disabled and hud.end_turn_button.disabled)
    assert(board.state==state and is_same(board.pending_order,pending) and pending==pending_before)


# Resolve screen coordinates through the actual SubViewport/camera and the
# same terrain authority as the picker. Never stub or force a picked cell.
func _point_for_3d_cell(view: Control, cell: Vector2i) -> Vector2:
    assert(view._cells.has(cell))
    assert(view.holder.size.x > 0 and view.holder.size.y > 0)
    assert(view.preview.size.x > 0 and view.preview.size.y > 0)
    var world: Vector3 = Terrain.world_at(cell)
    world.y = Terrain._cell_height(view._cells[cell])
    var screen: Vector2 = view.camera.unproject_position(world)
    var point: Vector2 = screen * view.holder.size / Vector2(view.preview.size)
    assert(Rect2(Vector2.ZERO,view.holder.size).has_point(point))
    assert(view.pick_from_preview(point) == cell)
    return point

func _send_3d_touch(view: Control,index: int,point: Vector2,pressed: bool,cancelled: bool = false) -> void:
    var event := InputEventScreenTouch.new()
    event.index = index
    event.position = point
    event.pressed = pressed
    event.canceled = cancelled
    view._on_viewport_input(event)

func _assert_cancelled_3d_tap(board: Control,view: Control,cell: Vector2i,pinch: bool = false) -> void:
    var point := _point_for_3d_cell(view,cell)
    var state_ref: Dictionary = board.state
    var frozen: Dictionary = state_ref.duplicate(true)
    var pending_ref: Dictionary = board.pending_order
    var pending: Dictionary = pending_ref.duplicate(true)
    var selected: String = board.selected_id
    var quote: Dictionary = view._order_quote.duplicate(true)
    var scene_id: int = view._scene.get_instance_id()
    var camera_focus: Vector3 = view._look_at
    var camera_size: float = view._camera_size
    var camera_yaw: float = view._yaw
    _send_3d_touch(view,23,point,true)
    _send_3d_touch(view,23,point,false,true)
    assert(view._touch_points.is_empty() and not view._touch_suppressed)
    _send_3d_touch(view,23,point,false)
    # Backgrounding does not retire an authorized pending ticket, but the
    # physical release from before focus loss must never confirm it.
    _send_3d_touch(view,23,point,true)
    view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    _send_3d_touch(view,23,point,false)
    assert(view._touch_points.is_empty() and not view._mouse_down)
    if pinch:
        var other := point + Vector2(40,20)
        for cancelled_index in [23,24]:
            _send_3d_touch(view,23,point,true)
            _send_3d_touch(view,24,other,true)
            _send_3d_touch(view,cancelled_index,point if cancelled_index == 23 else other,false,true)
            assert(view._touch_points.size() == 1 and view._touch_suppressed)
            var remaining: int = 24 if cancelled_index == 23 else 23
            _send_3d_touch(view,remaining,point if remaining == 23 else other,false)
            assert(view._touch_points.is_empty() and not view._touch_suppressed)
    assert(is_same(board.state,state_ref) and board.state == frozen)
    assert(is_same(board.pending_order,pending_ref) and board.pending_order == pending)
    assert(board.selected_id == selected and view._order_quote == quote)
    assert(view._scene.get_instance_id() == scene_id)
    assert(view._look_at.is_equal_approx(camera_focus))
    assert(is_equal_approx(view._camera_size,camera_size) and is_equal_approx(view._yaw,camera_yaw))
