extends SceneTree
# Cross-surface test of cached safe bounds and modal Back consumption.
# This is a native Godot allocation test, not Android touch evidence.
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")
const Layout=preload("res://scripts/ui/MenuSafeLayout.gd")

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(12):
        await process_frame

func _exclusive(main: Control, expected: Control) -> void:
    for menu in main._opaque_navigation_screens():
        assert(menu.is_visible_in_tree()==(menu==expected))
    assert(main.main_layout.visible==(expected==null))

func _style(screen: Control, safe: Rect2, viewport: Rect2, original: StyleBox) -> void:
    assert(screen.get_global_rect().is_equal_approx(viewport))
    assert(Layout.extent(screen).is_equal_approx(safe.size),"Cached safe extent was not transferred")
    var extra:=Vector4(ceilf(safe.position.x-viewport.position.x),ceilf(safe.position.y-viewport.position.y),ceilf(viewport.end.x-safe.end.x),ceilf(viewport.end.y-safe.end.y))
    var style: StyleBox=screen.get_theme_stylebox("panel")
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        assert(is_equal_approx(style.get_margin(side),original.get_margin(side)+extra[side]),"Duplicated or stale safe margin")

func _dialog(dialog: ConfirmationDialog,safe: Rect2) -> void:
    assert(dialog.visible and dialog.is_embedded())
    var title: int=0 if dialog.borderless else maxi(0,dialog.get_theme_constant("title_height"))
    var outer:=Rect2(Vector2(dialog.position)-Vector2(8,8+title),Vector2(dialog.size)+Vector2(16,16+title))
    assert(safe.grow(0.05).encloses(outer),"Cached safe viewport did not reach dialog")
    assert(dialog.get_cancel_button().is_visible_in_tree())

func _run() -> void:
    create_timer(90.0).timeout.connect(func(): quit(1))
    if not Storage.begin("safe_ui_cached_transitions"):
        quit(1)
        return
    root.gui_embed_subwindows=true
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var viewport:=Rect2(0,0,1520,720)
    var bottom: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),viewport)
    var cutout: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(60,24,2190,1014),viewport)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    main._show_home_menu()
    await _settle()
    var home: Control=main.home_menu
    var command: Control=main.command_menu
    var home_base: StyleBox=home.get_theme_stylebox("panel")
    var command_base: StyleBox=command.get_theme_stylebox("panel")
    var state: Dictionary=main.board.state.duplicate(true)
    var pending: Dictionary=main.board.pending_order.duplicate(true)
    var board_rect: Rect2=main.board.get_global_rect()
    var inner: MarginContainer=home._root.get_parent()
    for safe in [bottom,cutout,bottom]:
        # Only one explicit sample per iteration, while Home is visible.
        # No manual apply during subsequent route or modal transitions.
        assert(main.apply_safe_menu_viewport_rect(safe))
        await _settle()
        _exclusive(main,home)
        _style(home,safe,viewport,home_base)
        for edge in ["margin_left","margin_top","margin_right","margin_bottom"]:
            assert(inner.get_theme_constant(edge)==13)
        main._continue_from_home()
        await _settle()
        _exclusive(main,null)
        main._open_command_menu()
        await _settle()
        assert(command.visible and main.main_layout.visible)
        _style(command,safe,viewport,command_base)
        assert(safe.grow(0.05).encloses(command.tabs.get_global_rect()))
        command.tabs.current_tab=0
        await _settle()
        command.command_buttons["exit"].pressed.emit()
        await _settle()
        var confirm: ConfirmationDialog=command.command_confirm_exit
        _dialog(confirm,safe)
        assert(not command._exit_quote.is_empty())
        main._route_system_back()
        await _settle()
        assert(not confirm.visible and command.visible and command._exit_quote.is_empty())
        # Stale confirmation must not reopen Home or discard battle.
        confirm.confirmed.emit()
        await _settle()
        assert(command.visible and not home.visible)
        main._route_system_back()
        await _settle()
        assert(not command.visible)
        _exclusive(main,null)
        main._show_home_menu()
        await _settle()
        _exclusive(main,home)
        _style(home,safe,viewport,home_base)
        home.request_system_back()
        await _settle()
        _dialog(home._exit_dialog,safe)
        main._route_system_back()
        await _settle()
        assert(not home._exit_dialog.visible and home.visible)
        assert(main.board.state==state and main.board.pending_order==pending)
        assert(main.board.get_global_rect().is_equal_approx(board_rect))
    main.clear_safe_menu_viewport_rect()
    await _settle()
    assert(home.get_theme_stylebox("panel")==home_base)
    assert(command.get_theme_stylebox("panel")==command_base)
    assert(Layout.extent(home).is_equal_approx(viewport.size))
    assert(Layout.extent(command).is_equal_approx(viewport.size))
    assert(main.board.state==state and main.board.pending_order==pending)
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS cached safe bounds transfer across Home Command and both exit dialogs; Back cancels stale consent and preserves battle")
    quit(0)
