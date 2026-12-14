extends SceneTree
# Verify actual scroll reachability, not just containment of the outer tab.
# No battle order, save, load, or campaign action is dispatched by this test.
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")
const Layout=preload("res://scripts/ui/MenuSafeLayout.gd")

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(8):
        await process_frame

func _reach(button: Button,menu: Control,scroll: ScrollContainer,safe: Rect2) -> void:
    assert(button.is_visible_in_tree())
    assert(button.size.y>=44.0,"Undersized command target: "+button.text)
    scroll.ensure_control_visible(button)
    await _settle()
    var geometry: Dictionary=Layout.target_geometry(button,menu)
    assert(not geometry.is_empty() and geometry["scroll"],"Missing scroll ancestry: "+button.text)
    var bounds: Rect2=button.get_global_rect()
    var clip_values: Array=geometry["clip"]
    var clip:=Rect2(float(clip_values[0]),float(clip_values[1]),float(clip_values[2]),float(clip_values[3]))
    assert(safe.grow(0.05).encloses(bounds),"Button outside measured safe area: "+button.text)
    assert(clip.grow(0.05).encloses(bounds),"Button cannot be fully revealed by scroll: "+button.text)
    assert(scroll.get_global_rect().grow(0.05).encloses(bounds))
    print("REACHABLE ",button.text," rect=",bounds," scroll=",scroll.scroll_vertical)

func _run() -> void:
    create_timer(90.0).timeout.connect(func(): quit(1))
    if not Storage.begin("safe_command_scroll_m06"):
        quit(1)
        return
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var viewport:=Rect2(0,0,1520,720)
    var surface:=Rect2(0,0,2280,1080)
    var bottom: Rect2=Mapper.project(surface,Rect2(0,0,2280,1014),viewport)
    var cutout: Rect2=Mapper.project(surface,Rect2(60,24,2190,1014),viewport)
    # Synthetic narrow-height stress case, not a measured Android device.
    var compact: Rect2=Mapper.project(surface,Rect2(60,24,2190,810),viewport)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    for screen in main._opaque_navigation_screens():
        screen.hide()
    await _settle()
    var state: Dictionary=main.board.state.duplicate(true)
    var pending: Dictionary=main.board.pending_order.duplicate(true)
    var board_rect: Rect2=main.board.get_global_rect()
    var menu: Control=main.command_menu
    var original: StyleBox=menu.get_theme_stylebox("panel")
    main._open_command_menu()
    await _settle()
    menu.tabs.current_tab=0
    await _settle()
    var scroll: ScrollContainer=menu.tabs.get_current_tab_control()
    var legacy: Rect2=scroll.get_global_rect()
    var seen:=0
    for safe in [bottom,cutout,compact,bottom]:
        assert(main.apply_safe_menu_viewport_rect(safe))
        await _settle()
        assert(menu.get_global_rect().is_equal_approx(viewport))
        assert(safe.grow(0.05).encloses(scroll.get_global_rect()))
        assert(scroll.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED)
        assert(menu.command_compact==(safe.size.x>safe.size.y and safe.size.y<=560.0))
        scroll.scroll_vertical=0
        await _settle()
        for key in ["resume","objectives","units","save","settings","surrender","exit"]:
            var button: Button=menu.command_buttons[key]
            assert(button.disabled==(key=="surrender"))
            await _reach(button,menu,scroll,safe)
            seen+=1
        await _reach(menu.command_more_button,menu,scroll,safe)
        seen+=1
        assert(not menu.command_extras.visible)
        menu.command_more_button.pressed.emit()
        await _settle()
        assert(menu.command_extras.visible and menu.command_extras.get_child_count()==3)
        for child in menu.command_extras.get_children():
            assert(child is Button and not child.disabled)
            await _reach(child,menu,scroll,safe)
            seen+=1
        await _reach(menu.command_more_button,menu,scroll,safe)
        menu.command_more_button.pressed.emit()
        await _settle()
        assert(not menu.command_extras.visible)
        assert(main.board.state==state and main.board.pending_order==pending)
        assert(main.board.get_global_rect().is_equal_approx(board_rect))
    assert(seen==44)
    main.clear_safe_menu_viewport_rect()
    await _settle()
    assert(menu.get_theme_stylebox("panel")==original)
    assert(scroll.get_global_rect().is_equal_approx(legacy))
    main._close_command_menu()
    await _settle()
    assert(not menu.visible and main.main_layout.visible)
    assert(main.board.state==state and main.board.pending_order==pending)
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS 44 command target observations across four safe samples; expanded operations fully scroll-reachable, no authority change")
    quit(0)
