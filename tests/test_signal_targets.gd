extends SceneTree

const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Profile.begin([Slots.AUTO_PATH, Slots.MANUAL_PATH, "user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    root.content_scale_size = Vector2i(960,540)
    root.size = Vector2i(960,540)
    assert(change_scene_to_file("res://scenes/Main.tscn") == OK)
    for frame in range(6):
        await process_frame
    var app = current_scene
    var setup = app.skirmish_setup
    var board = app.board
    var dialog:ConfirmationDialog = app.new_game_dialog
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    setup.apply_defaults()
    assert(not setup.signal_picker.get_parent().visible)
    setup.apply_defaults()
    setup.objective_picker.select(1)
    setup._changed(true)
    assert(setup.signal_picker.get_parent().visible and setup.signal_picker.selected == 0)
    assert(not setup.options().has("signal_target"))
    setup.evolution_toggle.button_pressed = true
    var before:Dictionary = board.state.duplicate(true)
    for index in [2,1]:
        var target:int = 20 if index == 2 else 10
        setup.signal_picker.select(index)
        setup.signal_picker.item_selected.emit(index)
        assert(setup.options().signal_target == target)
        setup.start_button.pressed.emit()
        for frame in range(5):
            await process_frame
        assert(dialog.dialog_text.contains("%d puntos de señal" % target))
        assert(board.state == before)
        if DisplayServer.get_name() != "headless":
            assert(dialog.visible and dialog.size.x <= root.size.x and dialog.size.y <= root.size.y)
            if index == 2 and OS.has_environment("TARVOKA_SIGNAL_CAPTURE"):
                await create_timer(0.3).timeout
                await RenderingServer.frame_post_draw
                assert(root.get_texture().get_image().save_png(OS.get_environment("TARVOKA_SIGNAL_CAPTURE")) == OK)
        dialog.hide()
        if index == 2:
            dialog.canceled.emit()
            assert(app._selected_signal_target() == 5 and board.state == before)
            setup.objective_picker.select(0)
            setup.objective_picker.item_selected.emit(0)
            assert(not setup.signal_picker.get_parent().visible and not setup.options().has("signal_target"))
            setup.objective_picker.select(1)
            setup.objective_picker.item_selected.emit(1)
            setup.start_button.pressed.emit()
            dialog.hide()
        dialog.confirmed.emit()
        await process_frame
        assert(board.state.control.target == target and board.state.economy.facility_progression)
        var hud = app.immersive_battle_hud
        hud.refresh_from_board()
        assert(hud.signal_label.visible and hud.signal_label.text.contains("Meta %d" % target))
        board.autosave_warning = "Prueba de escritura"
        hud.refresh_from_board()
        assert(not hud.signal_label.visible and hud.autosave_notice.visible)
        board.autosave_warning = ""
        hud.refresh_from_board()
        assert(hud.signal_label.visible and not hud.autosave_notice.visible)
        assert(Codec.decode(FileAccess.get_file_as_string(Slots.AUTO_PATH)) == board.state)
        if index == 2 and DisplayServer.get_name() != "headless":
            app._set_compact_hud(true)
            app._open_battle_3d()
            for frame in range(6):
                await process_frame
            var view = app.battle_3d_view
            assert(view.visible and view._live_board == board)
            var live = view.immersive_hud
            assert(live.signal_label.is_visible_in_tree() and live.signal_label.text == hud.signal_label.text)
            assert(live.signal_label.get_visible_line_count() == 1)
            assert(not live.battle_3d_button.visible and hud.battle_3d_button.visible)
            var original_focus:Vector3 = view._look_at
            var original_zoom:float = view._camera_size
            assert(not view._auto_fit and original_zoom < view.overview_size(view._dims,view.holder.size))
            var visible_area := Rect2(0.145,0.24,0.71,0.58)
            for unit in board.state.units:
                if unit.faction == 0:
                    var world:Vector3 = view.Terrain.world_at(unit.pos)
                    var point:Vector2 = view.camera.unproject_position(world)/Vector2(view.preview.size)
                    assert(visible_area.has_point(point))
            view.ViewMode.set_full_screen(not view.map_only())
            view.apply_view_options()
            assert(view.map_only())
            view.ViewMode.set_full_screen(not view.map_only())
            view.apply_view_options()
            assert(not view.map_only() and view._camera_size == original_zoom and view._look_at == original_focus)
            if OS.has_environment("TARVOKA_SCORE_CAPTURE"):
                await create_timer(0.5).timeout
                await RenderingServer.frame_post_draw
                assert(root.get_texture().get_image().save_png(OS.get_environment("TARVOKA_SCORE_CAPTURE")) == OK)
            view.close_view()
            await process_frame
            app._open_battle_3d()
            assert(view._look_at == original_focus and view._camera_size == original_zoom)
            view.close_view()
            await process_frame
        assert(board.save_game(Slots.MANUAL_PATH))
        board.new_game()
        assert(not board.state.has("control"))
        hud.refresh_from_board()
        assert(not hud.signal_label.visible and hud.signal_label.text.is_empty())
        assert(app._load_game(Slots.MANUAL_PATH))
        assert(board.state.control.target == target)
        app._prepare_skirmish()
        assert(setup.signal_picker.selected == index and setup.options().signal_target == target)
        before = board.state.duplicate(true)
    setup.apply_defaults()
    setup.objective_picker.select(1)
    setup._changed(true)
    assert(setup.signal_picker.selected == 0)
    setup.load_choices({"objective":1,"signal_target":999})
    assert(setup.signal_picker.selected == 0)
    for invalid in [-1,0,1,21,999]:
        var restored:Dictionary = Session.start(before.units,before.terrain,0,false,true,false,false,false,"clear",false,false,invalid)
        assert(restored.control.target == 5)
    app.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS signal targets: 5/10/20, cancel, elimination, confirmation, autosave, manual reload, preset reset and invalid goals")
    quit()
