extends SceneTree
# Real allocated menu controls; no simulated Android UI or game input.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Mapper = preload("res://scripts/ui/MobileSafeRect.gd")
const Home = preload("res://scripts/ui/HomeMenu.gd")

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(6):
        await process_frame

func _inside(control: Control, safe: Rect2) -> void:
    assert(control.is_visible_in_tree())
    assert(control.size.x > 0 and control.size.y > 0)
    assert(safe.grow(0.01).encloses(control.get_global_rect()),str(control.name)+": "+str(control.get_global_rect())+" outside "+str(safe))

func _check_home(home: Control, safe: Rect2) -> void:
    _inside(home._root,safe)
    _inside(home.faction_showcase,safe)
    _inside(home.hero,safe)
    _inside(home.home_scroll,safe)
    _inside(home.primary_buttons["Continuar"],safe)
    assert(home.primary_buttons["Continuar"].size.y >= 44)
    assert(home.showcase_emblems.size() == 8)
    for emblem in home.showcase_emblems:
        _inside(emblem,safe)
        assert(emblem.texture != null)
    for button in home._all_menu_buttons:
        assert(button.size.y >= 44)
    assert(home.primary_buttons["Online"].disabled)
    assert(not home.faction_showcase.get_global_rect().intersects(home.content_rail.get_global_rect()))

func _run() -> void:
    create_timer(75.0).timeout.connect(func(): quit(1))
    if not Storage.begin("mobile_safe_home_layout"):
        quit(1)
        return
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var logical := Rect2(0,0,1520,720)
    var safe: Rect2 = Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),logical)
    var asymmetric: Rect2 = Mapper.project(Rect2(0,0,2280,1080),Rect2(90,24,2130,990),logical)
    var host := Control.new()
    host.size=logical.size
    root.add_child(host)
    var home: Control = Home.new()
    host.add_child(home)
    home.show()
    await _settle()
    var old_footer: Rect2 = home.faction_showcase.get_global_rect()
    var old_root: Rect2 = home._root.get_global_rect()
    var old_continue: Rect2 = home.primary_buttons["Continuar"].get_global_rect()
    assert(old_footer.end.y > safe.end.y,"Legacy footer must expose the known overlap")
    assert(home.apply_safe_viewport_rect(safe))
    await _settle()
    _check_home(home,safe)
    assert(home.get_global_rect().is_equal_approx(logical))
    assert(home._safe_area.get_theme_constant("margin_bottom")==63)
    var retained: Rect2 = home._root.get_global_rect()
    assert(home.apply_safe_viewport_rect(safe))
    await _settle()
    assert(home._root.get_global_rect().is_equal_approx(retained))
    assert(not home.apply_safe_viewport_rect(Rect2()))
    assert(not home.apply_safe_viewport_rect(Rect2(0,0,100,100)))
    await _settle()
    assert(home._root.get_global_rect().is_equal_approx(retained))
    assert(home.apply_safe_viewport_rect(asymmetric))
    await _settle()
    _check_home(home,asymmetric)
    # Already fitted physical surface: same native mapping, no extra padding.
    var fitted: Rect2=Mapper.project(Rect2(0,0,2280,1014),Rect2(0,0,2280,1014),logical)
    assert(home.apply_safe_viewport_rect(fitted))
    await _settle()
    assert(home._root.get_global_rect().is_equal_approx(old_root))
    assert(home.faction_showcase.get_global_rect().is_equal_approx(old_footer))
    assert(home.primary_buttons["Continuar"].get_global_rect().is_equal_approx(old_continue))
    assert(home.apply_safe_viewport_rect(safe))
    await _settle()
    home.clear_safe_viewport_rect()
    await _settle()
    assert(home._root.get_global_rect().is_equal_approx(old_root))
    assert(home.faction_showcase.get_global_rect().is_equal_approx(old_footer))
    host.queue_free()
    await _settle()
    print("PASS home safe margins: eight emblems, Continue, asymmetric cutout, exact reversible layout and no double inset")

    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main._show_home_menu()
    await _settle()
    var actual: Control=main.home_menu
    var state: Dictionary=main.board.state.duplicate(true)
    var board_before: Rect2=main.board.get_global_rect()
    assert(actual.apply_safe_viewport_rect(safe))
    await _settle()
    _check_home(actual,safe)
    assert(main.board.state==state)
    assert(main.board.get_global_rect().is_equal_approx(board_before))
    # Existing navigation route: no new signal, no replacement battle.
    actual.primary_buttons["Continuar"].pressed.emit()
    await _settle()
    assert(not actual.visible)
    assert(main.board.state==state)
    main._show_home_menu()
    await _settle()
    _check_home(actual,safe)
    assert(main.board.state==state)
    actual.clear_safe_viewport_rect()
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS Main home safe layout preserves viewport, board, navigation and battle state")
    quit(0)
