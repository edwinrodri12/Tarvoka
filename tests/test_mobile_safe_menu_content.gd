extends SceneTree
const Profile=preload("res://tests/helpers/ExternalQaProfile.gd")
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const SafeLayout=preload("res://scripts/ui/MenuSafeLayout.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Safe menu geometry watchdog")
    quit(1)

func _settle() -> void:
    for i in range(8):
        await process_frame

func _visible_buttons(node: Node, target: Array[Control]) -> void:
    if node is Control and not node.is_visible_in_tree():
        return
    if node is BaseButton:
        target.append(node)
    for child in node.get_children():
        # Native Window/Popup dialogs have a separate coordinate space.
        if not child is Window:
            _visible_buttons(child,target)

func _outer_scroll(button: Control, root_menu: Control) -> ScrollContainer:
    var parent: Node=button.get_parent()
    var scroll: ScrollContainer=null
    while parent!=null and parent!=root_menu:
        if parent is ScrollContainer:
            scroll=parent
        parent=parent.get_parent()
    return scroll

func _verify_menu(menu: Control,safe: Rect2,viewport: Rect2) -> void:
    assert(menu.get_global_rect().is_equal_approx(viewport),"Opaque menu root no longer full viewport: "+str(menu.name))
    var buttons: Array[Control]=[]
    _visible_buttons(menu,buttons)
    assert(not buttons.is_empty(),"No actual visible menu controls")
    for button in buttons:
        var bounds: Rect2=button.get_global_rect()
        assert(bounds.has_area(),"Zero control "+str(button.name))
        var scroll: ScrollContainer=_outer_scroll(button,menu)
        if scroll!=null:
            assert(scroll.clip_contents and safe.grow(0.05).encloses(scroll.get_global_rect()),"Unsafe scroll viewport "+str(menu.name))
        else:
            assert(safe.grow(0.05).encloses(bounds),"Unsafe fixed menu control "+str(menu.name)+" "+str(button.name)+" "+str(bounds))
    print("SAFE_MENU "+str(menu.name)+" controls="+str(buttons.size())+" area="+str(safe))

func _verify_exclusive(menus: Array, expected: Control) -> void:
    for menu in menus:
        assert(menu.is_visible_in_tree()==(menu==expected),
            "Unexpected opaque menu visibility: "+str(menu.name))

func _verify_no_margin_feedback(safe: Rect2, viewport: Rect2) -> void:
    # Actual Godot control deliberately receives the oversize allocations
    # observed in the failed API36 Factions route. The inset is always
    # calculated from the stable viewport, never the panel's current size.
    var panel := PanelContainer.new()
    root.add_child(panel)
    var style := StyleBoxFlat.new()
    style.set_content_margin_all(12.0)
    panel.add_theme_stylebox_override("panel",style)
    panel.position=Vector2.ZERO
    var expected: float=12.0+ceilf(viewport.end.y-safe.end.y)
    var shared: StyleBox=null
    for height in [2035.0,1624.0,1213.0,802.0,720.0,2035.0]:
        panel.size=Vector2(1520.0,height)
        assert(SafeLayout.apply(panel,safe))
        var current: StyleBox=panel.get_theme_stylebox("panel")
        assert(is_equal_approx(current.get_margin(SIDE_BOTTOM),expected),
            "Transient root size inflated safe margin: "+str(height))
        if shared!=null:
            assert(shared==current,"Transient allocation rebuilt safe style")
        shared=current
        assert(SafeLayout.extent(panel).is_equal_approx(safe.size))
    SafeLayout.clear(panel)
    assert(panel.get_theme_stylebox("panel")==style)
    panel.queue_free()
    print("PASS stable viewport margins ignore all six transient root allocations")

