extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Iso = preload("res://scripts/ui/IsoProjection.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

# Exercise real Control rectangles after Container sorting, not just offsets.
# A short landscape window used to overlap the camera rail with the unit card.
func _check_short_landscape_hud() -> void:
    var hud = preload("res://scripts/ui/ImmersiveBattleHud.gd").new()
    root.add_child(hud)
    hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    hud.show()
    hud.unit_panel.show()
    hud.unit_name.text = "Unidad de prueba"
    hud.unit_stats.text = "PV 10  ·  ATQ 5  ·  DEF 2"
    hud.order_panel.show()
    hud.order_title.text = "TOCA OTRA VEZ PARA MOVER"
    hud.order_detail.text = "Casilla (10,10) · Coste 3"
    hud.supply_button.show()
    for dimensions in [Vector2(882,411), Vector2(780,360), Vector2(640,300),
            Vector2(560,280), Vector2(1280,720), Vector2(640,300)]:
        hud.size = dimensions
        hud.reflow_for_size(dimensions)
        await process_frame
        await process_frame
        var radar_rect: Rect2 = hud.radar_panel.get_global_rect()
        var camera_rect: Rect2 = hud.camera_buttons.get_global_rect()
        var card_rect: Rect2 = hud.unit_panel.get_global_rect()
        assert(not radar_rect.intersects(camera_rect), "Radar/camera overlap at %s" % dimensions)
        assert(not camera_rect.intersects(card_rect), "Camera/card overlap at %s" % dimensions)
        if dimensions.y < 530.0:
            assert(card_rect.position.y - camera_rect.end.y >= 8.0,
                "Camera/card separation lost at %s" % dimensions)
            assert(not hud.camera_buttons.vertical)
            # The themed 56px camera row needs more space than the old
            # nominal 45px estimate. The extreme 280px viewport still
            # retains at least 40px of minimap without shrinking controls.
            assert(radar_rect.size.y >= 40.0)
        else:
            assert(hud.camera_buttons.vertical)
        for button in hud.camera_buttons.get_children():
            assert(button.size.x >= 44.0 and button.size.y >= 44.0)
        assert(not hud.end_turn_button.get_global_rect().intersects(card_rect))
        assert(not hud.supply_button.get_global_rect().intersects(card_rect))
    hud.queue_free()
    await process_frame

func _run() -> void:
    await _check_short_landscape_hud()
    var board := Board.new()
    board.ai_enabled = false
    board.size = Vector2(900,580)
    root.add_child(board)
    for dims in [Vector2i(24,18),Vector2i(40,30)]:
        board.new_game(Scenarios.RANDOM_SCENARIO_ID,true,true,true,true,true,true,0,12345,dims)
        var before: Dictionary = board.state.duplicate(true)
        assert(board.frame_player_force())
        assert(board.view_zoom > 1.0)
        assert(board.state == before)
        var total := Vector2.ZERO
        var n := 0
        for unit in board.state["units"]:
            if int(unit["faction"]) == 0 and int(unit["hp"]) > 0:
                total += Vector2(unit["pos"])
                n += 1
        var focus := Vector2i(roundi(total.x/n),roundi(total.y/n))
        var classical: Vector2 = board._board_origin()+(Vector2(focus)+Vector2(0.5,0.5))*board._cell_size()
        assert(classical.distance_to(board.size*0.5) < board._cell_size()*0.05)
        board.set_isometric(true)
        assert(board.frame_player_force())
        assert(board.iso_zoom > 1.0)
        var projected: Vector2 = Iso.center(focus,board.size,board.iso_zoom,board.iso_pan,dims)
        assert(projected.distance_to(board.size*0.5) < 0.05)
        assert(board.state == before)
        board.set_isometric(false)
    board.queue_free()

    var view: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(view)
    await process_frame
    var game: Control = view.board
    assert(view.battle_hud_toggle != null and view.battle_hud_commands != null)
    assert(view.sidebar.visible)
    var untouched: Dictionary = game.state.duplicate(true)
    view._set_compact_hud(true)
    await process_frame
    assert(view.battle_hud_compact)
    assert(not view.sidebar.visible)
    assert(not view.battle_hud_commands.visible)
    var hud = view.immersive_battle_hud
    assert(hud.visible)
    assert(hud.radar.board == game)
    assert(hud.faction_crest.texture != null)
    assert(not view.battle_hud_toggle.visible)
    assert(hud.end_turn_button.custom_minimum_size.y >= 44)
    view._process(0.0)
    assert(hud.end_turn_button.disabled == view.end_button.disabled)
    assert(view.compact_confirm.disabled == view.confirm_button.disabled)
    assert(view.compact_cancel.disabled == view.cancel_button.disabled)
    assert(game.state == untouched)

    # The fullscreen buttons must drive the same confirmation-safe orders.
    var initial_cell: Vector2 = game._board_origin()+Vector2(1.5,2.5)*game._cell_size()
    var move_cell: Vector2 = game._board_origin()+Vector2(2.5,2.5)*game._cell_size()
    game._tap(initial_cell)
    game._tap(move_cell)
    view._process(0.0)
    assert(not game.pending_order.is_empty())
    assert(hud.end_turn_button.disabled)
    assert(hud.order_panel.visible)
    assert(hud.order_title.text.contains("MOVER"))
    var old_turn: int = int(game.state["faction"])
    hud.end_turn_button.pressed.emit() # Still protected by _end_turn.
    assert(int(game.state["faction"]) == old_turn)
    assert(not game.pending_order.is_empty())
    # Confirm on the MAP itself, no separate move menu or button.
    game._tap(move_cell)
    assert(game.pending_order.is_empty())
    assert(game.state["units"][0]["pos"] == Vector2i(2,2))
    view._process(0.0)
    assert(not hud.end_turn_button.disabled)
    game.selected_id = "A"
    view._process(0.0)
    assert(hud.unit_panel.visible)
    view._cancel_selection()
    assert(game.selected_id.is_empty())
    assert(not hud.order_panel.visible)

    # Gear/menu from the floating HUD opens the real command center without
    # switching to the old 2-row developer HUD.
    var saved: Dictionary = game.state.duplicate(true)
    hud.menu_button.pressed.emit()
    await process_frame
    assert(view.battle_hud_compact)
    assert(view.command_menu.visible)
    assert(view.scenario_picker != null and view.map_size_picker != null)
    assert(view.production_picker != null and view.produce_button != null)
    view._close_command_menu()
    view._set_compact_hud(false)
    assert(view.battle_hud_toggle.visible)
    assert(view.sidebar.visible)
    assert(view.battle_hud_toggle.text == "Ampliar mapa")
    view.battle_hud_toggle.pressed.emit()
    await process_frame
    assert(view.battle_hud_compact and hud.visible)
    assert(not view.sidebar.visible)
    assert(game.state == saved)
    # Camera shortcuts still call the real board, not a separate HUD camera.
    view._toggle_isometric_view()
    assert(game.iso_enabled)
    assert(game.state == saved)
    var dims: Vector2i = game.map_dimensions()
    var old_zoom: float = game.iso_zoom
    hud.camera_buttons.get_node("CentrarMapa").pressed.emit()
    assert(game.iso_zoom >= old_zoom or dims.x == 10)
    assert(game.state == saved)
    # Victory is still announced in fullscreen status, even with sidebar closed.
    game.state["winner"] = 0
    view._process(0.0)
    assert(view.compact_status.text == "Batalla terminada")
    assert(hud.end_turn_button.disabled)
    assert(hud.turn_label.text.contains("FINALIZADA"))
    assert(view.result_banner.visible)
    view.queue_free()
    print("PASS battle HUD: mobile fullscreen action bar, menu restore, battle safety and 24x18/40x30 army camera")
    quit(0)
