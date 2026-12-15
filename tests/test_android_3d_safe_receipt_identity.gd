extends SceneTree
# Regression on the real scene: 2D and 3D share widget classes, but not
# receipt identity. Command bounds are valid only during the actual overlay.
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Evidence = preload("res://tests/helpers/Android3DReferenceEvidence.gd")
const AUTO = "user://tarvoka_autosave_v1.json"
const MANUAL = "user://tarvoka_battle_v1.json"
const PREFS = "user://tarvoka_display_preferences_v1.cfg"
const AudioPrefs = preload("res://scripts/audio/AudioPreferencesV2.gd")
const SNAPSHOT = "1,0,0,2280,1080,0,0,2280,1014"

func _initialize() -> void:
    call_deferred("_run")

func _settle() -> void:
    for i in range(8):
        await process_frame

func _run() -> void:
    assert(Profile.begin([AUTO,MANUAL,PREFS,AudioPrefs.PATH,AudioPrefs.LEGACY_AUDIO,AudioPrefs.LEGACY_SFX]))
    root.content_scale_size = Vector2i(1520,720)
    root.size = Vector2i(1520,720)
    var scene: PackedScene = load("res://scenes/Main.tscn")
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    screen._default_live_3d = true
    screen._default_high_quality_3d = true
    screen._set_compact_hud(true)
    screen._show_home_menu()
    await _settle()
    var viewport: Rect2 = root.get_visible_rect()
    var safe: Rect2 = Evidence.safe(root)
    assert(screen.apply_safe_menu_viewport_rect(safe))
    await _settle()
    assert(screen._safe_command_geometry(SNAPSHOT,viewport).is_empty())
    assert(screen.immersive_battle_hud._safe_geometry_tag()=="TARVOKA_SAFE_HUD")
    screen.home_menu.primary_buttons["Continuar"].pressed.emit()
    await _settle()
    var view: Control = screen.battle_3d_view
    assert(view.visible and view._live_board==screen.board)
    screen.board.ai_enabled = false
    screen.board.autosave_enabled = false
    screen.board.cancel_selection()
    await _settle()
    assert(view.immersive_hud._safe_geometry_tag()=="TARVOKA_SAFE_HUD_3D")
    assert(view.immersive_hud.apply_safe_viewport_rect(safe))
    await _settle()
    # Losing a platform sample must retire evidence without moving the HUD.
    var hud: Control = view.immersive_hud
    var prior_rect: Rect2 = hud.get_global_rect()
    hud._last_safe_geometry_receipt = "fixture"
    hud._last_safe_signature = "fixture"
    var stale_hud_epoch: int = hud._safe_geometry_epoch
    hud._invalidate_3d_safe_geometry()
    assert(hud._last_safe_geometry_receipt.is_empty() and hud._last_safe_signature.is_empty())
    assert(hud.get_global_rect()==prior_rect)
    # Same signature after a new poll must not resurrect the old callback.
    hud._last_safe_signature = "fixture"
    hud._emit_current_platform_safe_geometry(SNAPSHOT,viewport,safe,"fixture",stale_hud_epoch)
    assert(hud._last_safe_geometry_receipt.is_empty())
    var prior_disabled: bool = hud.menu_button.disabled
    hud.menu_button.disabled = true
    assert(not hud._safe_geometry_payload(SNAPSHOT,viewport,safe)["controls"].has("menu_button"))
    hud.menu_button.disabled = prior_disabled
    var old_state: Dictionary = screen.board.state.duplicate(true)
    assert(screen._safe_command_geometry(SNAPSHOT,viewport).is_empty())
    hud._last_safe_signature = "pending_before_hide"
    hud._last_safe_geometry_receipt = "fixture_before_hide"
    view.immersive_hud.menu_button.pressed.emit()
    await _settle()
    assert(screen.command_menu.visible and not view.visible)
    assert(hud._last_safe_signature.is_empty() and hud._last_safe_geometry_receipt.is_empty())
    assert(screen.apply_safe_menu_viewport_rect(safe))
    await _settle()
    var row: Dictionary = screen._safe_command_geometry(SNAPSHOT,viewport)
    assert(row.get("screen")=="command" and row["snapshot"]==SNAPSHOT)
    assert(row["controls"].size()==2)
    for key in ["save","resume"]:
        var button: Button = screen.command_menu.command_buttons[key]
        var data: Dictionary = row["controls"][key]
        var bounds: Rect2 = button.get_global_rect()
        assert(data["rect"]==[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y])
        assert(safe.encloses(bounds) and not data["disabled"])
    assert(screen._safe_command_geometry("invalid",viewport).is_empty())
    assert(screen._safe_command_geometry(SNAPSHOT,Rect2(0,0,1280,720)).is_empty())
    screen._menu_safe_native_raw=SNAPSHOT
    screen._emit_safe_menu_geometry(SNAPSHOT,viewport)
    assert(screen._menu_safe_command_receipt_live)
    assert(screen._menu_safe_native_raw==SNAPSHOT)
    var stale_epoch: int = screen._menu_safe_receipt_epoch
    # Preserve all four command tabs; invalidate old save/resume authority immediately.
    screen.command_menu.tabs.current_tab=1
    await _settle()
    assert(not screen._menu_safe_command_receipt_live)
    screen._emit_current_safe_menu_geometry(SNAPSHOT,viewport,stale_epoch)
    assert(not screen._menu_safe_command_receipt_live)
    assert(screen._safe_command_geometry(SNAPSHOT,viewport).get("tab")==1)
    assert(screen._safe_command_geometry(SNAPSHOT,viewport)["controls"].is_empty())
    screen.command_menu.tabs.current_tab=0
    await _settle()
    screen._menu_safe_native_raw=SNAPSHOT
    screen._emit_safe_menu_geometry(SNAPSHOT,viewport)
    assert(screen._menu_safe_command_receipt_live)
    screen._menu_safe_native_raw=""
    screen._invalidate_safe_command_receipt()
    screen._emit_safe_menu_geometry(SNAPSHOT,viewport)
    assert(not screen._menu_safe_command_receipt_live)
    screen._menu_safe_native_raw=SNAPSHOT
    screen._emit_safe_menu_geometry(SNAPSHOT,viewport)
    assert(screen._menu_safe_command_receipt_live)
    screen.command_menu.command_buttons["resume"].pressed.emit()
    await _settle()
    assert(not screen.command_menu.visible and view.visible)
    assert(not screen._menu_safe_command_receipt_live)
    assert(screen._safe_command_geometry(SNAPSHOT,viewport).is_empty())
    assert(screen.board.state==old_state)
    screen.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS distinct 2D/3D safe HUD and measured command overlay lifecycle")
    quit(0)
