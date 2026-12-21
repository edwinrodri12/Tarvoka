extends SceneTree

const SiteData = preload("res://scripts/ui/SiteInteractionData.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    root.size = Vector2i(960,540)
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board = main.board
    board.autosave_enabled = false
    board.ai_enabled = false
    board.new_game(0,false,false,false,true,true)
    var baseline: Dictionary = board.state.duplicate(true)
    var city := Vector2i(3,4)
    var allied_factory := Vector2i(0,3)
    var rival_factory := Vector2i(9,3)
    main._open_battle_3d()
    var view = main.battle_3d_view
    assert(view != null and view.visible)
    assert(view._live_board == board)
    var card = view.building_info_panel
    assert(card != null and card.get_parent() == view)
    assert(not card.visible)

    assert(view.tap_battle_cell(city))
    assert(card.visible)
    assert(card.owner_label.text.contains("NEUTRAL"))
    assert(not card.production_button.visible)
    assert(board.state == baseline)

    assert(view.tap_battle_cell(rival_factory))
    assert(card.visible)
    assert(card.owner_label.text.contains("ENEMIGO"))
    assert(not card.production_button.visible)
    assert(board.state == baseline)

    assert(view.tap_battle_cell(allied_factory))
    assert(card.visible)
    assert(card.owner_label.text.contains("ALIADO"))
    assert(card.production_button.visible and not card.production_button.disabled)
    var forwarded: Array = []
    view.site_production_requested.connect(
        func(pos: Vector2i): forwarded.append(pos))
    card.production_button.pressed.emit()
    assert(forwarded.size()==1 and forwarded[0]==allied_factory)
    assert(not view.visible)
    assert(main.command_menu.visible)
    assert(main.command_menu.tabs.current_tab == 2)
    assert(board.selected_factory_pos == allied_factory)
    assert(board.state == baseline) # No implicit purchases or turns.

    main.command_menu.hide()
    board.cancel_selection()
    main._open_battle_3d()
    view = main.battle_3d_view
    assert(view.tap_battle_cell(allied_factory))
    card = view.building_info_panel
    assert(card.visible)
    card.close_button.pressed.emit()
    assert(not card.visible)
    # Rebuilds and selection focus never reopen a closed card by themselves.
    view._refresh_from_board()
    assert(not card.visible)
    assert(view.inspect_cell(allied_factory,false))
    assert(not card.visible)
    # A new explicit tap on the same building does reopen it.
    assert(view.tap_battle_cell(allied_factory))
    assert(card.visible)
    card.close_button.pressed.emit()
    assert(view.tap_battle_cell(city))
    assert(card.visible)
    card.close_button.pressed.emit()
    # Selecting a unit that stands on a factory (where new units appear)
    # selects the unit; it does not cover the screen with the factory card.
    for unit in board.state["units"]:
        if int(unit.get("faction",-1)) == 0:
            unit["pos"] = allied_factory
            break
    view._refresh_from_board()
    assert(view.tap_battle_cell(allied_factory))
    assert(not card.visible)
    assert(not str(board.selected_id).is_empty())
    view._refresh_from_board()
    assert(not card.visible)
    # Edwin (S23): the legacy 2D card was drawn ABOVE the live 3D view
    # (z_index 16) whenever the board inspected a building, but its close
    # button sat under the 3D view. It must never show while 3D covers it.
    board.cancel_selection()
    board.tap_tactical_cell(city)
    await process_frame
    assert(not main.building_info_panel.is_visible_in_tree())
    main._open_site_production(allied_factory)
    main.command_menu.hide()
    main._open_default_battle_3d()
    await process_frame
    assert(view.visible)
    assert(not main.building_info_panel.is_visible_in_tree())
    view.close_view()
    # Back in 2D the same card is reachable and closable again.
    board.cancel_selection()
    board.tap_tactical_cell(city)
    await process_frame
    assert(main.building_info_panel.is_visible_in_tree())
    main.building_info_panel.close_button.pressed.emit()
    assert(not main.building_info_panel.visible)
    board.cancel_selection()

    # Standalone offline preview never unlocks a live-game purchase.
    var safe: Dictionary = SiteData.describe(baseline,allied_factory,0)
    assert(safe.get("production",false))
    assert(view.open_from_state(baseline,"",0))
    assert(view.inspect_cell(allied_factory,false))
    assert(view.building_info_panel.visible)
    assert(view.building_info_panel.production_button.disabled)
    view.close_view()

    main.queue_free()
    await process_frame
    print("PASS BUILDING INFO 3D: city/hostile previews, live factory catalog, no auto-spend, close and read-only isolation")
    quit(0)
