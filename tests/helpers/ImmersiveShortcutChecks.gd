extends RefCounted

static func run(main: Control, fixture: Dictionary) -> void:
    var board: Control=main.board
    var hud: Control=main.immersive_battle_hud
    var strip: GridContainer=main.compact_tactical_shortcuts
    var buttons: Array=[main.compact_next_unit,main.compact_attention_unit,main.compact_threat_button,main.compact_alerts_button]
    assert(strip.get_parent()==hud and strip.get_child_count()==4)
    _check_startup_geometry(main)
    assert(not main.battle_hud_commands.is_visible_in_tree())
    main._continue_from_home()
    assert(not main.home_menu.visible)
    board.selected_id="A"
    main._process(0.0)
    # Use actual sorted Control rectangles, not nominal offsets.
    hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    var layouts: int=0
    for dims in [Vector2(882,411),Vector2(780,360),Vector2(640,300),Vector2(560,280),Vector2(1280,720),Vector2(411,882),Vector2(640,300)]:
        hud.size=dims
        hud.reflow_for_size(dims)
        await main.get_tree().process_frame
        await main.get_tree().process_frame
        main._layout_compact_comparison()
        await main.get_tree().process_frame
        var rect: Rect2=strip.get_global_rect()
        assert(strip.is_visible_in_tree(),"Missing tactical shortcuts at %s, minimum %s, HUD %s" % [dims,strip.get_combined_minimum_size(),hud.size])
        assert(strip.columns in [2,4])
        assert(hud.get_global_rect().encloses(rect),"Outside HUD at %s" % dims)
        for other in [hud.top_bar,hud.radar_panel,hud.camera_buttons,hud.unit_panel,hud.idle_label,hud.end_turn_button,hud.supply_button,hud.order_panel,main.compact_compare_button]:
            if other.is_visible_in_tree():
                assert(not rect.intersects(other.get_global_rect()),"Shortcut overlap at %s: %s" % [dims,other.name])
        for button in buttons:
            assert(button.get_parent()==strip and button.is_visible_in_tree())
            assert(button.size.x>=44.0 and button.size.y>=44.0)
            assert(not button.clip_text and button.size.x>=button.get_combined_minimum_size().x)
            assert(button.get_theme_font_size("font_size")==12)
            assert(rect.encloses(button.get_global_rect()))
        for first in range(buttons.size()):
            for second in range(first+1,buttons.size()):
                assert(not buttons[first].get_global_rect().intersects(buttons[second].get_global_rect()))
        layouts+=1
    hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    main.layout_for_size(main.get_viewport_rect().size)
    await main.get_tree().process_frame
    main._layout_compact_comparison()
    await main.get_tree().process_frame
    assert(strip.is_visible_in_tree())
    assert(board.state==fixture)
    # Existing read-only risk and alerts actions are now reachable.
    var previous_risk: bool=board.threat_preview_enabled
    await _click(main.compact_threat_button)
    assert(board.threat_preview_enabled!=previous_risk and board.state==fixture)
    await _click(main.compact_threat_button)
    assert(board.threat_preview_enabled==previous_risk)
    await _click(main.compact_alerts_button)
    assert(main.objectives_panel.is_visible_in_tree() and main.objectives_panel.tabs.current_tab==2)
    assert(board.state==fixture and board.pending_order.is_empty())
    main._close_objectives_radar()
    await main.get_tree().process_frame
    board.selected_id=""
    main._process(0.0)
    await _click(main.compact_next_unit)
    assert(board.selected_id=="A" and board.state==fixture)
    await _click(main.compact_attention_unit)
    assert(board.selected_id=="T" and board.state==fixture)
    # Never navigate away from a live comparison, AI work or campaign lock.
    var denied: int=0
    for mode in ["compare","campaign","ai"]:
        board.selected_id="A"
        board.campaign_locked=mode=="campaign"
        board._ai_running=mode=="ai"
        if mode=="compare":
            assert(board.toggle_destination_comparison())
        main._process(0.0)
        assert(main.compact_next_unit.disabled and main.compact_attention_unit.disabled)
        if mode=="compare":
            assert(not strip.is_visible_in_tree() and main.compact_compare_panel.is_visible_in_tree())
        var before: Dictionary=board.state.duplicate(true)
        var pan: Vector2=board.view_pan
        main.compact_next_unit.pressed.emit()
        main.compact_attention_unit.pressed.emit()
        assert(board.selected_id=="A" and board.view_pan==pan and board.state==before)
        assert(board.pending_order.is_empty())
        if mode=="compare":
            assert(board.compare_mode)
            assert(not board.toggle_destination_comparison() and not board.compare_mode)
        board.campaign_locked=false
        board._ai_running=false
        main._process(0.0)
        assert(strip.is_visible_in_tree() and not main.compact_next_unit.disabled)
        denied+=2
    board.selected_id=""
    main._process(0.0)
    assert(board.state==fixture and layouts==7 and denied==6)
    print("PASS immersive tactical shortcuts: 7 native layouts, 28 visible touch targets, 6 blocked navigation signals, live risk and alerts, no mutation")
    print("PASS immersive shortcut hit testing: 5 native pointer clicks, all four controls reached, no battle mutation")


# Inject GUI events at the actual button rectangle. Unlike emitting pressed,
# this exercises native hit testing, visibility and input routing.
static func _click(button: Button) -> void:
    assert(button.is_visible_in_tree() and not button.disabled)
    var viewport: Viewport=button.get_viewport()
    var point: Vector2=button.get_global_transform_with_canvas()* (button.size*0.5)
    var motion:=InputEventMouseMotion.new()
    motion.position=point
    motion.global_position=point
    viewport.push_input(motion,true)
    for pressed in [true,false]:
        var event:=InputEventMouseButton.new()
        event.button_index=MOUSE_BUTTON_LEFT
        event.pressed=pressed
        event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
        event.position=point
        event.global_position=point
        viewport.push_input(event,true)
    await button.get_tree().process_frame


# Layout callbacks run before the first native container sort, and during
# minimization/rotation. A missing allocation is not a rectangle.
static func _check_startup_geometry(main: Control) -> void:
    var occupied: Array[Rect2]=[Rect2(0,0,100,50)]
    var untouched: Array[Rect2]=occupied.duplicate()
    var denied: int=0
    for dims in [Vector2.ZERO,Vector2(1,1),Vector2(17,17),Vector2(18,18),Vector2(-20,300),Vector2(560,-1),Vector2(200,40),Vector2(40,200),Vector2(INF,300),Vector2(560,NAN)]:
        assert(not main._find_tactical_shortcut_slot(dims,Vector2(188,44),occupied).has_area())
        denied+=1
    for minimum in [Vector2.ZERO,Vector2(-1,44),Vector2(44,-1),Vector2(INF,44),Vector2(44,NAN)]:
        assert(not main._find_tactical_shortcut_slot(Vector2(560,280),minimum,occupied).has_area())
        denied+=1
    var empty_obstacles: Array[Rect2]=[]
    var exact: Rect2=main._find_tactical_shortcut_slot(Vector2(206,62),Vector2(188,44),empty_obstacles)
    assert(empty_obstacles.is_empty())
    assert(exact==Rect2(9,9,188,44))
    var recovered: Rect2=main._find_tactical_shortcut_slot(Vector2(560,280),Vector2(188,44),occupied)
    assert(recovered.has_area() and not recovered.intersects(occupied[0]))
    assert(occupied==untouched and denied==15)
    print("PASS immersive shortcut startup bounds: 15 invalid allocations denied, 2 exact recoveries, immutable obstacles")
