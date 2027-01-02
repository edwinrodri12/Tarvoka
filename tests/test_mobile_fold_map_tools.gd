extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main._open_battle_3d()
    var view = main.battle_3d_view
    var unchanged: Dictionary = main.board.state.duplicate(true)
    # The live battle has no fold button: the minimap is chosen in the settings.
    assert(not view.immersive_hud.map_tools_button.visible and not view.immersive_hud.camera_buttons.visible)
    assert(view.immersive_hud.radar_panel.is_visible_in_tree() == main._minimap_preference)
    view.close_view()
    assert(not view.visible)
    main._set_compact_hud(true)
    var hud = main.immersive_battle_hud
    hud._fold_map_tools = true
    hud.set_map_tools_open(false)
    assert(hud.map_tools_button.is_visible_in_tree())
    assert(not hud.camera_buttons.is_visible_in_tree() and not hud.radar_panel.is_visible_in_tree())
    assert(hud.end_turn_button.is_visible_in_tree())
    hud.map_tools_button.pressed.emit()
    assert(hud.camera_buttons.is_visible_in_tree() and hud.radar_panel.is_visible_in_tree())
    hud.radar_panel.hide()
    hud.map_tools_button.pressed.emit()
    hud.map_tools_button.pressed.emit()
    assert(hud.camera_buttons.is_visible_in_tree() and not hud.radar_panel.is_visible_in_tree())
    assert(main.board.state==unchanged)
    main.free()
    print("PASS mobile map tools: hidden by default, toggle and minimap preference; none in the live battle")
    quit(0)
