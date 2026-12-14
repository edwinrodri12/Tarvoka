extends SceneTree

# Real Godot allocated geometry on the exact Main scene. This is not a
# simulated Android screenshot or a device-runtime certificate.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Mapper = preload("res://scripts/ui/MobileSafeRect.gd")

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(8):
        await process_frame

func _inside(control: Control, safe: Rect2) -> void:
    assert(control.is_visible_in_tree())
    assert(control.size.x > 0 and control.size.y > 0)
    assert(safe.grow(0.01).encloses(control.get_global_rect()),str(control.name)+": "+str(control.get_global_rect())+" outside "+str(safe))

func _check(command: Control, safe: Rect2) -> void:
    var column: Control = command.tabs.get_parent()
    _inside(column,safe)
    _inside(command.tabs,safe)
    _inside(column.get_child(0),safe)
    _inside(column.get_child(0).get_child(1),safe)
    for tab in range(command.tabs.get_tab_count()):
        command.tabs.current_tab = tab
        await _settle()
        var scroll: ScrollContainer = command.tabs.get_current_tab_control()
        _inside(scroll,safe)
        assert(scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
    command.tabs.current_tab = 0
    await _settle()
    var scroll: ScrollContainer = command.tabs.get_current_tab_control()
    scroll.scroll_vertical = 0
    await _settle()
    for key in ["resume","save"]:
        var control: Button = command.command_buttons[key]
        _inside(control,safe)
        assert(control.size.y >= 44)
    assert(command.command_buttons["surrender"].disabled)
    # The last row of expanded operations must be reachable above the bar.
    if not command.command_extras.visible:
        command.command_more_button.pressed.emit()
    await _settle()
    var vbar: VScrollBar = scroll.get_v_scroll_bar()
    scroll.scroll_vertical = int(ceil(maxf(0.0,vbar.max_value-vbar.page)))
    await _settle()
    var last: Control = command.command_extras.get_child(command.command_extras.get_child_count()-1)
    _inside(last,safe)
    assert(scroll.get_global_rect().grow(0.01).encloses(last.get_global_rect()),"Last expanded operation not scroll-reachable")
    command.command_more_button.pressed.emit()
    scroll.scroll_vertical=0
    await _settle()

func _run() -> void:
    create_timer(85.0).timeout.connect(func(): quit(1))
    if not Storage.begin("mobile_safe_command_layout"):
        quit(1)
        return
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var logical := Rect2(0,0,1520,720)
    var safe: Rect2 = Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),logical)
    var asym: Rect2 = Mapper.project(Rect2(0,0,2280,1080),Rect2(90,24,2130,990),logical)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    var before: Dictionary=main.board.state.duplicate(true)
    var board_rect: Rect2=main.board.get_global_rect()
    main._open_command_menu()
    await _settle()
    var command: Control=main.command_menu
    command.tabs.current_tab=0
    await _settle()
    var column: Control=command.tabs.get_parent()
    var old_column: Rect2=column.get_global_rect()
    var old_tabs: Rect2=command.tabs.get_global_rect()
    var old_root: Rect2=command.get_global_rect()
    assert(command.is_visible_in_tree())
    assert(old_root.is_equal_approx(logical))
    assert(old_tabs.end.y > safe.end.y,"Baseline command viewport does not show the expected unsafe edge")
    print("COMMAND_BASELINE root=",old_root," tabs=",old_tabs," safe=",safe)
    if not command.has_method("apply_safe_viewport_rect"):
        main.queue_free()
        await _settle()
        assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
        print("PASS exact legacy command tab viewport extends below measured safe rectangle")
        quit(0)
        return
    assert(command.apply_safe_viewport_rect(safe))
    await _settle()
    await _check(command,safe)
    assert(command.get_global_rect().is_equal_approx(old_root))
    var retained: Rect2=command.tabs.get_global_rect()
    assert(command.apply_safe_viewport_rect(safe))
    await _settle()
    assert(command.tabs.get_global_rect().is_equal_approx(retained))
    assert(not command.apply_safe_viewport_rect(Rect2()))
    assert(not command.apply_safe_viewport_rect(Rect2(0,0,5,5)))
    await _settle()
    assert(command.tabs.get_global_rect().is_equal_approx(retained))
    print("COMMAND_SAFE root=",command.get_global_rect()," tabs=",retained," safe=",safe)
    assert(command.apply_safe_viewport_rect(asym))
    await _settle()
    await _check(command,asym)
    var fitted: Rect2=Mapper.project(Rect2(0,0,2280,1014),Rect2(0,0,2280,1014),logical)
    assert(command.apply_safe_viewport_rect(fitted))
    await _settle()
    assert(column.get_global_rect().is_equal_approx(old_column))
    assert(command.tabs.get_global_rect().is_equal_approx(old_tabs))
    assert(command.apply_safe_viewport_rect(safe))
    await _settle()
    command.clear_safe_viewport_rect()
    await _settle()
    assert(command.tabs.get_global_rect().is_equal_approx(old_tabs))
    assert(command.apply_safe_viewport_rect(safe))
    await _settle()
    command.command_buttons["resume"].pressed.emit()
    await _settle()
    assert(not command.visible)
    assert(main.board.state==before)
    assert(main.board.get_global_rect().is_equal_approx(board_rect))
    main._open_command_menu()
    await _settle()
    await _check(command,safe)
    assert(main.board.state==before)
    assert(main.board.get_global_rect().is_equal_approx(board_rect))
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS command safe content and all four tab viewports; expanded last action reachable")
    print("PASS command safe layout reversible and no double inset; existing resume route preserves board")
    quit(0)
