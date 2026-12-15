extends SceneTree
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const External=preload("res://tests/helpers/ExternalQaProfile.gd")
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const SLOTS=["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg",Prefs.PATH,Prefs.LEGACY_AUDIO,Prefs.LEGACY_SFX]
const SafeLayout=preload("res://scripts/ui/MenuSafeLayout.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Safe command geometry watchdog")
    quit(1)

func _settle() -> void:
    for i in range(12):
        await process_frame

func _visible_buttons(node: Node, target: Array[Control]) -> void:
    if node is Control and not node.is_visible_in_tree():
        return
    if node is BaseButton:
        target.append(node)
    for child in node.get_children():
        if not child is Window:
            _visible_buttons(child,target)

func _verify(menu: Control,safe: Rect2,viewport: Rect2) -> void:
    assert(menu.get_global_rect().is_equal_approx(viewport),"Command center no longer full viewport")
    assert(safe.grow(0.05).encloses(menu.tabs.get_global_rect()),"Tabs outside safe viewport")
    var buttons: Array[Control]=[]
    _visible_buttons(menu,buttons)
    assert(not buttons.is_empty())
    for button in buttons:
        var bounds: Rect2=button.get_global_rect()
        assert(bounds.has_area(),"Empty command control")
        var parent: Node=button.get_parent()
        var outer: ScrollContainer=null
        while parent!=null and parent!=menu:
            if parent is ScrollContainer:
                outer=parent
            parent=parent.get_parent()
        if outer!=null:
            assert(outer.clip_contents and safe.grow(0.05).encloses(outer.get_global_rect()),"Unsafe command scroll "+str(outer.name))
        else:
            assert(safe.grow(0.05).encloses(bounds),"Unsafe command button "+str(button.name)+" "+str(bounds))
    print("SAFE_COMMAND tab="+str(menu.tabs.current_tab)+" buttons="+str(buttons.size())+" viewport="+str(safe))

func _run() -> void:
    create_timer(90.0).timeout.connect(_watchdog)
    var external: bool=not OS.get_environment("TARVOKA_QA_PROFILE").is_empty()
    var isolated: bool=External.begin(SLOTS) if external else Storage.begin("safe_command_content")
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
    for screen in main._opaque_navigation_screens():
        screen.hide()
    await _settle()
    var state: Dictionary=main.board.state.duplicate(true)
    var pending: Dictionary=main.board.pending_order.duplicate(true)
    var menu: Control=main.command_menu
    var original: StyleBox=menu.get_theme_stylebox("panel")
    var viewport:=Rect2(0,0,1520,720)
    var bottom: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),viewport)
    var cutout: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(60,24,2190,1014),viewport)
    main._open_command_menu()
    await _settle()
    assert(main.apply_safe_menu_viewport_rect(bottom))
    await _settle()
    var bottom_snapshot := "1,0,0,2280,1080,0,0,2280,1014"
    var cutout_snapshot := "1,0,0,2280,1080,60,24,2250,1038"
    for safe in [bottom,cutout]:
        assert(main.apply_safe_menu_viewport_rect(safe))
        var raw: String = bottom_snapshot if safe==bottom else cutout_snapshot
        var stale: String = cutout_snapshot if safe==bottom else bottom_snapshot
        for tab in range(4):
            menu.tabs.current_tab=tab
            await _settle()
            _verify(menu,safe,viewport)
            var receipt: Dictionary = main._safe_command_geometry(raw,viewport)
            assert(receipt.get("screen")=="command" and receipt.get("tab")==tab)
            assert(receipt["snapshot"]==raw and receipt["safe"]==SafeLayout.rect_array(safe))
            assert(receipt["root"]==SafeLayout.rect_array(menu.get_global_rect()))
            assert(receipt["tabs"]==SafeLayout.rect_array(menu.tabs.get_global_rect()))
            assert(main._safe_command_geometry(stale,viewport).is_empty())
            assert(main._safe_command_geometry(raw,Rect2(0,0,1000,720)).is_empty())
            if tab==0:
                for key in ["save","resume"]:
                    assert(receipt["controls"].has(key))
                    assert(receipt["controls"][key]==SafeLayout.target_geometry(menu.command_buttons[key],menu))
            assert(main.main_layout.visible and menu.z_index==main.COMMAND_CENTER_DRAW_LAYER)
            assert(main.board.state==state and main.board.pending_order==pending)
    print("PASS safe command center four live tabs fit bottom and asymmetric cutout without changing battle or pending authority")
    var applied: StyleBox=menu.get_theme_stylebox("panel")
    menu.tabs.current_tab=0
    await _settle()
    # Simulate the native callback with its accepted raw sample.
    main._menu_safe_native_raw=cutout_snapshot
    main._emit_safe_menu_geometry(cutout_snapshot,viewport)
    assert(main._menu_safe_command_receipt_live)
    menu.command_confirm_exit.show()
    await _settle()
    assert(not main._menu_safe_command_receipt_live)
    assert(main._safe_command_geometry(cutout_snapshot,viewport).is_empty())
    main._emit_safe_menu_geometry(cutout_snapshot,viewport)
    assert(not main._menu_safe_command_receipt_live)
    menu.command_confirm_exit.hide()
    await _settle()
    main._emit_safe_menu_geometry(cutout_snapshot,viewport)
    assert(main._menu_safe_command_receipt_live)
    # Losing application focus retires geometry even if the viewport and
    # menu remain unchanged. A queued callback cannot revive it.
    main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    assert(not main._menu_safe_command_receipt_live and main._menu_safe_native_raw.is_empty())
    assert(main._safe_command_geometry(cutout_snapshot,viewport).is_empty())
    main._emit_safe_menu_geometry(cutout_snapshot,viewport)
    assert(not main._menu_safe_command_receipt_live)
    main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    main._emit_safe_menu_geometry(cutout_snapshot,viewport)
    assert(not main._menu_safe_command_receipt_live)
    main._menu_safe_native_raw=cutout_snapshot
    main._emit_safe_menu_geometry(cutout_snapshot,viewport)
    assert(main._menu_safe_command_receipt_live)
    main._menu_safe_native_raw=""
    main._invalidate_safe_command_receipt()
    main._emit_safe_menu_geometry(cutout_snapshot,viewport)
    assert(not main._menu_safe_command_receipt_live)
    assert(main.board.state==state and main.board.pending_order==pending)
    main._menu_safe_last_receipt="previous open"
    main._close_command_menu()
    await _settle()
    assert(not menu.visible and main.main_layout.visible)
    assert(main._menu_safe_last_receipt.is_empty())
    assert(main._safe_command_geometry(cutout_snapshot,viewport).is_empty())
    main._menu_safe_last_receipt="stale cached evidence"
    main._open_command_menu()
    await _settle()
    assert(main._menu_safe_last_receipt.is_empty())
    assert(menu.get_theme_stylebox("panel")==applied)
    _verify(menu,cutout,viewport)
    main.clear_safe_menu_viewport_rect()
    await _settle()
    assert(menu.get_theme_stylebox("panel")==original)
    assert(SafeLayout.extent(menu).is_equal_approx(viewport.size))
    main._close_command_menu()
    assert(main.board.state==state and main.board.pending_order==pending)
    main.queue_free()
    await _settle()
    assert(External.finish() if external else Storage.finish(SLOTS))
    print("PASS safe command reopen and clear restore original style and preserve live board authority")
    quit(0)
