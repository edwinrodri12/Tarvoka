extends SceneTree
const Storage=preload("res://tests/qa_isolated_user_data.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")
const Dialogs=preload("res://scripts/ui/EmbeddedDialogSafeLayout.gd")

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Safe embedded dialog watchdog")
    quit(1)

func _settle() -> void:
    for i in range(12):
        await process_frame

func _verify(dialog: Window,safe: Rect2) -> void:
    assert(dialog.visible and dialog.is_embedded())
    var title: int=0 if dialog.borderless else maxi(0,dialog.get_theme_constant("title_height"))
    var outer:=Rect2(Vector2(dialog.position)-Vector2(8,8+title),Vector2(dialog.size)+Vector2(16,16+title))
    assert(safe.grow(0.01).encloses(outer),"Dialog including title allowance outside safe viewport: "+str(outer))
    var minimum: Vector2=dialog.get_contents_minimum_size()
    assert(Vector2(dialog.size).x>=minimum.x and Vector2(dialog.size).y>=minimum.y)
    if dialog is AcceptDialog:
        var ok: Button=dialog.get_ok_button()
        assert(ok.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dialog.size)).grow(0.1).encloses(ok.get_global_rect()))
    if dialog is ConfirmationDialog:
        var cancel: Button=dialog.get_cancel_button()
        assert(cancel.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dialog.size)).grow(0.1).encloses(cancel.get_global_rect()))

func _run() -> void:
    create_timer(90.0).timeout.connect(_watchdog)
    if not Storage.begin("safe_embedded_dialogs"):
        quit(1)
        return
    root.gui_embed_subwindows=true
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var viewport:=Rect2(0,0,1520,720)
    var bottom: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),viewport)
    var cutout: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(60,24,2190,1014),viewport)
    assert(Dialogs.fit(cutout,Vector2i(1292,612),Vector2i(300,390),36).has_area())
    assert(not Dialogs.fit(cutout,Vector2i(1400,700),Vector2i(1400,700),36).has_area())
    assert(not Dialogs.fit(Rect2(0,0,100,100),Vector2i(300,300),Vector2i(200,200),36).has_area())
    assert(not Dialogs.fit(bottom,Vector2i(300,300),Vector2i(200,200),-1).has_area())
    print("PASS embedded dialog fitting reserves title and border, shrinks only above minimum and rejects impossible bounds")
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    for screen in main._opaque_navigation_screens():
        screen.hide()
    await _settle()
    var state: Dictionary=main.board.state.duplicate(true)
    main._open_command_menu()
    await _settle()
    var seen:=0
    for dialog in main._safe_dialogs():
        if dialog==main.home_menu._exit_dialog:
            continue
        assert(is_instance_valid(dialog))
        if dialog==main.faction_gallery:
            dialog.popup_centered_ratio(0.85)
        else:
            dialog.popup_centered()
        await _settle()
        assert(dialog.visible and dialog.is_embedded())
        var original:=Rect2i(dialog.position,dialog.size)
        for safe in [bottom,cutout]:
            assert(Dialogs.apply(dialog,safe))
            await _settle()
            _verify(dialog,safe)
            var stable:=Rect2i(dialog.position,dialog.size)
            assert(Dialogs.apply(dialog,safe) and Rect2i(dialog.position,dialog.size)==stable)
            assert(not Dialogs.apply(dialog,Rect2(0,0,100,100)))
            assert(Rect2i(dialog.position,dialog.size)==stable)
        Dialogs.clear(dialog)
        await _settle()
        assert(Rect2i(dialog.position,dialog.size)==original)
        if dialog is ConfirmationDialog:
            dialog.get_cancel_button().pressed.emit()
        else:
            dialog.get_ok_button().pressed.emit()
        await _settle()
        assert(not dialog.visible and main.board.state==state)
        seen+=1
    assert(seen==4)
    print("PASS four actual embedded dialogs fit measured regions, retain minimum controls and restore on cancellation")
    main._close_command_menu()
    main._show_home_menu()
    main.home_menu.request_system_back()
    await _settle()
    var home_exit: Window=main.home_menu._exit_dialog
    assert(home_exit.visible)
    assert(Dialogs.apply(home_exit,cutout))
    await _settle()
    _verify(home_exit,cutout)
    main._route_system_back()
    await _settle()
    assert(not home_exit.visible and main.home_menu.visible and main.board.state==state)
    print("PASS fifth embedded Home exit dialog fits safe area and system Back cancels without quitting")
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    print("PASS embedded dialog geometry does not change battle or saved profile authority")
    quit(0)
