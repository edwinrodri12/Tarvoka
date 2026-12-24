extends SceneTree

const Home = preload("res://scripts/ui/HomeMenu.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")

func _initialize() -> void:
    call_deferred("_run")

func _tap(viewport: SubViewport, point: Vector2) -> void:
    for down in [true,false]:
        var event := InputEventMouseButton.new()
        event.position = point
        event.button_index = MOUSE_BUTTON_LEFT
        event.pressed = down
        viewport.push_input(event,true)

func _run() -> void:
    var viewport := SubViewport.new()
    viewport.gui_embed_subwindows = true
    root.add_child(viewport)
    var home := Home.new()
    home.theme = Chrome.create_theme()
    viewport.add_child(home)
    home.show()
    var taps := []
    for route in ["story","skirmish","arsenal","saves","settings","credits","continue"]:
        home.connect(route+"_requested",taps.append.bind(route))
    # The dummy font server reports triple-height lines. Exercise input
    # there too, and measure production landscape fit under GL.
    var sizes := [Vector2i(1280,720),Vector2i(1600,720),Vector2i(1449,665),Vector2i(1250,620),Vector2i(1280,960),Vector2i(1280,720)]
    for dimensions in sizes:
        if DisplayServer.get_name() == "headless":
            dimensions.y += 300
        viewport.size = dimensions
        for frame in 6:
            await process_frame
        var clip := home.home_scroll.get_global_rect()
        assert(home.size == Vector2(dimensions))
        assert(not home.home_scroll.get_v_scroll_bar().visible)
        assert(home._all_menu_buttons.size() == 9)
        taps.clear()
        for button in home._all_menu_buttons:
            var rect := button.get_global_rect()
            assert(clip.encloses(rect) and rect.size.y >= 48)
            var label: Label = button.get_child(0)
            assert(rect.encloses(label.get_global_rect()))
            assert(label.get_line_count() == 1 and label.size.x >= label.get_minimum_size().x)
            _tap(viewport,label.get_global_rect().get_center())
        assert(taps == ["story","skirmish","arsenal","saves","settings","credits"])
        var dialog := home._exit_dialog
        assert(dialog.visible and dialog.cancel_button_text == "Cancelar")
        await process_frame
        await process_frame
        assert(dialog.get_cancel_button().size.y >= 48)
        home._ask_exit()
        dialog.get_cancel_button().pressed.emit()
        await process_frame
        assert(not dialog.visible and not home._exit_requested)
        dialog.confirmed.emit()
        _tap(viewport,home.primary_buttons["Continuar"].get_global_rect().get_center())
        assert(taps.back() == "continue" and taps.size() == 7)
        home._ask_exit()
        home.hide()
        home.show()
        assert(not dialog.visible and not home._exit_requested)
        dialog.confirmed.emit()
    viewport.queue_free()
    await process_frame
    print("PASS home menu: 6 layouts, 54 pointer taps, 12 cancellations and stale exit callbacks")
    quit(0)
