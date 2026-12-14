extends SceneTree
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")
const Overlay=preload("res://scripts/ui/OverlaySafeLayout.gd")

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Safe tactical overlays watchdog")
    quit(1)

func _settle() -> void:
    for i in range(12):
        await process_frame

func _buttons(node: Node, out: Array[Control]) -> void:
    if node is Control and not node.is_visible_in_tree():
        return
    if node is BaseButton:
        out.append(node)
    for child in node.get_children():
        if not child is Window:
            _buttons(child,out)

func _verify(panel: Control,safe: Rect2) -> void:
    assert(safe.grow(0.1).encloses(panel.get_global_rect()),"Panel outside measured safe area: "+str(panel.get_global_rect()))
    var buttons: Array[Control]=[]
    _buttons(panel,buttons)
    assert(not buttons.is_empty())
    for button in buttons:
        var rect: Rect2=button.get_global_rect()
        assert(rect.has_area(),"Zero overlay button")
        var parent: Node=button.get_parent()
        var outer: ScrollContainer=null
        while parent!=null and parent!=panel:
            if parent is ScrollContainer:
                outer=parent
            parent=parent.get_parent()
        if outer!=null:
            assert(outer.clip_contents and safe.grow(0.1).encloses(outer.get_global_rect()),"Unsafe overlay scroll")
        else:
            assert(safe.grow(0.1).encloses(rect),"Unsafe fixed overlay button "+str(button.name))
    print("SAFE_PARTIAL "+str(panel.name)+" buttons="+str(buttons.size())+" rect="+str(panel.get_global_rect()))

func _run() -> void:
    create_timer(90.0).timeout.connect(_watchdog)
    if not Storage.begin("safe_tactical_overlays"):
        quit(1)
        return
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    for screen in main._opaque_navigation_screens():
        screen.hide()
    await _settle()
    var state: Dictionary=main.board.state.duplicate(true)
    var viewport:=Rect2(0,0,1520,720)
    var bottom: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),viewport)
    var cutout: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(60,24,2190,1014),viewport)
    main._open_objectives_radar()
    await _settle()
    var radar: Control=main.objectives_panel
    var original: Rect2=radar.get_global_rect()
    for safe in [bottom,cutout]:
        assert(main.apply_safe_menu_viewport_rect(safe))
        for tab in range(3):
            radar.tabs.current_tab=tab
            await _settle()
            _verify(radar,safe)
            assert(main.main_layout.visible and main.objectives_scrim.visible)
            assert(main.board.state==state)
        var stable: Rect2=radar.get_global_rect()
        for i in range(4):
            assert(main.apply_safe_menu_viewport_rect(safe))
            radar._layout_drawer()
            await _settle()
            assert(radar.get_global_rect().is_equal_approx(stable),"Repeated radar inset accumulated")
        assert(not radar.apply_safe_viewport_rect(Rect2(0,0,100,100)))
    main.clear_safe_menu_viewport_rect()
    await _settle()
    assert(radar.get_global_rect().is_equal_approx(original))
    main._close_objectives_radar()
    assert(main.board.state==state)
    print("PASS safe radar three tabs and scrim preserve map authority and restore legacy anchors")
    # Use Main's real terminal route and authoritative terminal state.
    var terminal: Dictionary=state.duplicate(true)
    terminal["winner"]=0
    main.board.state=terminal
    main._open_results_screen()
    await _settle()
    var results: Control=main.results_panel
    assert(results.visible and main.results_scrim.visible)
    var original_results: Rect2=results.get_global_rect()
    for safe in [bottom,cutout]:
        assert(main.apply_safe_menu_viewport_rect(safe))
        await _settle()
        _verify(results,safe)
        assert(main.results_scrim.get_global_rect().is_equal_approx(viewport))
        assert(main.board.state==terminal)
        var stable: Rect2=results.get_global_rect()
        for i in range(4):
            results._reflow()
            await _settle()
            assert(results.get_global_rect().is_equal_approx(stable),"Repeated results inset accumulated")
        assert(not results.apply_safe_viewport_rect(Rect2(0,0,100,100)))
    main.clear_safe_menu_viewport_rect()
    await _settle()
    assert(results.get_global_rect().is_equal_approx(original_results))
    results.map_requested.emit()
    await _settle()
    assert(not results.visible and not main.results_scrim.visible and main.board.state==terminal)
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS safe results panel retains terminal state, full scrim, idempotent remap and original geometry")
    quit(0)
