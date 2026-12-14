extends SceneTree
# Normal desktop/stock-template path: the experimental JNI singleton is absent.
# No synthetic Android measurement should be created by a poll.
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const Layout=preload("res://scripts/ui/MenuSafeLayout.gd")

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(12):
        await process_frame

func _run() -> void:
    create_timer(90.0).timeout.connect(func(): quit(1))
    if not Storage.begin("safe_no_adapter"):
        quit(1)
        return
    assert(not Engine.has_singleton("TarvokaSafeInsets"))
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    main._show_home_menu()
    await _settle()
    var state: Dictionary=main.board.state.duplicate(true)
    var pending: Dictionary=main.board.pending_order.duplicate(true)
    var home: Control=main.home_menu
    var original: StyleBox=home.get_theme_stylebox("panel")
    for i in range(6):
        main._poll_menu_safe_area()
        await process_frame
    assert(not main._menu_safe_viewport.has_area())
    assert(not home.has_meta(Layout.SAFE_EXTENT))
    assert(home.get_theme_stylebox("panel")==original)
    assert(Layout.extent(home).is_equal_approx(root.get_visible_rect().size))
    main._continue_from_home()
    main._set_compact_hud(true)
    await _settle()
    var hud: Control=main.immersive_battle_hud
    var original_rect: Rect2=hud.get_global_rect()
    for i in range(6):
        hud._poll_platform_safe_rect()
        await process_frame
    assert(not hud._safe_requested_viewport.has_area())
    assert(hud._last_safe_signature.is_empty())
    assert(hud.get_global_rect().is_equal_approx(original_rect))
    main._open_command_menu()
    await _settle()
    var command: Control=main.command_menu
    var command_style: StyleBox=command.get_theme_stylebox("panel")
    main._poll_menu_safe_area()
    await _settle()
    assert(command.visible and main.main_layout.visible)
    assert(not command.has_meta(Layout.SAFE_EXTENT))
    assert(command.get_theme_stylebox("panel")==command_style)
    main._route_system_back()
    await _settle()
    assert(not command.visible and main.main_layout.visible)
    assert(main.board.state==state and main.board.pending_order==pending)
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS absent native adapter preserves original Home Command and HUD geometry, Back and battle authority")
    quit(0)
