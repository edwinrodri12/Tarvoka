extends SceneTree
# QA-only desktop reference for real Android touch inputs. No production
# instrumentation or APK modifications. Actual Android must independently
# commit the same portable states using the captured controls.
const Codec = preload("res://scripts/core/SaveCodec.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const AUTO = "user://tarvoka_autosave_v1.json"
const MANUAL = "user://tarvoka_battle_v1.json"
const PREFS = "user://tarvoka_display_preferences_v1.cfg"

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(8):
        await process_frame
    await create_timer(0.45).timeout

func _point(button: Button) -> Array:
    assert(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled)
    var bounds: Rect2 = button.get_global_rect()
    var viewport: Rect2 = root.get_visible_rect()
    assert(viewport.encloses(bounds) and bounds.size.x >= 44 and bounds.size.y >= 44)
    var p: Vector2 = (bounds.get_center() - viewport.position) / viewport.size
    return [p.x, p.y]

func _hud_region(control: Control) -> Array:
    assert(is_instance_valid(control) and control.is_visible_in_tree())
    var bounds: Rect2 = control.get_global_rect()
    var viewport: Rect2 = root.get_visible_rect()
    assert(viewport.encloses(bounds) and bounds.size.x>=44 and bounds.size.y>=44)
    var start: Vector2 = (bounds.position-viewport.position)/viewport.size
    var end: Vector2 = (bounds.end-viewport.position)/viewport.size
    return [start.x,start.y,end.x,end.y]

func _snapshot(screen: Control) -> Dictionary:
    var raw: String = Codec.encode(screen.board.state)
    assert(not raw.is_empty())
    var parsed: Variant = JSON.parse_string(raw)
    assert(parsed is Dictionary and parsed["winner"] == -1 and parsed["faction"] == 0)
    return parsed

func _run() -> void:
    assert(Profile.begin([AUTO, MANUAL, PREFS]))
    var target: String = OS.get_environment("TARVOKA_BATTLE_REFERENCE")
    assert(target.is_absolute_path() and not FileAccess.file_exists(target))
    # Android canvas_items/expand at physical 2280x1080 yields 1520x720.
    root.content_scale_size = Vector2i(1520,720)
    root.size = Vector2i(1520,720)
    var scene: PackedScene = load("res://scenes/Main.tscn")
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    screen._default_live_3d = true # Match Android production startup policy.
    screen._default_high_quality_3d = true
    screen._set_compact_hud(true)
    screen.board.set_isometric(true)
    screen.board.set_ai_detailed(false)
    screen._show_home_menu()
    await _settle()
    assert(root.get_visible_rect().size.is_equal_approx(Vector2(1520,720)))
    var points := {}
    points["home"] = _point(screen.home_menu.primary_buttons["Continuar"])
    screen.home_menu.primary_buttons["Continuar"].pressed.emit()
    await _settle()
    assert(screen.battle_3d_view != null and screen.battle_3d_view.visible)
    assert(screen.battle_3d_view._live_board == screen.board)
    var first: Dictionary = _snapshot(screen)
    points["end_initial"] = _point(screen.battle_3d_view.immersive_hud.end_turn_button)
    screen.battle_3d_view.immersive_hud.end_turn_button.pressed.emit()
    await _settle()
    var after_first: Dictionary = _snapshot(screen)
    assert(first != after_first and SaveStore.load(AUTO) == screen.board.state)
    points["menu_after_first"] = _point(screen.battle_3d_view.immersive_hud.menu_button)
    var hud: Control = screen.battle_3d_view.immersive_hud
    # Measure the real 3D-specific HUD, not the four obsolete 2D chips.
    var hud_regions: Dictionary = {
        "radar":_hud_region(hud.radar_panel),
        "camera":_hud_region(hud.camera_buttons),
        "shortcuts":_hud_region(screen.battle_3d_view._three_d_shortcuts),
        "end_turn":_hud_region(hud.end_turn_button)}
    screen.battle_3d_view.immersive_hud.menu_button.pressed.emit()
    await _settle()
    assert(screen.command_menu.visible and not screen.battle_3d_view.visible)
    points["save"] = _point(screen.command_menu.command_buttons["save"])
    screen.command_menu.command_buttons["save"].pressed.emit()
    await _settle()
    assert(SaveStore.load(MANUAL) == screen.board.state)
    var manual_bytes: String = FileAccess.get_file_as_string(MANUAL)
    points["resume"] = _point(screen.command_menu.command_buttons["resume"])
    screen.command_menu.command_buttons["resume"].pressed.emit()
    await _settle()
    assert(not screen.command_menu.visible and _snapshot(screen) == after_first)
    assert(screen.battle_3d_view.visible)
    points["end_after_first"] = _point(screen.battle_3d_view.immersive_hud.end_turn_button)
    screen.battle_3d_view.immersive_hud.end_turn_button.pressed.emit()
    await _settle()
    var after_second: Dictionary = _snapshot(screen)
    assert(after_second != after_first and SaveStore.load(AUTO) == screen.board.state)
    assert(FileAccess.get_file_as_string(MANUAL) == manual_bytes)
    # Real scene re-instantiation proves the same autosave is restored;
    # actual Android process death is exercised separately by adb.
    screen.queue_free()
    await process_frame
    screen = scene.instantiate()
    root.add_child(screen)
    screen._default_live_3d = true # Match Android production startup policy.
    screen._default_high_quality_3d = true
    screen._set_compact_hud(true)
    screen.board.set_isometric(true)
    screen.board.set_ai_detailed(false)
    screen._show_home_menu()
    await _settle()
    assert(_snapshot(screen) == after_second)
    points["home_relaunch"] = _point(screen.home_menu.primary_buttons["Continuar"])
    screen.home_menu.primary_buttons["Continuar"].pressed.emit()
    await _settle()
    points["end_relaunch"] = _point(screen.battle_3d_view.immersive_hud.end_turn_button)
    screen.battle_3d_view.immersive_hud.end_turn_button.pressed.emit()
    await _settle()
    var after_third: Dictionary = _snapshot(screen)
    assert(after_third != after_second and SaveStore.load(AUTO) == screen.board.state)
    assert(FileAccess.get_file_as_string(MANUAL) == manual_bytes)
    var file := FileAccess.open(target,FileAccess.WRITE)
    assert(file != null)
    file.store_string(JSON.stringify({"schema":1,"battle_view":"3d","canvas":[1520,720],"physical":[2280,1080],
        "hud_regions":hud_regions,"points":points,"initial":first,"after_first":after_first,"after_second":after_second,"after_third":after_third}))
    file.close()
    screen.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS active battle reference: real controls, three legal turns, manual and automatic save parity")
    quit(0)
