extends SceneTree
# Real Main/HUD allocations and deterministic asynchronous adapter snapshots.
# The provider is a test double, not an Android device or JNI certification.
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")
const Layout=preload("res://scripts/ui/MenuSafeLayout.gd")
const RAW_OLD="1,0,0,2280,1080,0,0,2280,1014"
const RAW_NEW="1,0,0,2160,1080,24,18,2100,1000"
const OLD:=Rect2(0,0,1520,720)
const NEW:=Rect2(0,0,1800,900)

class SnapshotProvider extends RefCounted:
    var raw := ""
    func requestSnapshot() -> String:
        return raw

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Safe viewport rebase watchdog")
    quit(1)

func _settle() -> void:
    for i in range(15):
        await process_frame

func _resize(target: Rect2) -> void:
    root.content_scale_size=Vector2i(target.size)
    root.size=Vector2i(target.size)
    await _settle()
    assert(root.get_visible_rect().is_equal_approx(target),"Unexpected headless viewport")

func _inside(control: Control,safe: Rect2) -> void:
    assert(control.is_visible_in_tree() and control.size.x>0.0 and control.size.y>0.0)
    assert(safe.grow(0.05).encloses(control.get_global_rect()),"Control escaped safe area: "+str(control.name))

func _run() -> void:
    create_timer(90.0).timeout.connect(_watchdog)
    if not Storage.begin("mobile_safe_viewport_rebase"):
        quit(1)
        return
    var old_safe: Rect2=Mapper.decode_canvas_snapshot(RAW_OLD,OLD)["logical_safe"]
    var new_safe: Rect2=Mapper.decode_canvas_snapshot(RAW_NEW,NEW)["logical_safe"]
    var provisional: Rect2=Mapper.rebase_logical(old_safe,OLD,NEW)
    assert(provisional.is_equal_approx(Rect2(0,0,1800,838.3333333)))
    assert(Mapper.rebase_logical(provisional,NEW,OLD).is_equal_approx(old_safe))
    assert(not Mapper.rebase_logical(old_safe,OLD,Rect2(0,0,720,1520)).has_area())
    assert(not Mapper.rebase_logical(Rect2(0,0,2000,900),OLD,NEW).has_area())
    assert(not Mapper.rebase_logical(old_safe,Rect2(),NEW).has_area())
    assert(Mapper.decode_canvas_snapshot(RAW_OLD,NEW).is_empty())
    assert(Mapper.decode_canvas_snapshot(RAW_NEW,OLD).is_empty())
    var origin_safe:=Rect2(20,30,140,60)
    var origin_before:=Rect2(10,20,160,80)
    var origin_after:=Rect2(100,200,320,160)
    assert(Mapper.rebase_logical(origin_safe,origin_before,origin_after).is_equal_approx(Rect2(120,220,280,120)))
    print("PASS proportional logical resize, orientation and stale surface aspect rejection")

    root.gui_embed_subwindows=true
    await _resize(OLD)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    main._show_home_menu()
    await _settle()
    var baseline: Dictionary=main.board.state.duplicate(true)
    var pending: Dictionary=main.board.pending_order.duplicate(true)
    var provider:=SnapshotProvider.new()
    main._menu_safe_plugin=provider
    provider.raw=RAW_OLD
    main._poll_menu_safe_area()
    await _settle()
    assert(main._menu_safe_viewport.is_equal_approx(old_safe))
    assert(not main._menu_safe_last_receipt.is_empty())
    await _resize(NEW)
    assert(main._menu_safe_canvas.is_equal_approx(NEW))
    assert(main._menu_safe_viewport.is_equal_approx(provisional))
    assert(Layout.extent(main.home_menu).is_equal_approx(provisional.size))
    assert(main._menu_safe_last_receipt.is_empty())
    main._emit_safe_menu_geometry(RAW_OLD,OLD)
    main._poll_menu_safe_area()
    await _settle()
    assert(main._menu_safe_viewport.is_equal_approx(provisional))
    assert(main._menu_safe_last_receipt.is_empty(),"Old geometry was reported as newly measured")
    provider.raw=RAW_NEW
    main._poll_menu_safe_area()
    await _settle()
    assert(main._menu_safe_viewport.is_equal_approx(new_safe))
    assert(Layout.extent(main.home_menu).is_equal_approx(new_safe.size))
    assert(not main._menu_safe_last_receipt.is_empty())
    _inside(main.home_menu._root,new_safe)
    main._continue_from_home()
    await _settle()
    main._open_command_menu()
    await _settle()
    assert(main.main_layout.visible and main.command_menu.visible)
    _inside(main.command_menu.tabs,new_safe)
    main._close_command_menu()
    await _settle()
    print("PASS Main menus rebase on viewport resize, ignore stale measurement and refresh Command geometry")

    await _resize(OLD)
    main._set_compact_hud(true)
    await _settle()
    var hud: Control=main.immersive_battle_hud
    hud._platform_safe_plugin=provider
    provider.raw=RAW_OLD
    hud._poll_platform_safe_rect()
    await _settle()
    assert(hud._safe_requested_viewport.is_equal_approx(old_safe))
    assert(hud._safe_requested_canvas.is_equal_approx(OLD))
    var old_signature: String=hud._last_safe_signature
    assert(not old_signature.is_empty())
    await _resize(NEW)
    assert(hud._safe_requested_canvas.is_equal_approx(NEW))
    assert(hud._safe_requested_viewport.is_equal_approx(provisional))
    assert(hud._last_safe_signature.is_empty())
    hud._emit_platform_safe_geometry(RAW_OLD,OLD,old_safe,old_signature)
    hud._poll_platform_safe_rect()
    await _settle()
    assert(hud._last_safe_geometry_receipt.is_empty())
    assert(hud._safe_requested_viewport.is_equal_approx(provisional))
    provider.raw=RAW_NEW
    hud._poll_platform_safe_rect()
    await _settle()
    assert(hud._safe_requested_viewport.is_equal_approx(new_safe))
    assert(not hud._last_safe_signature.is_empty() and not hud._last_safe_geometry_receipt.is_empty())
    _inside(hud.end_turn_button,new_safe)
    _inside(hud.menu_button,new_safe)
    assert(main.board.state==baseline and main.board.pending_order==pending)
    hud.clear_safe_viewport_rect()
    main.clear_safe_menu_viewport_rect()
    assert(not hud._safe_requested_canvas.has_area() and not main._menu_safe_canvas.has_area())
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS real HUD viewport resize recovers native measurements without changing battle or saves")
    quit(0)
