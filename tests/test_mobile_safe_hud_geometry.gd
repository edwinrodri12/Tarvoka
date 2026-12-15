extends SceneTree
# Real Godot Controls, actual allocated rectangles, not predicted coordinates.
# Uses measured API36 sample [0,1014][2280,1080], with 8px guard.
const Mapper = preload("res://scripts/ui/MobileSafeRect.gd")
const HUD = preload("res://scripts/ui/ImmersiveBattleHud.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Safe HUD geometry watchdog")
    quit(1)

func _settle() -> void:
    for i in range(5):
        await process_frame

func _enclosed(control: Control, safe: Rect2, minimum: bool = false) -> void:
    assert(is_instance_valid(control))
    assert(control.size.x > 0.0 and control.size.y > 0.0)
    var bounds := control.get_global_rect()
    assert(safe.grow(0.01).encloses(bounds),"Control outside safe rectangle: "+str(control.name)+" "+str(bounds)+" vs "+str(safe))
    if minimum:
        assert(control.size.x >= 44.0 and control.size.y >= 44.0)

func _run() -> void:
    create_timer(60.0).timeout.connect(_watchdog)
    if not Storage.begin("mobile_safe_hud_geometry"):
        quit(1)
        return
    var window := Rect2(0,0,2280,1080)
    var display_safe := Rect2(0,0,2280,1014)
    var logical := Rect2(0,0,1520,720)
    var projected: Rect2 = Mapper.project(window,display_safe,logical)
    assert(projected.is_equal_approx(Rect2(0,0,1520,670.6666667)))
    assert(Mapper.project(display_safe,display_safe,logical).is_equal_approx(logical))
    var decoded: Dictionary = Mapper.decode_android_snapshot("1,0,0,2280,1080,0,0,2280,1014",logical)
    assert(decoded["logical_safe"].is_equal_approx(projected))
    decoded=Mapper.decode_android_snapshot("1,0,0,2280,1014,0,0,2280,1014",logical)
    assert(decoded["logical_safe"].is_equal_approx(logical))
    for bad in ["","2,0,0,2280,1080,0,0,2280,1014","1,0,0,2280,1080,0,0,2280,","1,0,0,2280,1080,0,0,x,1014","1,0,0,0,1080,0,0,2280,1014","1,0,0,228000,1080,0,0,2280,1014"]:
        assert(Mapper.decode_android_snapshot(bad,logical).is_empty())
    # Already fitted with nonzero physical origin, asymmetric cutout, rotation.
    assert(Mapper.project(Rect2(120,20,2000,980),Rect2(100,0,2100,1014),logical).is_equal_approx(logical))
    var inset: Rect2 = Mapper.project(window,Rect2(90,24,2130,990),logical)
    assert(inset.position.is_equal_approx(Vector2(65.333333,21.333333)))
    assert(inset.end.is_equal_approx(Vector2(1474.666667,670.666667)))
    assert(Mapper.project(Rect2(0,0,1080,2280),Rect2(0,90,1080,2120),Rect2(0,0,720,1520)).position.y > 60.0)
    for invalid in [Rect2(),Rect2(3000,0,50,50),Rect2(0,0,-1,5)]:
        assert(not Mapper.project(window,invalid,logical).has_area())
    assert(not Mapper.project(window,display_safe,logical,-1.0).has_area())
    var tank: Dictionary = Roles.make_unit("T",0,Vector2i(1,2),"tank")
    assert(HUD._supply_readout(tank).is_empty(),"legacy unit has no invented reserves")
    Logistics.equip(tank)
    tank["ammo"]=0
    tank["fuel"]=2
    assert(HUD._supply_readout(tank)=="Mun 0/%d · Comb 2/%d" % [Logistics.ammo_capacity("tank"),Logistics.fuel_capacity("tank")])
    var malformed: Dictionary = tank.duplicate(true)
    malformed["fuel"]=-1
    assert(HUD._supply_readout(malformed).is_empty(),"invalid reserves not displayed")
    var infantry: Dictionary = Roles.make_unit("I",0,Vector2i(1,2),"line")
    Logistics.equip(infantry)
    assert(HUD._supply_readout(infantry).begins_with("Mun ") and not HUD._supply_readout(infantry).contains("Comb"))
    print("PASS HUD supply readout: legacy, depleted, malformed, and infantry")
    print("PASS safe HUD physical mapping: exact bottom bar, asymmetric cutouts, portrait, nonzero origin and no double subtraction")

    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var host := Control.new()
    host.size=logical.size
    root.add_child(host)
    var board = Board.new()
    board.autosave_enabled=false
    root.add_child(board)
    var hud = HUD.new()
    host.add_child(hud)
    hud.attach_board(board)
    hud.show()
    await _settle()
    hud.reflow_for_size(host.size)
    await _settle()
    var original_state: Dictionary = board.state.duplicate(true)
    var original_end: Rect2 = hud.end_turn_button.get_global_rect()
    assert(original_end.end.y > projected.end.y,"Expected legacy HUD baseline to overlap measured navigation safe limit")
    var configurations: Array[Rect2] = [projected,inset,Rect2(20,10,1480,650),projected]
    for safe in configurations:
        assert(hud.apply_safe_viewport_rect(safe))
        await _settle()
        # Main and 3D view can both request reflow using the full allocation.
        # The opt-in safe allocation must remain authoritative.
        hud.reflow_for_size(host.size)
        hud.unit_panel.show()
        hud.supply_button.show()
        hud.order_panel.show()
        await _settle()
        assert(safe.grow(0.01).encloses(hud.get_global_rect()))
        for item in [hud.top_bar,hud.radar_panel,hud.camera_buttons,hud.unit_panel,hud.order_panel]:
            _enclosed(item,safe)
        for button in [hud.menu_button,hud.objective_button,hud.battle_3d_button,hud.order_cancel,hud.end_turn_button,hud.supply_button]:
            _enclosed(button,safe,true)
        for button in hud.camera_buttons.get_children():
            _enclosed(button,safe,true)
        assert(not hud.unit_panel.get_global_rect().intersects(hud.supply_button.get_global_rect()))
        assert(not hud.end_turn_button.get_global_rect().intersects(hud.supply_button.get_global_rect()))
        assert(not hud.radar_panel.get_global_rect().intersects(hud.order_panel.get_global_rect()))
        assert(board.state==original_state)
    # Same native insets, different actual order visibility: a new receipt
    # must be observable without requiring a resize or another JNI update.
    var raw := "1,0,0,2280,1080,0,0,2280,1014"
    hud.order_panel.hide()
    await _settle()
    var idle: Dictionary = hud._safe_geometry_payload(raw,logical,projected)
    assert(not idle["controls"].has("order_cancel"))
    hud.order_panel.show()
    hud.order_cancel.show()
    await _settle()
    var pending: Dictionary = hud._safe_geometry_payload(raw,logical,projected)
    assert(pending["controls"].has("order_cancel") and idle["snapshot"]==pending["snapshot"])
    assert(idle["safe"]==pending["safe"] and idle!=pending)
    var rect: Array = pending["controls"]["order_cancel"]
    assert(projected.grow(0.01).encloses(Rect2(rect[0],rect[1],rect[2],rect[3])))
    hud.order_panel.hide()
    await _settle()
    assert(hud._safe_geometry_payload(raw,logical,projected)==idle)
    assert(board.state==original_state)
    print("PASS safe HUD receipt follows visible cancel control without inset changes or rule mutations")
    var retained: Rect2 = hud.get_global_rect()
    assert(not hud.apply_safe_viewport_rect(Rect2(0,0,200,100)))
    assert(hud.get_global_rect().is_equal_approx(retained))
    hud.clear_safe_viewport_rect()
    await _settle()
    assert(hud.get_global_rect().is_equal_approx(logical))
    assert(hud.end_turn_button.get_global_rect().is_equal_approx(original_end))
    host.queue_free()
    board.queue_free()
    await _settle()
    print("PASS safe HUD actual allocated controls: end turn, cancellation, camera, supply, radar, unit and order panels; reversible, no rule or state change")

    # Main's real compact HUD is parented inside a board margin container.
    # Global safe viewport coordinates must be intersected with that parent.
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main._set_compact_hud(true)
    main.home_menu.hide()
    main._sync_tactical_layout_visibility()
    await _settle()
    var actual_hud: Control=main.immersive_battle_hud
    assert(actual_hud.apply_safe_viewport_rect(projected))
    await _settle()
    var save_snapshot: Dictionary=main.board.state.duplicate(true)
    main.layout_for_size(logical.size)
    await _settle()
    _enclosed(actual_hud.end_turn_button,projected,true)
    _enclosed(actual_hud.menu_button,projected,true)
    assert(main.board.state==save_snapshot)
    actual_hud.clear_safe_viewport_rect()
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS Main real compact HUD safe rectangle with board margins and unchanged battle")
    quit(0)
