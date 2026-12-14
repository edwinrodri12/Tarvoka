extends SceneTree
# Exercise both safe-area owners in the same real Main scene. The opaque
# menu uses the centralized style; the command overlay uses its own style.
# No device/runtime or full game approval is implied by this native test.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Mapper = preload("res://scripts/ui/MobileSafeRect.gd")
const MenuLayout = preload("res://scripts/ui/MenuSafeLayout.gd")

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(10):
        await process_frame

func _exclusive(main: Control, expected: Control) -> void:
    for menu in main._opaque_navigation_screens():
        assert(menu.is_visible_in_tree() == (menu == expected))
    assert(main.main_layout.visible == (expected == null))

func _check_home(main: Control, safe: Rect2, viewport: Rect2, original: StyleBox, inner: MarginContainer) -> void:
    var home: Control = main.home_menu
    assert(home.get_global_rect().is_equal_approx(viewport))
    assert(MenuLayout.extent(home).is_equal_approx(safe.size))
    var style: StyleBox = home.get_theme_stylebox("panel")
    var extra := Vector4(ceilf(safe.position.x-viewport.position.x),ceilf(safe.position.y-viewport.position.y),ceilf(viewport.end.x-safe.end.x),ceilf(viewport.end.y-safe.end.y))
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        assert(is_equal_approx(style.get_margin(side),original.get_margin(side)+extra[side]),"Home applied an incorrect safe margin")
    for edge in ["margin_left","margin_top","margin_right","margin_bottom"]:
        assert(inner.get_theme_constant(edge)==13,"Home nested safe margin applied twice")
    assert(safe.grow(0.05).encloses(home._root.get_global_rect()))
    _exclusive(main,home)

func _run() -> void:
    create_timer(90.0).timeout.connect(func(): quit(1))
    if not Storage.begin("mobile_safe_menu_command_composition"):
        quit(1)
        return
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
    var inner: MarginContainer=home._root.get_parent()
    var original: StyleBox=home.get_theme_stylebox("panel")
    var command_original: StyleBox=command.get_theme_stylebox("panel")
    assert(not home.has_method("apply_safe_viewport_rect"),"Two competing HomeMenu safe-area owners")
    var baseline: Dictionary=main.board.state.duplicate(true)
    var board_rect: Rect2=main.board.get_global_rect()
    for safe in [bottom,asymmetric,bottom]:
        assert(main.apply_safe_menu_viewport_rect(safe))
        await _settle()
        _check_home(main,safe,viewport,original,inner)
        var home_style: StyleBox=home.get_theme_stylebox("panel")
        assert(main.apply_safe_menu_viewport_rect(safe))
        assert(home.get_theme_stylebox("panel")==home_style)
        main._continue_from_home()
        await _settle()
        _exclusive(main,null)
        main._open_command_menu()
        await _settle()
        assert(command.is_visible_in_tree())
        assert(command.get_global_rect().is_equal_approx(viewport))
        assert(command.apply_safe_viewport_rect(safe))
        await _settle()
        var tabs: Rect2=command.tabs.get_global_rect()
        assert(safe.grow(0.05).encloses(tabs))
        assert(command.apply_safe_viewport_rect(safe))
        await _settle()
        assert(command.tabs.get_global_rect().is_equal_approx(tabs))
        assert(home.get_theme_stylebox("panel")==home_style)
        command.command_buttons["resume"].pressed.emit()
        await _settle()
        assert(not command.visible)
        _exclusive(main,null)
        main._show_home_menu()
        await _settle()
        _check_home(main,safe,viewport,original,inner)
        assert(main.board.state==baseline)
        assert(main.board.get_global_rect().is_equal_approx(board_rect))
    main.clear_safe_menu_viewport_rect()
    command.clear_safe_viewport_rect()
    await _settle()
    assert(home.get_theme_stylebox("panel")==original)
    assert(command.get_theme_stylebox("panel")==command_original)
    assert(MenuLayout.extent(home).is_equal_approx(viewport.size))
    assert(main.board.state==baseline)
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS composed Home and Command safe areas retain separate style owners, exclusive routes and unchanged battle")
    quit(0)
