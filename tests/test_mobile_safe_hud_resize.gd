extends SceneTree
# Stress real anchored Godot controls across inset and parent changes.
# No Android adapter or gameplay authority is injected here.
const HUD = preload("res://scripts/ui/ImmersiveBattleHud.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Mapper = preload("res://scripts/ui/MobileSafeRect.gd")
const Storage = preload("res://tests/qa_isolated_user_data.gd")

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Safe HUD resize watchdog")
    quit(1)

func _settle() -> void:
    for i in range(6):
        await process_frame

func _bounds(hud: Control, available: Rect2) -> void:
    assert(available.grow(0.01).encloses(hud.get_global_rect()),"HUD outside actual available rect")
    for control in [hud.top_bar,hud.radar_panel,hud.camera_buttons,hud.unit_panel,hud.order_panel,
            hud.menu_button,hud.objective_button,hud.battle_3d_button,hud.order_cancel,
            hud.end_turn_button,hud.supply_button]:
        assert(available.grow(0.01).encloses(control.get_global_rect()),str(control.name)+" outside area: "+str(control.get_global_rect()))
    for button in [hud.menu_button,hud.objective_button,hud.battle_3d_button,hud.order_cancel,hud.end_turn_button,hud.supply_button]:
        assert(button.size.x>=44.0 and button.size.y>=44.0)
    for button in hud.camera_buttons.get_children():
        assert(button.size.x>=44.0 and button.size.y>=44.0)
        assert(available.grow(0.01).encloses(button.get_global_rect()))
    assert(not hud.unit_panel.get_global_rect().intersects(hud.supply_button.get_global_rect()))
    assert(not hud.end_turn_button.get_global_rect().intersects(hud.supply_button.get_global_rect()))
    assert(not hud.radar_panel.get_global_rect().intersects(hud.order_panel.get_global_rect()))
    assert(not hud.camera_buttons.get_global_rect().intersects(hud.unit_panel.get_global_rect()))

func _run() -> void:
    create_timer(60.0).timeout.connect(_watchdog)
    if not Storage.begin("safe_hud_resize"):
        quit(1)
        return
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var host := Control.new()
    host.size=Vector2(1520,720)
    root.add_child(host)
    var board = Board.new()
    board.autosave_enabled=false
    root.add_child(board)
    var hud = HUD.new()
    host.add_child(hud)
    hud.attach_board(board)
    hud.show()
    await _settle()
    var original: Dictionary=board.state.duplicate(true)
    var safe := Rect2(24,12,1460,650)
    assert(hud.apply_safe_viewport_rect(safe))
    hud.unit_panel.show()
    hud.supply_button.show()
    hud.order_panel.show()
    await _settle()
    _bounds(hud,safe)
    var before: Rect2=hud.get_global_rect()
    host.size=Vector2(1700,800)
    # With absolute anchors, even before the deferred sort, the growing parent
    # cannot expand the old safe rectangle. Then verify actual controls.
    assert(hud.get_global_rect().is_equal_approx(before))
    await _settle()
    _bounds(hud,safe)
    host.size=Vector2(1280,630)
    await _settle()
    var available: Rect2=safe.intersection(host.get_global_rect())
    assert(hud.get_global_rect().is_equal_approx(available))
    _bounds(hud,available)
    host.position=Vector2(36,20)
    await _settle()
    available=safe.intersection(host.get_global_rect())
    assert(hud.get_global_rect().is_equal_approx(available))
    _bounds(hud,available)
    host.position=Vector2.ZERO
    host.size=Vector2(1520,720)
    await _settle()
    assert(hud.get_global_rect().is_equal_approx(safe))
    assert(board.state==original)
    print("PASS safe HUD parent growth shrink translation and recovery retain bounded actual allocation")

    # Test compact safe allocations rather than a legacy un-inset viewport.
    var dimensions: Array[Vector2]=[Vector2(915,412),Vector2(882,411),Vector2(780,360),
        Vector2(680,340),Vector2(640,320),Vector2(600,310),Vector2(915,412)]
    for dims in dimensions:
        host.size=dims
        await _settle()
        var usable := Rect2(12,8,dims.x-24,dims.y-28)
        assert(hud.apply_safe_viewport_rect(usable))
        hud.reflow_for_size(dims)
        await _settle()
        assert(hud.get_global_rect().is_equal_approx(usable))
        _bounds(hud,usable)
        assert(board.state==original)
        print("SAFE_COMPACT %s %s" % [dims,usable])
    print("PASS seven compact inset allocations preserve 44px controls and nonoverlap")
    var accepted: Rect2=hud.get_global_rect()
    assert(not hud.apply_safe_viewport_rect(Rect2(0,0,200,100)))
    assert(hud.get_global_rect().is_equal_approx(accepted))
    # Clear while a deferred parent update is queued; it must not reapply
    # stale safe mode after normal layout has been explicitly restored.
    host.size=Vector2(1000,500)
    hud.clear_safe_viewport_rect()
    await _settle()
    assert(hud.get_global_rect().is_equal_approx(host.get_global_rect()))
    host.size=Vector2(1280,720)
    await _settle()
    assert(hud.get_global_rect().is_equal_approx(host.get_global_rect()))
    assert(board.state==original)
    host.queue_free()
    board.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS safe HUD invalid resize rejection and explicit clear cancel stale deferred layout")
    quit(0)
