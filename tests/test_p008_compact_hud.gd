extends SceneTree

const HUD = preload("res://scripts/ui/ImmersiveBattleHud.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var host := Control.new()
    root.add_child(host)
    var board = Board.new()
    board.autosave_enabled = false
    root.add_child(board)
    var hud = HUD.new()
    host.add_child(hud)
    hud.attach_board(board)
    hud.show()
    var human: Dictionary = board.state.duplicate(true)
    var enemy: Dictionary = Session.end_turn(human)
    assert(enemy.get("valid",false))
    # A real enemy phase must give an explicit cue independent of color.
    board.state = enemy["state"]
    hud.refresh_from_board()
    assert(hud.turn_label.text == "TURNO DEL RIVAL")
    assert(hud.idle_label.text.contains("rival"))
    assert(hud.end_turn_button.disabled)
    assert(hud.end_turn_button.tooltip_text.contains("rival"))
    board.state = human
    hud.refresh_from_board()
    assert(hud.turn_label.text == "TU TURNO")
    assert(not hud.end_turn_button.disabled)

    # Include short landscape windows and return from desktop to the minimum size.
    for viewport in [Vector2(568,320),Vector2(640,360),Vector2(780,360),
            Vector2(882,411),Vector2(915,412),Vector2(640,300),Vector2(560,280),
            Vector2(1280,720),Vector2(1600,900),Vector2(560,280)]:
        # Resize the parent, not its full-rect anchored child. Measure the
        # allocation Godot actually produced before requesting HUD reflow.
        host.size = viewport
        await process_frame
        assert(hud.get_rect().is_equal_approx(Rect2(Vector2.ZERO,viewport)))
        board.state = enemy["state"]
        hud.refresh_from_board()
        hud.reflow_for_size(hud.size)
        # Force the two optional panels visible solely to stress the geometry.
        # This must not execute a supply order or change battle data.
        hud.unit_panel.show()
        hud.supply_button.show()
        hud.order_panel.show()
        await process_frame
        await process_frame
        assert(hud.get_rect().is_equal_approx(Rect2(Vector2.ZERO,viewport)))
        assert(hud.turn_label.size.x > 0.0)
        var text_width: float = hud.turn_label.get_theme_font("font").get_string_size(
            hud.turn_label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,hud.turn_label.get_theme_font_size("font_size")).x
        assert(hud.turn_label.size.x >= text_width)
        assert(Rect2(Vector2.ZERO,viewport).encloses(hud.top_bar.get_rect()))
        for button in [hud.objective_button,hud.battle_3d_button,hud.menu_button,hud.order_cancel,hud.end_turn_button,hud.supply_button]:
            assert(button.size.x >= 44 and button.size.y >= 44)
            assert(Rect2(Vector2.ZERO,viewport).encloses(Rect2(button.global_position-host.global_position,button.size)))
        for button in hud.camera_buttons.get_children():
            assert(button.size.x >= 44 and button.size.y >= 44)
            assert(Rect2(Vector2.ZERO,viewport).encloses(Rect2(button.global_position-host.global_position,button.size)))
        print("P008_GEOMETRY %s unit=%s supply=%s end=%s radar=%s order=%s camera=%s" % [viewport,hud.unit_panel.get_rect(),hud.supply_button.get_rect(),hud.end_turn_button.get_rect(),hud.radar_panel.get_rect(),hud.order_panel.get_rect(),hud.camera_buttons.get_rect()])
        for panel in [hud.unit_panel,hud.order_panel,hud.radar_panel,hud.camera_buttons]:
            assert(Rect2(Vector2.ZERO,viewport).encloses(panel.get_rect()))
        assert(not hud.unit_panel.get_rect().intersects(hud.supply_button.get_rect()))
        assert(not hud.end_turn_button.get_rect().intersects(hud.supply_button.get_rect()))
        assert(not hud.radar_panel.get_rect().intersects(hud.order_panel.get_rect()))
        assert(not hud.camera_buttons.get_rect().intersects(hud.unit_panel.get_rect()))
        if viewport.y < 530.0:
            assert(hud.unit_panel.position.y - hud.camera_buttons.get_rect().end.y >= 8.0)
            # The themed 56px camera row needs more space than the old
            # nominal 45px estimate. The extreme 280px viewport still
            # retains at least 40px of minimap without shrinking controls.
            assert(hud.radar_panel.size.y >= 40.0)
            assert(not hud.radar_panel.get_rect().intersects(hud.camera_buttons.get_rect()))
        assert(board.state == enemy["state"])
        print("PASS HUD viewport %dx%d: turn text, 44px controls and non-overlapping panels" % [viewport.x,viewport.y])
    board.state = human
    hud.refresh_from_board()
    assert(not hud.supply_button.visible and not hud.order_panel.visible)
    assert(board.state == human)
    host.queue_free()
    board.queue_free()
    await process_frame
    print("PASS HUD anchored host: ten parent-driven resizes, actual allocations and camera touch containment")
    print("PASS P0-08 compact HUD accessibility geometry")
    quit(0)
