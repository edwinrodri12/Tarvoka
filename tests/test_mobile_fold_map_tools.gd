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
    var hud = view.immersive_hud
    var unchanged: Dictionary = main.board.state.duplicate(true)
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
    view.close_view()
    main._open_battle_3d()
    assert(not hud.camera_buttons.is_visible_in_tree())
    assert(main.board.state==unchanged)
    main.free()
    print("PASS mobile map tools: hidden by default, toggle, minimap preference and reopen")
    quit(0)