func _run() -> void:
    create_timer(90.0).timeout.connect(_watchdog)
    var slots := ["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg"]
    var headless := DisplayServer.get_name() == "headless"
    var isolated := Storage.begin("safe_menu_content") if headless else Profile.begin(slots)
    if not isolated:
        quit(1)
        return
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    var baseline: Dictionary=main.board.state.duplicate(true)
    var menus: Array=main._opaque_navigation_screens()
    assert(menus.size()==9) # with the Wi-Fi duel screen
    var viewport:=Rect2(0,0,1520,720)
    var safe_bottom: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),viewport)
    var safe_cutout: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(60,24,2190,1014),viewport)
    _verify_no_margin_feedback(safe_bottom,viewport)
    await _settle()
    for menu in menus:
        for other in menus:
            other.hide()
        menu.show()
        await _settle()
        var original: StyleBox=menu.get_theme_stylebox("panel")
        assert(main.apply_safe_menu_viewport_rect(safe_bottom))
        await _settle()
        _verify_menu(menu,safe_bottom,viewport)
        assert(not main.main_layout.visible)
        assert(main.apply_safe_menu_viewport_rect(safe_cutout))
        await _settle()
        _verify_menu(menu,safe_cutout,viewport)
        var applied: StyleBox=menu.get_theme_stylebox("panel")
        assert(main.apply_safe_menu_viewport_rect(safe_cutout))
        assert(menu.get_theme_stylebox("panel")==applied,"Identical sample rebuilt style")
        assert(not main.apply_safe_menu_viewport_rect(Rect2(0,0,100,100)))
        assert(menu.get_theme_stylebox("panel")==applied)
        main.clear_safe_menu_viewport_rect()
        await _settle()
        assert(menu.get_theme_stylebox("panel")==original)
        assert(SafeLayout.extent(menu).is_equal_approx(viewport.size))
        assert(main.board.state==baseline)
    print("PASS eight opaque menus retain full viewport and safe fixed/scroll control geometry at bottom and asymmetric cutouts")
    # Exercise the actual navigation path that exposed transient oversized
    # roots on Android, applying the same viewport at every transition frame.
    # The preceding direct visibility fixture deliberately left the
    # Arsenal visible. Clear those synthetic states before real navigation.
    for menu in menus:
        menu.hide()
    main._show_home_menu()
    await _settle()
    _verify_exclusive(menus,main.home_menu)
    assert(main.apply_safe_menu_viewport_rect(safe_bottom))
    main._prepare_skirmish()
    for i in range(10):
        main.apply_safe_menu_viewport_rect(safe_bottom)
        await process_frame
    _verify_exclusive(menus,main.skirmish_setup)
    _verify_menu(main.skirmish_setup,safe_bottom,viewport)
    main._open_faction_selection()
    for i in range(10):
        main.apply_safe_menu_viewport_rect(safe_bottom)
        await process_frame
    _verify_exclusive(menus,main.faction_selector)
    _verify_menu(main.faction_selector,safe_bottom,viewport)
    main._cancel_faction_selection()
    for i in range(10):
        main.apply_safe_menu_viewport_rect(safe_bottom)
        await process_frame
    _verify_exclusive(menus,main.skirmish_setup)
    _verify_menu(main.skirmish_setup,safe_bottom,viewport)
    main._back_from_skirmish()
    await _settle()
    _verify_exclusive(menus,main.home_menu)
    _verify_menu(main.home_menu,safe_bottom,viewport)
    assert(main.board.state==baseline)
    print("PASS actual Home Skirmish Factions transition retains stable safe viewport")
    main.home_menu.primary_buttons["Academia"].pressed.emit()
    await _settle()
    var academy: Control=main.home_settings_menu
    _verify_exclusive(menus,academy)
    assert(academy.category_index==2 and is_instance_valid(academy.practice.board))
    academy.practice.coordinate_toggle.button_pressed=true
    await _settle()
    _verify_menu(academy,safe_bottom,viewport)
    assert(academy.controls_scroll.get_global_rect().grow(1.0).encloses(academy.practice.board.get_global_rect()),"Academy board clipped in normal safe viewport")
    assert(main.apply_safe_menu_viewport_rect(safe_cutout))
    await _settle()
    _verify_menu(academy,safe_cutout,viewport)
    assert(academy.controls_scroll.get_global_rect().grow(1.0).encloses(academy.practice.board.get_global_rect()),"Academy board clipped at asymmetric cutout")
    if not headless and OS.has_environment("TARVOKA_ACADEMY_CAPTURE"):
        await RenderingServer.frame_post_draw
        assert(root.get_texture().get_image().save_png(OS.get_environment("TARVOKA_ACADEMY_CAPTURE")) == OK)
    main._route_system_back()
    await _settle()
    _verify_exclusive(menus,main.home_menu)
    assert(academy.practice.board==null and main.board.state==baseline)
    print("PASS direct academy navigation, coordinate controls and safe map geometry")
    print("PASS real safe menu transitions retain exactly one opaque screen")
    main.clear_safe_menu_viewport_rect()
    for menu in menus:
        menu.hide()
    await _settle()
    assert(main.main_layout.visible and main.board.state==baseline)
    main.queue_free()
    await _settle()
    assert(Storage.finish(slots) if headless else Profile.finish())
    print("PASS safe menu geometry is idempotent, rejects invalid bounds, restores styles and leaves battle authority unchanged")
    quit(0)
