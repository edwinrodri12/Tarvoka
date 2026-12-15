extends SceneTree
# Combined real Main route: one shared layout algorithm, distinct per-screen
# style ownership, safe dialogs and cancel-only Back. No Android device claim.
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")
const Layout=preload("res://scripts/ui/MenuSafeLayout.gd")

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Combined safe Home/Command/Back watchdog")
    quit(1)

func _settle() -> void:
    for i in range(12):
        await process_frame

func _exclusive(main: Control, expected: Control) -> void:
    for menu in main._opaque_navigation_screens():
        assert(menu.is_visible_in_tree()==(menu==expected),"Opaque menu ownership changed")
    assert(main.main_layout.visible==(expected==null))

func _check_style(screen: Control,safe: Rect2,viewport: Rect2,original: StyleBox) -> void:
    assert(screen.get_global_rect().is_equal_approx(viewport))
    assert(Layout.extent(screen).is_equal_approx(safe.size))
    var adjusted: StyleBox=screen.get_theme_stylebox("panel")
    assert(adjusted!=original)
    var extra:=Vector4(ceilf(safe.position.x-viewport.position.x),ceilf(safe.position.y-viewport.position.y),ceilf(viewport.end.x-safe.end.x),ceilf(viewport.end.y-safe.end.y))
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        assert(is_equal_approx(adjusted.get_margin(side),original.get_margin(side)+extra[side]),"Incorrect or doubled inset")

func _check_dialog(dialog: Window,safe: Rect2) -> void:
    assert(dialog.visible and dialog.is_embedded())
    var title: int=0 if dialog.borderless else maxi(0,dialog.get_theme_constant("title_height"))
    var outer:=Rect2(Vector2(dialog.position)-Vector2(8,8+title),Vector2(dialog.size)+Vector2(16,16+title))
    assert(safe.grow(0.05).encloses(outer),"Dialog outside safe bounds")

func _run() -> void:
    create_timer(90.0).timeout.connect(_watchdog)
    if not Storage.begin("mobile_safe_menu_command_composition"):
        quit(1)
        return
    root.gui_embed_subwindows=true
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var viewport:=Rect2(0,0,1520,720)
    var bottom: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),viewport)
    var asymmetric: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(60,24,2190,1014),viewport)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    main._show_home_menu()
    await _settle()
    var home: Control=main.home_menu
    var command: Control=main.command_menu
    var home_original: StyleBox=home.get_theme_stylebox("panel")
    var command_original: StyleBox=command.get_theme_stylebox("panel")
    var baseline: Dictionary=main.board.state.duplicate(true)
    var pending: Dictionary=main.board.pending_order.duplicate(true)
    var board_rect: Rect2=main.board.get_global_rect()
    assert(not home.has_method("apply_safe_viewport_rect") and not command.has_method("apply_safe_viewport_rect"),"Competing safe area owners")
    for safe in [bottom,asymmetric,bottom]:
        assert(main.apply_safe_menu_viewport_rect(safe))
        await _settle()
        _exclusive(main,home)
        _check_style(home,safe,viewport,home_original)
        assert(safe.grow(0.05).encloses(home._root.get_global_rect()))
        var home_style: StyleBox=home.get_theme_stylebox("panel")
        assert(main.apply_safe_menu_viewport_rect(safe))
        assert(home.get_theme_stylebox("panel")==home_style)
        main._continue_from_home()
        await _settle()
        _exclusive(main,null)
        main._open_command_menu()
        await _settle()
        assert(command.is_visible_in_tree() and command.z_index==main.COMMAND_CENTER_DRAW_LAYER)
        _check_style(command,safe,viewport,command_original)
        assert(safe.grow(0.05).encloses(command.tabs.get_global_rect()))
        var command_style: StyleBox=command.get_theme_stylebox("panel")
        assert(command_style!=home_style)
        assert(main.apply_safe_menu_viewport_rect(safe))
        assert(command.get_theme_stylebox("panel")==command_style)
        assert(home.get_theme_stylebox("panel")==home_style)
        # Back dismisses a real embedded command confirmation first.
        command.command_confirm_exit.popup_centered()
        await _settle()
        _check_dialog(command.command_confirm_exit,safe)
        main._route_system_back()
        await _settle()
        assert(not command.command_confirm_exit.visible and command.visible)
        main._route_system_back()
        await _settle()
        assert(not command.visible)
        _exclusive(main,null)
        main._show_home_menu()
        await _settle()
        _exclusive(main,home)
        _check_style(home,safe,viewport,home_original)
        assert(home.get_theme_stylebox("panel")==home_style)
        # Back opens then cancels Home exit, never exits or changes state.
        main._route_system_back()
        await _settle()
        _check_dialog(home._exit_dialog,safe)
        main._route_system_back()
        await _settle()
        assert(not home._exit_dialog.visible and home.visible)
        assert(main.board.state==baseline and main.board.pending_order==pending)
        assert(main.board.get_global_rect().is_equal_approx(board_rect))
    main.clear_safe_menu_viewport_rect()
    await _settle()
    assert(home.get_theme_stylebox("panel")==home_original)
    assert(command.get_theme_stylebox("panel")==command_original)
    assert(Layout.extent(home).is_equal_approx(viewport.size))
    assert(Layout.extent(command).is_equal_approx(viewport.size))
    assert(main.board.state==baseline and main.board.pending_order==pending)
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS composed Home and Command safe areas retain separate style owners, exclusive routes and unchanged battle")
    print("PASS composed command and Home dialogs consume Back before navigation across three inset transitions")
    quit(0)
