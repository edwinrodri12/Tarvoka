extends SceneTree
# Shared safe rectangle of actual Main and 3D tactical overlays. No plugin
# required in this native geometry test; battle and camera authority preserved.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const SiteData = preload("res://scripts/ui/SiteInteractionData.gd")
const UnitData = preload("res://scripts/ui/UnitDossierData.gd")
const Mapper = preload("res://scripts/ui/MobileSafeRect.gd")

func _initialize() -> void:
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Safe inspection layout watchdog")
    quit(1)

func _settle() -> void:
    for i in range(8):
        await process_frame

func _enclose(control: Control, safe: Rect2) -> void:
    assert(control.get_global_rect().has_area())
    assert(safe.grow(0.02).encloses(control.get_global_rect()),str(control.name)+" outside "+str(safe)+": "+str(control.get_global_rect()))

func _check_cards(building: Control, unit: Control, safe: Rect2) -> void:
    for card in [building,unit]:
        _enclose(card,safe)
        _enclose(card.close_button,safe)
        assert(card.close_button.size.x>=44 and card.close_button.size.y>=44)
    _enclose(building.production_button,safe)
    assert(building.production_button.size.y>=48)

func _run() -> void:
    create_timer(90.0).timeout.connect(_watchdog)
    if not Storage.begin("safe_inspection_layout"):
        quit(1)
        return
    root.content_scale_size=Vector2i(1520,720)
    root.size=Vector2i(1520,720)
    var main: Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await _settle()
    main.board.autosave_enabled=false
    main.board.ai_enabled=false
    main.board.new_game(0,false,false,false,true,true)
    main._set_compact_hud(true)
    main.home_menu.hide()
    main._sync_tactical_layout_visibility()
    await _settle()
    var baseline: Dictionary=main.board.state.duplicate(true)
    var site: Dictionary=SiteData.describe(baseline,Vector2i(0,3),0)
    assert(not site.is_empty() and bool(site.get("production",false)))
    var unit_id: String=""
    for unit in baseline["units"]:
        if int(unit["faction"])==0:
            unit_id=str(unit["id"])
            break
    assert(not unit_id.is_empty())
    var dossier: Dictionary=UnitData.inspect(baseline,unit_id,0)
    assert(not dossier.is_empty())
    # Right and bottom excluded simultaneously; an unadapted card's X
    # and production control would fall outside this measured viewport.
    var safe: Rect2=Mapper.project(Rect2(0,0,2280,1080),Rect2(60,24,2040,966),Rect2(0,0,1520,720))
    var before: Rect2=main.building_info_panel.get_global_rect()
    assert(main.immersive_battle_hud.apply_safe_viewport_rect(safe))
    main.building_info_panel.bind_site(site,true)
    main.unit_detail_panel.bind_dossier(dossier)
    await _settle()
    _check_cards(main.building_info_panel,main.unit_detail_panel,safe)
    assert(main.building_info_panel.get_global_rect().end.x < before.end.x)
    assert(main.board.state==baseline)
    main.immersive_battle_hud.clear_safe_viewport_rect()
    await _settle()
    assert(main.building_info_panel.get_global_rect().end.x > safe.end.x)
    print("PASS Main 2D inspection cards use shared safe rect, reachable close and production, restored legacy layout")

    main._open_battle_3d()
    await _settle()
    var view: Control=main.battle_3d_view
    assert(view.visible and view._immersive_mode and view._live_board==main.board)
    var full_map: Rect2=view.holder.get_global_rect()
    var yaw: float=view._yaw
    var look: Vector3=view._look_at
    var camera_size: float=view._camera_size
    assert(view.immersive_hud.apply_safe_viewport_rect(safe))
    view.building_info_panel.bind_site(site,true)
    view.unit_detail_panel.bind_dossier(dossier)
    await _settle()
    _check_cards(view.building_info_panel,view.unit_detail_panel,safe)
    _enclose(view._three_d_shortcuts,safe)
    for shortcut in view._three_d_shortcuts.get_children():
        _enclose(shortcut,safe)
        assert(shortcut.size.x>=44 and shortcut.size.y>=44)
    _enclose(view.city_perf_probe,safe)
    assert(view.holder.get_global_rect().is_equal_approx(full_map))
    assert(view._yaw==yaw and view._look_at==look and view._camera_size==camera_size)
    assert(main.board.state==baseline)
    view.immersive_hud.clear_safe_viewport_rect()
    await _settle()
    assert(view._three_d_shortcuts.get_global_rect().end.x>safe.end.x)
    assert(view.holder.get_global_rect().is_equal_approx(full_map))
    assert(main.board.state==baseline)
    print("PASS live 3D inspection cards and camera shortcuts fit safe rect without resizing map or changing battle")
    view.close_view()
    main.queue_free()
    await _settle()
    assert(Storage.finish(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]))
    quit(0)
