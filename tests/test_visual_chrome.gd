extends SceneTree

const Storage = preload("res://tests/qa_isolated_user_data.gd")

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if not Storage.begin("visual_chrome"):
        push_error("Visual chrome QA requires an isolated profile")
        quit(1)
        return
    var skin: Theme = Chrome.create_theme()
    assert(skin != null)
    assert(skin.default_font_size >= 16)
    var normal: StyleBoxFlat = skin.get_stylebox("normal","Button") as StyleBoxFlat
    var hovered: StyleBoxFlat = skin.get_stylebox("hover","Button") as StyleBoxFlat
    assert(normal != null and hovered != null)
    assert(normal.bg_color != hovered.bg_color)
    assert(normal.corner_radius_top_left > 0)
    assert(normal.content_margin_left >= 7)
    assert(skin.get_stylebox("panel","TabContainer") != null)
    assert(skin.get_stylebox("panel","PanelContainer") != null)
    var btn := Button.new()
    Chrome.emphasize(btn,"danger")
    assert(btn.has_theme_stylebox_override("normal"))
    assert(btn.get_theme_stylebox("normal","Button") is StyleBoxFlat)
    btn.free()

    var scene: PackedScene = load("res://scenes/Main.tscn")
    assert(scene != null)
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    await process_frame
    var board: Control = screen.board
    var state_before: Dictionary = board.state.duplicate(true)
    assert(screen.theme != null)
    var sidebar: PanelContainer = screen.sidebar
    assert(sidebar != null)
    assert(screen.polished_status_card != null)
    assert(screen.polished_unit_card != null)
    assert(screen.polished_actions_card != null)
    assert(screen.minimap_shell != null)
    assert(screen.status_label.is_ancestor_of(screen.polished_status_card) == false)
    assert(screen.polished_status_card.is_ancestor_of(screen.status_label))
    assert(screen.polished_status_card.is_ancestor_of(screen.economy_status))
    assert(screen.polished_unit_card.is_ancestor_of(screen.sidebar_dossier))
    assert(screen.polished_actions_card.is_ancestor_of(screen.confirm_button))
    assert(screen.polished_actions_card.is_ancestor_of(screen.end_button))
    assert(screen.command_menu_button.has_theme_stylebox_override("normal"))
    assert(screen.confirm_button.has_theme_stylebox_override("normal"))
    assert(screen.compact_confirm.has_theme_stylebox_override("normal"))
    assert(screen.compact_end_turn.has_theme_stylebox_override("normal"))
    assert(screen.battle_minimap.visible == screen.minimap_shell.visible)

    var contents: VBoxContainer = screen.polished_status_card.get_parent() as VBoxContainer
    assert(contents != null)
    assert(contents.get_child(0) is Label)
    assert(screen.polished_status_card.get_index() < screen.campaign_button.get_index())
    assert(screen.command_menu_button.get_index() < screen.faction_gallery_button.get_index())
    assert(screen.objectives_button.get_index() < screen.unit_art_gallery_button.get_index())

    await _check_radar_control_lifetime(screen)
    _check_hotseat_viewer_authority(screen)

    # Full command menu inherits the same active skin and retains usable tabs.
    screen.command_menu.open_for(board,"Batalla")
    assert(screen.command_menu.tabs.get_tab_count() == 4)
    assert(screen.command_menu.get_theme_stylebox("panel","PanelContainer") != null)
    screen.command_menu.hide()
    var main_menu: Control = screen.home_menu
    assert(main_menu.primary_buttons.has("Continuar"))
    assert(main_menu.primary_buttons.has("Modo historia"))
    assert(main_menu.primary_buttons.has("Escaramuza"))
    assert(main_menu.primary_buttons.has("Multijugador"))
    assert(main_menu.primary_buttons["Multijugador"].disabled)
    assert(main_menu.primary_buttons["Continuar"].has_theme_stylebox_override("normal"))
    assert(main_menu.home_scroll.custom_minimum_size.x >= 300)
    screen._show_home_menu()
    assert(main_menu.visible)
    main_menu.primary_buttons["Continuar"].pressed.emit()
    assert(not main_menu.visible)
    screen._open_command_menu()
    assert(screen.command_menu.visible)
    assert(board.state == state_before)

    # The hero chrome must not change movement, orders, fog or battle rules.
    assert(Session._active(board.state))
    screen.queue_free()
    await process_frame
    if not Storage.finish(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg"]):
        push_error("Visual chrome QA could not clean its isolated profile")
        quit(1)
        return
    print("PASS visual chrome profile isolation: Main uses temporary player data")
    print("PASS visual chrome: themed navigation, tactical priority, battle card grouping, menu actions and state safety")
    quit(0)

# Exercise native controls in the actual Main scene. Unchanged public data
# must retain focusable nodes; malformed data may remove the mission card.
func _check_radar_control_lifetime(screen: Control) -> void:
    var panel: Control = screen.objectives_panel
    var state: Dictionary = screen.board.state.duplicate(true)
    var frozen: Dictionary = state.duplicate(true)
    panel.open_with_state(state,0,false)
    assert(is_instance_valid(panel.mission_banner))
    panel.tabs.current_tab = 2
    var banner_id: int = panel.mission_banner.get_instance_id()
    var first_site_id: int = panel.sites_body.get_child(0).get_instance_id()
    var first_alert_id: int = panel.alerts_body.get_child(0).get_instance_id()
    var projection_count: int = panel.projection_refresh_count
    var reuse_count: int = panel.projection_reuse_count
    for i in range(24):
        panel.refresh_from_state(state.duplicate(true),0,false)
        assert(panel.tabs.current_tab == 2)
        assert(panel.mission_banner.get_instance_id() == banner_id)
        assert(panel.sites_body.get_child(0).get_instance_id() == first_site_id)
        assert(panel.alerts_body.get_child(0).get_instance_id() == first_alert_id)
    assert(state == frozen)
    assert(panel.projection_refresh_count == projection_count and panel.projection_reuse_count == reuse_count+24)
    # Authority-only updates must not rebuild the current reading position.
    var buttons: Array[Button] = panel._navigation_buttons.duplicate()
    assert(not buttons.is_empty())
    assert(buttons.all(func(button): return not button.disabled))
    for i in range(6):
        panel.refresh_from_state(state,0,false,false)
        assert(panel.tabs.current_tab == 2 and panel.mission_banner.get_instance_id() == banner_id)
        assert(panel._navigation_buttons == buttons)
        for button in buttons:
            assert(button.disabled)
            button.pressed.emit()
        assert(panel.visible and state == frozen)
        panel.refresh_from_state(state,0,false,true)
        assert(panel._navigation_buttons == buttons)
        assert(buttons.all(func(button): return not button.disabled))
    assert(panel.projection_refresh_count == projection_count and panel.projection_reuse_count == reuse_count+36)
    # Resize while valid, then rebuild in compact mode. The new mission
    # labels must use the current sizes immediately, not on a later signal.
    panel.reflow_for_size(Vector2(780,360))
    var changed: Dictionary = state.duplicate(true)
    changed["winner"] = 0
    panel.refresh_from_state(changed,0,false)
    assert(panel.projection_refresh_count == projection_count+1)
    assert(panel.mission_banner.get_instance_id() != banner_id)
    assert(panel.mission_label.get_theme_font_size("font_size") == 17)
    assert(panel.mission_caption.get_theme_font_size("font_size") == 12)
    assert(panel.tabs.current_tab == 2)
    for button in panel._navigation_buttons:
        assert(button.disabled)
    # A detached row is still alive until the next frame; its signal
    # cannot navigate, even after valid state is restored.
    panel.refresh_from_state(state,0,false,true)
    assert(panel.projection_refresh_count == projection_count+2)
    for button in buttons:
        if is_instance_valid(button):
            button.pressed.emit()
    assert(panel.visible and panel._navigation_buttons != buttons)
    panel.refresh_from_state({"terrain":[],"units":[],"faction":0,"winner":-1},0,false)
    assert(panel.mission_banner == null and panel.mission_label == null and panel.mission_caption == null)
    # Actual frame frees the detached mission controls before rotating.
    await process_frame
    panel.reflow_for_size(Vector2(411,882))
    panel.refresh_from_state(state,0,false)
    assert(is_instance_valid(panel.mission_banner) and panel.tabs.current_tab == 2)
    assert(panel.mission_label.get_theme_font_size("font_size") == 21)
    assert(panel.mission_caption.get_theme_font_size("font_size") == 14)
    assert(panel.projection_refresh_count == projection_count+4)
    # Mutate the same dictionary in place and distinguish a coerced numeric
    # flag from the real integer phase. Both must retire stale projections.
    var prior_data: Dictionary = panel._data.duplicate(true)
    state["faction"] = 0.0
    panel.refresh_from_state(state,0,false)
    assert(panel.projection_refresh_count == projection_count+5 and not panel._priorities["valid"])
    state["faction"] = frozen["faction"]
    panel.refresh_from_state(state,0,false)
    assert(panel.projection_refresh_count == projection_count+6 and panel._data == prior_data and panel._priorities["valid"])
    panel.refresh_from_state(state,1,false)
    assert(panel.projection_refresh_count == projection_count+7)
    panel.refresh_from_state(state,0,true)
    assert(panel.projection_refresh_count == projection_count+8)
    panel.refresh_from_state(state,0,false)
    assert(panel.projection_refresh_count == projection_count+9 and panel._data == prior_data)
    assert(state == frozen)
    panel.open_alerts_with_state(state,0,false)
    assert(panel.tabs.current_tab == 2)
    panel.hide()
    # The Main scene must pass its real lock on opening, not just rely on
    # the optional standalone panel parameter.
    screen.board.campaign_locked = true
    screen._open_objectives_radar()
    assert(panel.visible and not panel._navigation_allowed)
    assert(panel._navigation_buttons.all(func(button): return button.disabled))
    screen.board.campaign_locked = false
    screen._process(0.0)
    assert(panel._navigation_allowed)
    screen._close_objectives_radar()
    assert(screen.board.state == frozen)
    print("PASS radar projection cache: 36 equal/lock-only refreshes skip projections, 9 exact invalidations including typed phase, viewer and AI recovery")
    print("PASS radar navigation buttons: six lock/recovery cycles retain controls, detached signals denied, Main campaign lock synchronized")
    print("PASS radar control lifetime: 24 equal refreshes retain native nodes, compact rebuild, invalid resize and portrait recovery")

# Exercise actual entrypoints without relying on the previous rendered
# phase. An unconfirmed hotseat side must not default to blue or red.
func _check_hotseat_viewer_authority(screen: Control) -> void:
    var board: Control = screen.board
    var old_state: Dictionary = board.state.duplicate(true)
    var old_ai: bool = board.ai_enabled
    var cases: int = 0
    board.ai_enabled = false
    for side in [0,1]:
        var base: Dictionary = Session.start([
            Roles.make_unit("A",0,Vector2i(1,1),"line"),
            Roles.make_unit("X",1,Vector2i(8,5),"line")
        ],Scenarios.terrain(0),side,false,true,true,true)
        base["economy"]["credits"] = [111,222]
        for mode in range(8):
            board.state = base.duplicate(true)
            screen._open_objectives_radar()
            screen._refresh_legacy_economy()
            assert(screen._radar_viewer() == side and screen.objectives_panel._data["valid"])
            assert(screen.economy_status.visible and screen.economy_status.text.contains(str(base["economy"]["credits"][side])))
            if mode == 7:
                board.state.erase("faction")
            else:
                board.state["faction"] = [null,str(side),float(side),bool(side),-1,2,{}][mode]
            var frozen: Dictionary = board.state.duplicate(true)
            assert(screen._radar_viewer() == -1 and screen._results_viewer() == -1)
            screen._open_objectives_radar()
            assert(screen.objectives_panel.visible and screen.objectives_scrim.visible)
            assert(not screen.objectives_panel._data["valid"] and not screen.objectives_panel._priorities["valid"])
            assert(screen.objectives_panel._data["summary"].is_empty() and screen.objectives_panel._navigation_buttons.is_empty())
            screen._open_tactical_alerts()
            assert(not screen.objectives_panel._data["valid"] and screen.objectives_panel._priorities["rows"].is_empty())
            screen._refresh_legacy_economy()
            assert(not screen.economy_status.visible and screen.economy_status.text.is_empty())
            assert(not screen.factory_status.visible and screen.factory_status.text.is_empty())
            assert(not screen.production_picker.visible and not screen.produce_button.visible and screen.produce_button.disabled)
            screen.produce_button.pressed.emit()
            assert(board.state == frozen)
            board.state = base.duplicate(true)
            screen._open_objectives_radar()
            screen._refresh_legacy_economy()
            assert(screen.objectives_panel._data["valid"] and screen.economy_status.visible)
            assert(screen.economy_status.text.contains(str(base["economy"]["credits"][side])))
            assert(board.state == base)
            cases += 1
    # Solo identity is always the actual human faction, not a coerced
    # active-side value. Tactical action authority remains independent.
    board.ai_enabled = true
    board.state["faction"] = "1"
    assert(screen._radar_viewer() == 0 and screen._results_viewer() == 0)
    screen._open_objectives_radar()
    assert(screen.objectives_panel._data["valid"] and not screen.objectives_panel._priorities["valid"])
    assert(not screen.objectives_panel._navigation_allowed)
    screen._close_objectives_radar()
    board.state = old_state
    board.ai_enabled = old_ai
    screen._process(0.0)
    assert(cases == 16)
    print("PASS hotseat viewer authority: 16 unconfirmed sides deny radar and legacy balance, stale production blocked, exact recovery and solo identity")
