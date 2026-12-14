extends SceneTree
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

func _run() -> void:
    create_timer(90.0).timeout.connect(_watchdog)
    if not Storage.begin("safe_menu_content"):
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
    assert(menus.size()==8)
    var viewport:=Rect2(0,0,1520,720)
    var safe_bottom: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),viewport)
    var safe_cutout: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(60,24,2190,1014),viewport)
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
    for menu in menus:
        menu.hide()
    await _settle()
    assert(main.main_layout.visible and main.board.state==baseline)
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS safe menu geometry is idempotent, rejects invalid bounds, restores styles and leaves battle authority unchanged")
    quit(0)
