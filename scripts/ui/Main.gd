extends Control

# A successful new/load operation replaces the presentation session.
# Audio listens without inferring gameplay from UI visibility.
signal battle_session_replaced

const BoardScript = preload("res://scripts/ui/TouchBoard.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const BattleReport = preload("res://scripts/ui/BattleReport.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const FactionGallery = preload("res://scripts/ui/FactionGallery.gd")
const UnitArtGallery = preload("res://scripts/ui/ArsenalHomeScreen.gd")
const MinimapScript = preload("res://scripts/ui/BattleMinimap.gd")
const InspectorData = preload("res://scripts/ui/InspectionData.gd")
const TileContextData = preload("res://scripts/ui/TileContextData.gd")
const TileContextCard = preload("res://scripts/ui/TileContextCard.gd")
const DossierData = preload("res://scripts/ui/UnitDossierData.gd")
const FullUnitData = preload("res://scripts/ui/UnitDetailData.gd")
const FullUnitPanel = preload("res://scripts/ui/UnitDetailPanel.gd")
const InspectionLayout = preload("res://scripts/ui/InspectionCardLayout.gd")
const DossierView = preload("res://scripts/ui/UnitDossierView.gd")
const SiteInteraction = preload("res://scripts/ui/SiteInteractionData.gd")
const SiteActions = preload("res://scripts/ui/SiteActionBar.gd")
const BuildingInfoCard = preload("res://scripts/ui/BuildingInfoPanel.gd")
const CommandMenu = preload("res://scripts/ui/CommandMenu.gd")
const HomeMenu = preload("res://scripts/ui/HomeMenu.gd")
const CreditsHomeScreen = preload("res://scripts/ui/CreditsHomeScreen.gd")
const CampaignShell = preload("res://scripts/ui/CampaignBattleShell.gd")
const LanScreen = preload("res://scripts/ui/LanScreen.gd")
const LanMatch = preload("res://scripts/lan/LanMatch.gd")
const SettingsHomeScreen = preload("res://scripts/ui/SettingsHomeScreen.gd")
const StoryChapterMenu = preload("res://scripts/ui/StoryChapterMenu.gd")
const CampaignAccess = preload("res://scripts/core/CampaignAccess.gd")
const SavedMatchesMenu = preload("res://scripts/ui/SavedMatchesMenu.gd")
const SaveSlots = preload("res://scripts/core/SaveSlots.gd")
const SkirmishSetup = preload("res://scripts/ui/SkirmishSetup.gd")
const FactionSelection = preload("res://scripts/ui/FactionSelection.gd")
const CommanderIdentityStrip = preload("res://scripts/ui/CommanderIdentityStrip.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const CombatPanel = preload("res://scripts/ui/CombatPreviewPanel.gd")
const ObjectivesData = preload("res://scripts/ui/ObjectivesRadarData.gd")
const TacticalAlerts = preload("res://scripts/ui/TacticalAlertsData.gd")
const ObjectivesPanel = preload("res://scripts/ui/ObjectivesRadarPanel.gd")
const ResultsPanel = preload("res://scripts/ui/ResultsPanel.gd")
const ResultsData = preload("res://scripts/ui/ResultsData.gd")
const AdBreak = preload("res://scripts/ui/AdBreak.gd")
const DisplayPrefs = preload("res://scripts/ui/DisplayPreferences.gd")
const FramePace = preload("res://scripts/ui/FramePace.gd")
const Difficulty = preload("res://scripts/core/Difficulty.gd")
const BattleViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const GameUiTheme = preload("res://scripts/ui/GameUiTheme.gd")
const TurnReadout = preload("res://scripts/ui/BattleTurnReadout.gd")
const QuickNavigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const BattleView3D = preload("res://scripts/ui/Battle3DMapView.gd")
const BattleTerrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const BattleLoading = preload("res://scripts/ui/BattleLoadingScreen.gd")
const Curtain = preload("res://scripts/ui/StoryCurtain.gd")
const ImmersiveHud = preload("res://scripts/ui/ImmersiveBattleHud.gd")
const MenuSafeLayout = preload("res://scripts/ui/MenuSafeLayout.gd")
const MenuSafeRect = preload("res://scripts/ui/MobileSafeRect.gd")
const SafeDialogs = preload("res://scripts/ui/EmbeddedDialogSafeLayout.gd")
const MoveRiskData = preload("res://scripts/ui/MoveRiskComparison.gd")
const MoveRiskCard = preload("res://scripts/ui/MoveRiskCard.gd")
const DestinationComparison = preload("res://scripts/ui/DestinationComparison.gd")
const DestinationComparisonPanel = preload("res://scripts/ui/DestinationComparisonPanel.gd")
const TouchScrollAssist = preload("res://scripts/ui/TouchScrollAssist.gd")
# Foreground draw order only: tactical shortcuts use z=5, detail cards
# z=16/20. Keep the live board and its state underneath the command center.
const COMMAND_CENTER_DRAW_LAYER := 24

var board: Control
var status_label: Label
var battlefield_status: Label
var order_preview_label: Label
var unit_label: Label
var command_menu: Control
var objectives_panel: Control
var results_panel: Control
var results_scrim: ColorRect
var _results_seen_signature := -1
var _in_play := false # The battle on the board was still being fought.
var _terminal_projection_key: Array = []
var _terminal_match_signature := -1
var _terminal_report_valid := false
var terminal_summary_refresh_count := 0
var _startup_navigation_pending := false
var _system_back_owned := false
var _system_back_previous_quit := true
var _system_back_queued := false
const FOCUS_HISTORY_LIMIT := 16
var _focus_history: Array = []
var objectives_scrim: ColorRect
var objectives_button: Button
var compact_objectives_button: Button
var sidebar_alerts_button: Button
var compact_alerts_button: Button
var expanded_alerts_button: Button
var _tactical_alerts_snapshot: Dictionary = {}
var _quick_navigation_snapshot: Dictionary = {}
var _tactical_queue_signature := PackedByteArray()
var tactical_queue_refresh_count := 0
var tactical_queue_reuse_count := 0
var sidebar_next_unit: Button
var sidebar_attention_unit: Button
var compact_next_unit: Button
var compact_attention_unit: Button
var compact_tactical_shortcuts: GridContainer
var sidebar_navigation_row: HBoxContainer
var sidebar_threat_button: Button
var compact_threat_button: Button
var expanded_threat_button: Button
var sidebar_compare_button: Button
var compact_compare_button: Button
var expanded_compare_button: Button
var sidebar_compare_panel: Control
var compact_compare_panel: Control
var _destination_comparison_snapshot: Dictionary = {}
var home_menu: Control
var _menu_safe_viewport := Rect2()
var _menu_safe_canvas := Rect2()
var _menu_safe_poll_remaining := 0.0
var _menu_safe_plugin: Object
var _menu_safe_last_receipt := ""
var _menu_safe_native_raw := ""
var _menu_safe_command_receipt_live := false
var home_credits_menu: Control
var lan_screen: LanScreen
var lan_match: Node
var _lan_creating := false # The skirmish setup is preparing a Wi-Fi match.
var _lan_notice: PanelContainer
var _lan_notice_text: Label
var _lan_relief: Button # Lets the computer play for somebody who is away.
var home_settings_menu: Control
var story_chapter_menu: Control
var saved_matches_menu: Control
var _command_from_home := false
var _gallery_from_home := false
var skirmish_setup: Control
var faction_selector: Control
var _pending_evolution := false
var _pending_format := ""
var _pending_nations: Array = []
var _pending_without: Array = []
var _pending_signal_target := SkirmishSetup.Relays.DEFAULT_TARGET
var _pending_visual_factions: Dictionary = {}
var compact_combat_preview: Control
var sidebar_combat_preview: Control
var compact_move_risk_card: Control
var sidebar_move_risk_card: Control
var _last_move_risk_snapshot: Dictionary = {}
var command_menu_button: Button
var compact_menu_button: Button
var inspection_title: Label
var inspection_detail: Label
var sidebar_dossier: Control
var compact_dossier: Control
var sidebar_site_actions: Control
var compact_site_actions: Control
var building_info_panel # Script-backed Control with site_pos and bind_site()
var unit_detail_panel # Script-backed Control with inspected_id and bind_dossier()
var _dismissed_building_cell := Vector2i(-1,-1)
var autosave_alert: Label
var enemy_turn_label: Label
var faction_gallery: AcceptDialog
var faction_gallery_button: Button
var unit_art_gallery: Control
var unit_art_gallery_button: Button
var campaign_button: Button
var iso_view_button: Button
var battle_3d_button: Button
var battle_3d_view: Control
var _resume_default_3d_after_overlay := false
var _show_in_3d := Vector2i(-1,-1) # Asked for from a list: the 3D view opens on it.
var _battle_loading: BattleLoading
# Testable platform policy; desktop legacy QA keeps its manual entry.
var _default_live_3d := BattleViewMode.always_3d()
var _default_high_quality_3d := OS.has_feature("mobile")
var battery_saver_button: Button
var battle_minimap: Control
var minimap_caption: Label
var minimap_shell: PanelContainer
var polished_status_card: PanelContainer
var polished_unit_card: PanelContainer
var sidebar_tile_context: Control
var compact_tile_context: Control
var polished_actions_card: PanelContainer
var _minimap_view_key := -1
var _minimap_preference := false
var end_button: Button
var cancel_button: Button
var confirm_button: Button
var sidebar_camp_button: Button
var sidebar_target_button: Button
var new_game_dialog: ConfirmationDialog
var _pending_local_map := {}
var scenario_picker: OptionButton
var biome_picker: OptionButton
var map_size_picker: OptionButton
var camera_zoom_in: Button
var camera_zoom_out: Button
var camera_reset: Button
var map_seed_picker: SpinBox
var first_picker: OptionButton
var balance_picker: OptionButton
var roster_picker: OptionButton
var fog_picker: OptionButton
var _pending_enemy_intel_basic := false
var weather_picker: OptionButton
var weather_cycle_picker: OptionButton
var weather_status: Label
var compact_weather: Label
var relay_picker: OptionButton
var economy_picker: OptionButton
var economy_status: Label
var economy_event: Label
var factory_status: Label
var production_picker: OptionButton
var _production_catalog_key := ""
var produce_button: Button
var resupply_button: Button
var relay_status: Label
var _unit_summary_cache_key := -1
var _objectives_key := -1
var _strategic_header_key: Array = []
var strategic_header_refresh_count := 0
var unit_summary_refresh_count := 0 # Diagnostics for headless regression tests.
var legacy_supply_refresh_count := 0 # Counts actual legacy supply projections.
var legacy_economy_refresh_count := 0
var legacy_purchase_refresh_count := 0
var _legacy_purchase_key: Array = []

# Named controls are exposed for headless layout and victory-state regressions.
var main_layout: BoxContainer
var board_holder: MarginContainer
var sidebar: PanelContainer
var result_banner: PanelContainer
var result_title: Label
var result_detail: Label
var _result_style: StyleBoxFlat
# Android battle mode keeps essential commands on the map; creation settings,
# the minimap and full economics remain available by opening the sidebar.
var battle_hud_compact := false
var battle_hud_overlay: Control
var immersive_battle_hud: Control
var battle_hud_toggle: Button
var battle_hud_commands: VBoxContainer
var compact_status: Label
var compact_turn_cue: Label
var compact_detail: Label
var commander_sidebar_strip: Control
var commander_compact_strip: Control
var compact_info_panel: PanelContainer
var compact_info_title: Label
var compact_info_body: Label
var compact_confirm: Button
var compact_target_button: Button
var compact_cancel: Button
var compact_end_turn: Button
var compact_resupply: Button
var compact_top_shortcuts: HBoxContainer
var compact_options_button: Button
var compact_center: Button
var compact_iso: Button
var compact_3d: Button
var expanded_header: PanelContainer
var expanded_summary: Label
var expanded_turn_cue: Label
var turn_banner: PanelContainer
var turn_banner_label: Label
var _turn_banner_tween: Tween
var _last_turn_side := -2
var expanded_actions: PanelContainer
var expanded_confirm: Button
var expanded_target_button: Button
var expanded_cancel: Button
var expanded_end_turn: Button

# Lightweight UI-only feedback. A single screen tween is shared across
# major panels; combat/order widgets do not acquire per-frame processors.
var _screen_enter_tween: Tween
var _screen_enter_target: Control
var _touch_feedback_tweens: Dictionary = {}

func _reveal_screen(panel: Control) -> void:
    if panel == null:
        return
    if _screen_enter_tween != null and _screen_enter_tween.is_running():
        _screen_enter_tween.kill()
    if _screen_enter_target != null and is_instance_valid(_screen_enter_target):
        _screen_enter_target.modulate.a = 1.0
    _screen_enter_target = panel
    panel.show()
    panel.modulate.a = 1.0
    if board == null or board.battery_saver or not panel.is_visible_in_tree():
        return
    panel.modulate.a = 0.88
    _screen_enter_tween = create_tween()
    _screen_enter_tween.tween_property(panel,"modulate:a",1.0,0.14).set_trans(
        Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

# These callbacks only change presentation; pressing, confirming or spending
# a turn is still exclusively owned by the existing button.pressed handlers.
func _bind_touch_feedback() -> void:
    for control in [command_menu_button,compact_menu_button,compact_options_button,
            compact_confirm,compact_cancel,compact_end_turn,compact_resupply,
            expanded_confirm,expanded_cancel,expanded_end_turn,battle_hud_toggle,
            sidebar_alerts_button,compact_alerts_button,expanded_alerts_button,
            sidebar_next_unit,sidebar_attention_unit,compact_next_unit,compact_attention_unit,
            sidebar_threat_button,compact_threat_button,expanded_threat_button,
            sidebar_compare_button,compact_compare_button,expanded_compare_button,
            immersive_battle_hud.menu_button,
            immersive_battle_hud.objective_button,
            immersive_battle_hud.expand_button,
            immersive_battle_hud.end_turn_button,
            immersive_battle_hud.order_cancel,
            immersive_battle_hud.supply_button]:
        var button: Button = control
        if button == null:
            continue
        button.button_down.connect(_touch_feedback_down.bind(button))
        button.button_up.connect(_touch_feedback_up.bind(button))
        button.mouse_exited.connect(_touch_feedback_up.bind(button))
        button.visibility_changed.connect(_touch_feedback_visibility.bind(button))

func _touch_feedback_visibility(button: Button) -> void:
    if not button.visible:
        _touch_feedback_reset(button)

func _touch_feedback_reset(button: Button) -> void:
    var previous: Tween = _touch_feedback_tweens.get(button,null)
    if previous != null and previous.is_running():
        previous.kill()
    _touch_feedback_tweens.erase(button)
    button.self_modulate = Color.WHITE

func _touch_feedback_down(button: Button) -> void:
    _touch_feedback_reset(button)
    if button.disabled or board == null or board.battery_saver:
        return
    button.self_modulate = Color(1.0,0.90,0.72)

func _touch_feedback_up(button: Button) -> void:
    var previous: Tween = _touch_feedback_tweens.get(button,null)
    if previous != null and previous.is_running():
        previous.kill()
    if board == null or board.battery_saver or not button.visible:
        _touch_feedback_reset(button)
        return
    if button.self_modulate == Color.WHITE:
        return
    var tween: Tween = button.create_tween()
    tween.tween_property(button,"self_modulate",Color.WHITE,0.10).set_trans(
        Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
    _touch_feedback_tweens[button] = tween

# Scope the engine's automatic Android Back exit to Main only. Other
# scenes retain their previous policy until their own navigation is reviewed.
func _enter_tree() -> void:
    preload("res://scripts/lang/Language.gd").apply()
    if OS.get_name() == "Android":
        _acquire_system_back()

func _exit_tree() -> void:
    _release_system_back()

# Recent focus owners, newest last, held weakly so freed menus never leak.
func _remember_focus(control: Control) -> void:
    if control == null or not is_ancestor_of(control):
        return
    for i in range(_focus_history.size() - 1, -1, -1):
        var known: Object = _focus_history[i].get_ref()
        if known == null or known == control:
            _focus_history.remove_at(i)
    _focus_history.append(weakref(control))
    while _focus_history.size() > FOCUS_HISTORY_LIMIT:
        _focus_history.pop_front()

# A hidden layer drops its focus; give it back to the newest remembered
# control that is still visible and focusable. Never steals live focus.
func _restore_focus_after_back() -> void:
    if not is_inside_tree():
        return
    var owner: Control = get_viewport().gui_get_focus_owner()
    if owner != null and owner.is_visible_in_tree():
        return
    for i in range(_focus_history.size() - 1, -1, -1):
        var control: Object = _focus_history[i].get_ref()
        if control is Control and is_ancestor_of(control) and control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
            control.grab_focus()
            return

func _acquire_system_back() -> void:
    if _system_back_owned or not is_inside_tree():
        return
    _system_back_previous_quit = get_tree().quit_on_go_back
    get_tree().quit_on_go_back = false
    _system_back_owned = true

func _release_system_back() -> void:
    if _system_back_owned:
        get_tree().quit_on_go_back = _system_back_previous_quit
        _system_back_owned = false
    _system_back_queued = false

func _notification(what: int) -> void:
    if what != NOTIFICATION_WM_GO_BACK_REQUEST or not _system_back_owned or _system_back_queued:
        return
    # Do not alter visibility during the native window notification or
    # dispatch two routes for repeated requests before the deferred call.
    _system_back_queued = true
    call_deferred("_dispatch_system_back")

func _dispatch_system_back() -> void:
    _system_back_queued = false
    if not _system_back_owned or not is_inside_tree() or is_queued_for_deletion() or not is_node_ready():
        return
    _route_system_back()

func _route_system_back() -> void:
    if is_instance_valid(AdBreak.shown):
        AdBreak.shown.go_back()
        return
    if _startup_navigation_pending or not is_instance_valid(board):
        return
    # U2 #1857: Back closes one layer; afterwards focus returns to the
    # control that was focused before that layer (usually its opener).
    call_deferred("_restore_focus_after_back")
    # A modal always consumes Back. No confirmation signal is emitted.
    if is_instance_valid(new_game_dialog) and new_game_dialog.visible:
        new_game_dialog.hide()
        new_game_dialog.canceled.emit()
    elif is_instance_valid(faction_gallery) and faction_gallery.visible:
        faction_gallery.hide()
    elif is_instance_valid(command_menu) and command_menu.command_confirm_exit.visible:
        command_menu.command_confirm_exit.get_cancel_button().pressed.emit()
    elif is_instance_valid(command_menu) and command_menu.surrender_confirm_dialog.visible:
        command_menu.surrender_confirm_dialog.get_cancel_button().pressed.emit()
    elif is_instance_valid(command_menu) and command_menu.production_confirm_dialog.visible:
        command_menu.production_confirm_dialog.get_cancel_button().pressed.emit()
    elif home_menu.is_exit_confirmation_open():
        home_menu.request_system_back()
    elif is_instance_valid(unit_art_gallery) and unit_art_gallery.is_visible_in_tree():
        _close_arsenal_screen()
    elif faction_selector.is_visible_in_tree():
        _cancel_faction_selection()
    elif skirmish_setup.is_visible_in_tree():
        if is_instance_valid(skirmish_setup.map_editor):
            skirmish_setup.map_editor.request_back()
        else:
            _back_from_skirmish()
    elif saved_matches_menu.is_visible_in_tree():
        saved_matches_menu.request_system_back()
    elif story_chapter_menu.is_visible_in_tree():
        story_chapter_menu.request_system_back()
    elif home_settings_menu.is_visible_in_tree():
        _close_settings_from_home()
    elif home_credits_menu.is_visible_in_tree():
        _close_credits_from_home()
    elif lan_screen.is_visible_in_tree():
        lan_screen.request_back()
    elif home_menu.is_visible_in_tree():
        home_menu.request_system_back()
    elif results_panel.is_visible_in_tree():
        _close_results_screen()
    elif objectives_panel.is_visible_in_tree():
        _close_objectives_radar()
    elif command_menu.is_visible_in_tree():
        _close_command_menu()
    elif is_instance_valid(battle_3d_view) and battle_3d_view.is_visible_in_tree():
        # A pending 3D order consumes Back before navigation. A foreign
        # 2D order remains owned by its originating view.
        if not battle_3d_view.cancel_owned_order_for_system_back():
            if _default_live_3d:
                # There is no other board to go back to: the same as the menu button.
                battle_3d_view._open_3d_command_center()
            else:
                _close_live_3d_for_navigation()
    elif is_instance_valid(unit_detail_panel) and unit_detail_panel.is_visible_in_tree():
        _close_unit_detail()
    elif is_instance_valid(building_info_panel) and building_info_panel.is_visible_in_tree():
        _close_building_info()
    elif not board.pending_order.is_empty():
        _cancel_prepared_order()
    elif board.compare_mode:
        _toggle_destination_comparison()
    elif not board.selected_id.is_empty() or not board.inspected_enemy_id.is_empty() or board.selected_factory_pos != Vector2i(-1,-1) or board.inspected_cell != Vector2i(-1,-1):
        _cancel_selection()
    else:
        # From an idle tactical map, open the existing command centre;
        # saving, returning home and exiting remain separate deliberate actions.
        _open_command_menu()

func _ready() -> void:
    # Install the same game-grade visual language on all native Godot menus,
    # so opening a submenu no longer falls back to developer-theme widgets.
    theme = GameUiTheme.create_theme()
    FramePace.begin()
    get_viewport().gui_focus_changed.connect(_remember_focus)
    if BattleViewMode.interface_size() > 0:
        BattleViewMode.apply_interface_size(get_window())
    # Swipe-to-scroll for every menu (touch only; see TouchScrollAssist).
    add_child.call_deferred(TouchScrollAssist.new())
    var backdrop := ColorRect.new()
    backdrop.color = Color(0.065, 0.082, 0.101)
    backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(backdrop)

    main_layout = BoxContainer.new()
    main_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    main_layout.add_theme_constant_override("separation", 6)
    add_child(main_layout)

    # A dedicated board region uses the entire available height on landscape.
    board_holder = MarginContainer.new()
    board_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    board_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
    for edge in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
        board_holder.add_theme_constant_override(edge, 8)
    main_layout.add_child(board_holder)

    board = BoardScript.new()
    board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    board.size_flags_vertical = Control.SIZE_EXPAND_FILL
    board.custom_minimum_size = Vector2(240, 220)
    board_holder.add_child(board)
    board.require_order_confirmation = true
    # Only the real scene restores saved progress. Detached board tests start fresh.
    board.autosave_enabled = true
    board.ai_background = BattleViewMode.always_3d()
    board.quick_show = board.ai_background
    board.resume_autosave()
    _build_battle_hud()
    _install_building_info_panel()
    _install_unit_detail_panel()

    sidebar = PanelContainer.new()
    sidebar.size_flags_horizontal = Control.SIZE_FILL
    sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
    var side_style := StyleBoxFlat.new()
    side_style.bg_color = Color("#0B1B2A")
    side_style.border_color = GameUiTheme.EDGE_BRIGHT
    side_style.border_width_left = 2
    side_style.shadow_color = Color(0,0,0,0.35)
    side_style.shadow_size = 8
    side_style.content_margin_left = 18
    side_style.content_margin_right = 18
    side_style.content_margin_top = 14
    side_style.content_margin_bottom = 14
    sidebar.add_theme_stylebox_override("panel", side_style)
    main_layout.add_child(sidebar)

    var scroll := ScrollContainer.new()
    scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    sidebar.add_child(scroll)

    var panel := VBoxContainer.new()
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    panel.add_theme_constant_override("separation", 9)
    scroll.add_child(panel)

    var heading := Label.new()
    heading.text = "TARVOKA"
    heading.add_theme_font_size_override("font_size", 27)
    heading.add_theme_color_override("font_color", Color(0.95, 0.91, 0.71))
    panel.add_child(heading)
    commander_sidebar_strip = CommanderIdentityStrip.new()
    commander_sidebar_strip.name = "ComandantesEnCentroTactico"
    panel.add_child(commander_sidebar_strip)
    campaign_button = Button.new()
    campaign_button.text = "MODO HISTORIA · VER CAPÍTULOS"
    campaign_button.custom_minimum_size.y = 55
    campaign_button.tooltip_text = "Jugar o continuar Escudo compartido. Guardado separado de las batallas libres."
    campaign_button.pressed.connect(_open_story_selector)
    panel.add_child(campaign_button)
    command_menu_button = Button.new()
    command_menu_button.text = "CENTRO DE MANDO"
    command_menu_button.custom_minimum_size.y = 54
    command_menu_button.pressed.connect(_open_command_menu)
    panel.add_child(command_menu_button)
    objectives_button = Button.new()
    objectives_button.text = "OBJETIVOS Y ALERTAS"
    objectives_button.custom_minimum_size.y = 50
    objectives_button.tooltip_text = "Mostrar puntos estratégicos y unidades que requieren atención"
    objectives_button.pressed.connect(_open_objectives_radar)
    panel.add_child(objectives_button)
    sidebar_alerts_button = Button.new()
    sidebar_alerts_button.name = "PrioridadesTacticasLateral"
    sidebar_alerts_button.text = "ALERTAS TÁCTICAS"
    sidebar_alerts_button.custom_minimum_size.y = 48
    sidebar_alerts_button.tooltip_text = "Prioridades propias, instalaciones disponibles y objetivos observados"
    sidebar_alerts_button.pressed.connect(_open_tactical_alerts)
    panel.add_child(sidebar_alerts_button)
    sidebar_navigation_row = HBoxContainer.new()
    sidebar_navigation_row.name = "NavegacionRapidaLateral"
    sidebar_navigation_row.add_theme_constant_override("separation",6)
    panel.add_child(sidebar_navigation_row)
    sidebar_next_unit = Button.new()
    sidebar_next_unit.name = "SiguienteUnidadLateral"
    sidebar_next_unit.text = "SIGUIENTE"
    sidebar_next_unit.custom_minimum_size.y = 46
    sidebar_next_unit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    sidebar_next_unit.pressed.connect(_next_ready_unit)
    sidebar_navigation_row.add_child(sidebar_next_unit)
    sidebar_attention_unit = Button.new()
    sidebar_attention_unit.name = "SiguienteAlertaLateral"
    sidebar_attention_unit.text = "ATENCIÓN"
    sidebar_attention_unit.custom_minimum_size.y = 46
    sidebar_attention_unit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    sidebar_attention_unit.pressed.connect(_next_attention_unit)
    sidebar_navigation_row.add_child(sidebar_attention_unit)
    sidebar_threat_button = Button.new()
    sidebar_threat_button.name = "InteligenciaDeAmenazaLateral"
    sidebar_threat_button.text = "MOSTRAR AMENAZAS Y COBERTURA"
    sidebar_threat_button.custom_minimum_size.y = 46
    sidebar_threat_button.pressed.connect(_toggle_threat_preview)
    panel.add_child(sidebar_threat_button)
    sidebar_compare_button = Button.new()
    sidebar_compare_button.name = "CompararHastaTresDestinosLateral"
    sidebar_compare_button.text = "COMPARAR DESTINOS"
    sidebar_compare_button.custom_minimum_size.y = 46
    sidebar_compare_button.pressed.connect(_toggle_destination_comparison)
    panel.add_child(sidebar_compare_button)
    var camera_row := HBoxContainer.new()
    camera_row.add_theme_constant_override("separation",5)
    panel.add_child(camera_row)
    iso_view_button = Button.new()
    iso_view_button.text = "Vista isométrica"
    iso_view_button.custom_minimum_size.y = 46
    iso_view_button.tooltip_text = "Alternar el tablero clásico y el mapa isométrico"
    iso_view_button.pressed.connect(_toggle_isometric_view)
    # Keep controls separate so landscape sidebars down to ~300px never overflow.
    panel.add_child(iso_view_button)
    battle_3d_button = Button.new()
    battle_3d_button.name = "AbrirBatalla3DConBiomas"
    battle_3d_button.text = "MAPA 3D · 4 BIOMAS · JUGAR"
    battle_3d_button.tooltip_text = "Mapa tridimensional real; inspecciona casillas y confirma órdenes desde el motor táctico"
    battle_3d_button.custom_minimum_size.y = 51
    battle_3d_button.pressed.connect(_open_battle_3d)
    panel.add_child(battle_3d_button)
    battery_saver_button = Button.new()
    battery_saver_button.text = "Ahorro de batería: desactivado"
    battery_saver_button.custom_minimum_size.y = 43
    battery_saver_button.tooltip_text = "Calidad alta por defecto en Android; activa para reducir resolución, detalle distante y ambiente"
    battery_saver_button.pressed.connect(_toggle_battery_saver)
    panel.add_child(battery_saver_button)
    camera_zoom_out = Button.new()
    camera_zoom_out.text = "−"
    camera_zoom_out.tooltip_text = "Alejar mapa táctico"
    camera_zoom_out.custom_minimum_size = Vector2(48,46)
    camera_zoom_out.pressed.connect(func(): board.change_view_zoom(-1))
    camera_row.add_child(camera_zoom_out)
    camera_zoom_in = Button.new()
    camera_zoom_in.text = "+"
    camera_zoom_in.tooltip_text = "Acercar mapa táctico"
    camera_zoom_in.custom_minimum_size = Vector2(48,46)
    camera_zoom_in.pressed.connect(func(): board.change_view_zoom(1))
    camera_row.add_child(camera_zoom_in)
    camera_reset = Button.new()
    camera_reset.text = "Centrar cámara"
    camera_reset.custom_minimum_size.y = 46
    camera_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    camera_reset.pressed.connect(func(): board.reset_view_camera())
    camera_row.add_child(camera_reset)
    minimap_caption = Label.new()
    minimap_caption.text = "MINIMAPA · tocar para centrar"
    minimap_caption.add_theme_font_size_override("font_size",14)
    minimap_caption.add_theme_color_override("font_color",Color("#B8CED9"))
    minimap_caption.visible = false
    panel.add_child(minimap_caption)
    battle_minimap = MinimapScript.new()
    battle_minimap.custom_minimum_size = Vector2(220,138)
    battle_minimap.visible = false
    battle_minimap.call("set_board",board)
    panel.add_child(battle_minimap)
    # Read-only faction art gallery. Faction bonuses remain locked to v0.1.
    faction_gallery_button = Button.new()
    faction_gallery_button.text = "Ver las ocho facciones"
    faction_gallery_button.custom_minimum_size.y = 46
    faction_gallery_button.pressed.connect(_open_faction_gallery)
    panel.add_child(faction_gallery_button)
    faction_gallery = FactionGallery.new()
    add_child(faction_gallery)
    faction_gallery.visibility_changed.connect(_on_safe_dialog_visibility.bind(faction_gallery))
    unit_art_gallery_button = Button.new()
    unit_art_gallery_button.text = "Vista previa: todas las unidades"
    unit_art_gallery_button.custom_minimum_size.y = 46
    unit_art_gallery_button.pressed.connect(_open_unit_art_gallery)
    panel.add_child(unit_art_gallery_button)
    unit_art_gallery = UnitArtGallery.new()
    add_child(unit_art_gallery)
    unit_art_gallery.close_requested.connect(_close_arsenal_screen)

    status_label = Label.new()
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_label.add_theme_font_size_override("font_size", 20)
    panel.add_child(status_label)
    # Compact field status is deliberately fog-safe: hidden enemies stay hidden.
    battlefield_status = Label.new()
    battlefield_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    battlefield_status.add_theme_font_size_override("font_size", 17)
    battlefield_status.add_theme_color_override("font_color", Color(0.74, 0.88, 0.94))
    panel.add_child(battlefield_status)
    weather_status = Label.new()
    weather_status.name = "ClimaActualEnBatalla"
    weather_status.add_theme_font_size_override("font_size",15)
    weather_status.add_theme_color_override("font_color",Color("#B8D8EC"))
    panel.add_child(weather_status)
    relay_status = Label.new()
    relay_status.visible = board.state.has("control")
    relay_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    relay_status.add_theme_font_size_override("font_size", 17)
    relay_status.add_theme_color_override("font_color", Color(0.95, 0.80, 0.42))
    panel.add_child(relay_status)
    economy_status = Label.new()
    economy_status.visible = board.state.has("economy")
    economy_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    economy_status.add_theme_font_size_override("font_size", 18)
    economy_status.add_theme_color_override("font_color", Color(0.98,0.85,0.50))
    panel.add_child(economy_status)
    economy_event = Label.new()
    economy_event.visible = false
    economy_event.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    economy_event.add_theme_font_size_override("font_size", 17)
    economy_event.add_theme_color_override("font_color", Color(0.69,0.92,0.67))
    panel.add_child(economy_event)
    enemy_turn_label = Label.new()
    enemy_turn_label.visible = false
    enemy_turn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    enemy_turn_label.add_theme_font_size_override("font_size", 17)
    enemy_turn_label.add_theme_color_override("font_color", Color(0.70, 0.84, 0.97))
    panel.add_child(enemy_turn_label)
    autosave_alert = Label.new()
    autosave_alert.visible = false
    autosave_alert.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    autosave_alert.add_theme_font_size_override("font_size", 17)
    autosave_alert.add_theme_color_override("font_color", Color(1.0, 0.75, 0.35))
    panel.add_child(autosave_alert)

    # Always visible after a terminal result, without blocking the final board.
    result_banner = PanelContainer.new()
    result_banner.visible = false
    _result_style = StyleBoxFlat.new()
    _result_style.bg_color = Color(0.10, 0.32, 0.20)
    _result_style.content_margin_left = 14
    _result_style.content_margin_right = 14
    _result_style.content_margin_top = 13
    _result_style.content_margin_bottom = 13
    result_banner.add_theme_stylebox_override("panel", _result_style)
    panel.add_child(result_banner)
    var result_column := VBoxContainer.new()
    result_column.add_theme_constant_override("separation", 5)
    result_banner.add_child(result_column)
    result_title = Label.new()
    result_title.add_theme_font_size_override("font_size", 34)
    result_column.add_child(result_title)
    result_detail = Label.new()
    result_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    result_detail.add_theme_font_size_override("font_size", 17)
    result_column.add_child(result_detail)
    var details_button := Button.new()
    details_button.text = "Ver resultados completos"
    details_button.custom_minimum_size.y = 49
    details_button.pressed.connect(_open_results_screen)
    result_column.add_child(details_button)

    var unit_heading := Label.new()
    unit_heading.text = "UNIDAD Y ACCIONES"
    unit_heading.add_theme_font_size_override("font_size", 17)
    panel.add_child(unit_heading)

    inspection_title = Label.new()
    inspection_title.visible = false
    inspection_title.add_theme_font_size_override("font_size",20)
    inspection_title.add_theme_color_override("font_color",Color("#F5D982"))
    panel.add_child(inspection_title)
    sidebar_dossier = DossierView.new()
    sidebar_dossier.compact = false
    panel.add_child(sidebar_dossier)
    sidebar_site_actions = SiteActions.new()
    sidebar_site_actions.capturer_requested.connect(_locate_capture_unit)
    sidebar_site_actions.production_requested.connect(_open_site_production)
    panel.add_child(sidebar_site_actions)
    inspection_detail = Label.new()
    inspection_detail.visible = false
    inspection_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    inspection_detail.add_theme_font_size_override("font_size",16)
    panel.add_child(inspection_detail)

    unit_label = Label.new()
    unit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    unit_label.add_theme_font_size_override("font_size", 18)
    panel.add_child(unit_label)

    var legend := Label.new()
    legend.text = "AZUL: movimiento y costo\nROJO: objetivo y daño previsto\nBOSQUE 2 | MONTAÑA 3 | CARRETERA: vehículos 0.5 / infantería 1\nEDIFICIOS: color=propietario | $ ciudad | ! captura en curso · 20 puntos\nINSTALACIONES: + lista | - usada | $ sin fondos | x bloqueada"
    legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    legend.add_theme_font_size_override("font_size", 16)
    panel.add_child(legend)

    order_preview_label = Label.new()
    order_preview_label.visible = false
    order_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    order_preview_label.add_theme_font_size_override("font_size", 18)
    order_preview_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.45))
    panel.add_child(order_preview_label)
    sidebar_combat_preview = CombatPanel.new()
    panel.add_child(sidebar_combat_preview)

    end_button = Button.new()
    end_button.text = "Terminar turno"
    end_button.custom_minimum_size.y = 58
    end_button.add_theme_font_size_override("font_size", 20)
    end_button.pressed.connect(_end_turn)
    panel.add_child(end_button)

    resupply_button = Button.new()
    resupply_button.text = "Reabastecer unidad"
    resupply_button.custom_minimum_size.y = 52
    resupply_button.add_theme_font_size_override("font_size", 18)
    resupply_button.visible = false
    resupply_button.pressed.connect(_resupply_unit)
    panel.add_child(resupply_button)

    cancel_button = Button.new()
    cancel_button.text = "Cancelar selección"
    cancel_button.custom_minimum_size.y = 52
    cancel_button.add_theme_font_size_override("font_size", 18)
    cancel_button.pressed.connect(_cancel_selection)
    panel.add_child(cancel_button)

    confirm_button = Button.new()
    confirm_button.text = "Confirmar orden"
    confirm_button.custom_minimum_size.y = 56
    confirm_button.add_theme_font_size_override("font_size", 20)
    confirm_button.pressed.connect(_confirm_order)
    panel.add_child(confirm_button)
    sidebar_camp_button=Button.new()
    sidebar_camp_button.name="OrdenCampamentoClasico"
    sidebar_camp_button.custom_minimum_size.y=48
    sidebar_camp_button.pressed.connect(_prepare_contextual_camp)
    panel.add_child(sidebar_camp_button)
    sidebar_camp_button.hide()
    sidebar_target_button=_new_attack_target_button("ElegirObjetivoClasico")
    panel.add_child(sidebar_target_button)
    # Prevent accidental turn endings: confirm/cancel the pending order first.
    panel.move_child(confirm_button, end_button.get_index())
    panel.move_child(cancel_button, end_button.get_index())
    panel.move_child(sidebar_camp_button,confirm_button.get_index())
    panel.move_child(sidebar_target_button,confirm_button.get_index())
    # Keep action buttons on-screen before the longer legend on small devices.
    panel.move_child(legend, end_button.get_index() + 1)

    # Purchase controls are accessible below the combat action buttons
    # but do not exist as active actions in classical battles.
    factory_status = Label.new()
    factory_status.visible = false
    factory_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    factory_status.add_theme_font_size_override("font_size", 16)
    panel.add_child(factory_status)
    production_picker = OptionButton.new()
    production_picker.custom_minimum_size.y = 52
    production_picker.add_theme_font_size_override("font_size", 17)
    for i in range(Roles.ORDER.size()):
        var role: String = Roles.ORDER[i]
        production_picker.add_item("%s - %d créditos" % [Roles.label(role),Economy.cost(role)],i)
        production_picker.set_item_metadata(i, role)
    production_picker.select(0)
    production_picker.visible = false
    panel.add_child(production_picker)
    produce_button = Button.new()
    produce_button.text = "Producir unidad"
    produce_button.custom_minimum_size.y = 54
    produce_button.add_theme_font_size_override("font_size", 19)
    produce_button.visible = false
    produce_button.pressed.connect(_produce_unit)
    panel.add_child(produce_button)

    var saves := HBoxContainer.new()
    saves.add_theme_constant_override("separation", 6)
    panel.add_child(saves)
    var save_button := Button.new()
    save_button.text = "Guardar partida"
    save_button.custom_minimum_size.y = 52
    save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    save_button.add_theme_font_size_override("font_size", 15)
    save_button.pressed.connect(_save_game)
    saves.add_child(save_button)
    var load_button := Button.new()
    load_button.text = "Cargar partida"
    load_button.custom_minimum_size.y = 52
    load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    load_button.add_theme_font_size_override("font_size", 15)
    load_button.pressed.connect(_load_game)
    saves.add_child(load_button)

    var scenario_heading := Label.new()
    scenario_heading.text = "ESCENARIO PARA NUEVA PARTIDA"
    scenario_heading.add_theme_font_size_override("font_size", 16)
    panel.add_child(scenario_heading)
    scenario_picker = OptionButton.new()
    scenario_picker.custom_minimum_size.y = 54
    scenario_picker.add_theme_font_size_override("font_size", 17)
    for id in range(Scenarios.LABELS.size()):
        scenario_picker.add_item(Scenarios.label(id), id)
    scenario_picker.add_item(Scenarios.label(Scenarios.RANDOM_SCENARIO_ID), Scenarios.RANDOM_SCENARIO_ID)
    scenario_picker.add_item(Scenarios.label(Scenarios.GEOGRAPHIC_SCENARIO_ID), Scenarios.GEOGRAPHIC_SCENARIO_ID)
    scenario_picker.add_item(Scenarios.label(Scenarios.WORLD_SCENARIO_ID), Scenarios.WORLD_SCENARIO_ID)
    scenario_picker.select(board.current_scenario_id)
    panel.add_child(scenario_picker)
    var biome_heading := Label.new()
    biome_heading.text = "BIOMA DEL MAPA · APARIENCIA PERMANENTE"
    biome_heading.add_theme_font_size_override("font_size",16)
    panel.add_child(biome_heading)
    biome_picker = OptionButton.new()
    biome_picker.name = "SelectorBiomaV19"
    biome_picker.custom_minimum_size.y = 54
    biome_picker.add_item("Valle boscoso · templado",0)
    biome_picker.add_item("Nevado V19 · nieve y hielo",1)
    biome_picker.add_item("Cañón rocoso · montañas y tierra seca",2)
    biome_picker.add_item("Delta costero · humedal y litoral",3)
    biome_picker.add_item("Desierto · arena y dunas",4)
    biome_picker.add_item("Urbano · plazas y asfalto",5)
    biome_picker.add_item("Selva tropical · palmeras",6)
    biome_picker.add_item("Pantanos · barro y juncos",7)
    biome_picker.add_item("Archipiélagos · playas y litoral",8)
    biome_picker.select(Winter.index_for(board.state))
    panel.add_child(biome_picker)
    var biome_help := Label.new()
    biome_help.text = "El bioma es el paisaje. El clima de abajo controla movilidad y precipitaciones, independientemente."
    biome_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    biome_help.add_theme_font_size_override("font_size",14)
    panel.add_child(biome_help)
    var size_heading := Label.new()
    size_heading.text = "TAMAÑO DEL CAMPO DE BATALLA"
    size_heading.add_theme_font_size_override("font_size", 16)
    panel.add_child(size_heading)
    map_size_picker = OptionButton.new()
    map_size_picker.custom_minimum_size.y = 50
    var size_names := ["clásico","grande","estratégico","duelo corto","alianzas","guerra total"]
    for id in range(Scenarios.Rules.SIZES.size()):
        var dims: Vector2i = Scenarios.Rules.SIZES[id]
        map_size_picker.add_item("%d × %d — %s" % [dims.x,dims.y,size_names[id]],id)
    var current_dims: Vector2i = board.map_dimensions()
    map_size_picker.select(maxi(0,Scenarios.Rules.SIZES.find(current_dims)))
    panel.add_child(map_size_picker)

    var random_controls := HBoxContainer.new()
    random_controls.add_theme_constant_override("separation", 5)
    panel.add_child(random_controls)
    var map_seed_heading := Label.new()
    map_seed_heading.text = "Semilla"
    map_seed_heading.add_theme_font_size_override("font_size", 14)
    random_controls.add_child(map_seed_heading)
    map_seed_picker = SpinBox.new()
    map_seed_picker.min_value = Scenarios.MIN_SEED
    map_seed_picker.max_value = Scenarios.MAX_SEED
    map_seed_picker.step = 1
    map_seed_picker.value = int(board.state.get("map_seed", 12345))
    map_seed_picker.custom_minimum_size.x = 120
    map_seed_picker.custom_minimum_size.y = 46
    map_seed_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    map_seed_picker.tooltip_text = "La misma semilla crea exactamente el mismo mapa."
    random_controls.add_child(map_seed_picker)
    var new_seed_button := Button.new()
    new_seed_button.text = "Otra"
    new_seed_button.custom_minimum_size.y = 46
    new_seed_button.pressed.connect(_reroll_map_seed)
    random_controls.add_child(new_seed_button)
    var map_seed_help := Label.new()
    map_seed_help.text = "Elige mapa aleatorio y una semilla para jugar otro terreno o repetir uno anterior. Conserva las mismas bases y posiciones para ambos bandos."
    map_seed_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    map_seed_help.add_theme_font_size_override("font_size", 14)
    panel.add_child(map_seed_help)

    var first_heading := Label.new()
    first_heading.text = "QUIEN COMIENZA LA PARTIDA"
    first_heading.add_theme_font_size_override("font_size", 16)
    panel.add_child(first_heading)
    first_picker = OptionButton.new()
    first_picker.custom_minimum_size.y = 54
    first_picker.add_theme_font_size_override("font_size", 16)
    first_picker.add_item("Empiezas tú", 0)
    first_picker.add_item("Empieza el rival", 1)
    first_picker.select(0)
    panel.add_child(first_picker)
    var first_help := Label.new()
    first_help.text = "Para comprobar la justicia de un duelo, intercambia quien inicia al repetir la batalla. Las reglas y el presupuesto siguen siendo iguales."
    first_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    first_help.add_theme_font_size_override("font_size", 14)
    panel.add_child(first_help)

    var balance_heading := Label.new()
    balance_heading.text = "FUERZA INICIAL DEL ENEMIGO"
    balance_heading.add_theme_font_size_override("font_size", 16)
    panel.add_child(balance_heading)
    balance_picker = OptionButton.new()
    balance_picker.custom_minimum_size.y = 54
    balance_picker.add_theme_font_size_override("font_size", 16)
    balance_picker.add_item("Entrenamiento (8 PV, 4 ATQ)", 0)
    balance_picker.add_item("Simétrico (10 PV, 5 ATQ)", 1)
    balance_picker.select(1 if board.symmetric_setup else 0)
    panel.add_child(balance_picker)

    var roster_heading := Label.new()
    roster_heading.text = "FORMACIÓN DE UNIDADES"
    roster_heading.add_theme_font_size_override("font_size", 16)
    panel.add_child(roster_heading)
    roster_picker = OptionButton.new()
    roster_picker.custom_minimum_size.y = 54
    roster_picker.add_theme_font_size_override("font_size", 16)
    roster_picker.add_item("Clásico: solo soldados", 0)
    roster_picker.add_item("Básico: 5 clases y contramedidas", 1)
    roster_picker.add_item("Ejército moderno: todas las clases y bases", 2)
    roster_picker.add_item("Conquista: ciudades y bases por todo el mapa",Conquest.ROSTER_ID)
    roster_picker.select(Conquest.ROSTER_ID if board.state.get("economy",{}).get(Economy.CONQUEST_FIELD,false) else (2 if board.modern_roster else (1 if board.specialized_roster else 0)))
    panel.add_child(roster_picker)
    var roster_help := Label.new()
    roster_help.text = "Básico: cinco clases. Moderno: todas las clases terrestres, aéreas y navales; edificios de producción especializados y costa navegable."
    roster_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    roster_help.add_theme_font_size_override("font_size", 14)
    panel.add_child(roster_help)
    for old in [roster_heading,roster_picker,roster_help]:
        old.hide()

    var fog_heading := Label.new()
    fog_heading.text = "VISIBILIDAD DEL CAMPO"
    fog_heading.add_theme_font_size_override("font_size", 16)
    panel.add_child(fog_heading)
    fog_picker = OptionButton.new()
    fog_picker.custom_minimum_size.y = 54
    fog_picker.add_theme_font_size_override("font_size", 16)
    fog_picker.add_item("Mapa visible (clásico)", 0)
    fog_picker.add_item("Niebla y reconocimiento", 1)
    fog_picker.select(1 if board.state.get("fog_enabled", false) else 0)
    panel.add_child(fog_picker)
    var weather_heading := Label.new()
    weather_heading.text = "CONDICIONES CLIMÁTICAS"
    weather_heading.add_theme_font_size_override("font_size",16)
    panel.add_child(weather_heading)
    weather_picker = OptionButton.new()
    weather_picker.custom_minimum_size.y = 54
    weather_picker.add_item("Despejado · terreno seco",0)
    weather_picker.add_item("Lluvia · barro y adherencia",1)
    weather_picker.add_item("Nieve · hielo y suelo difícil",2)
    weather_picker.select(Weather.TYPES.find(Weather.from_state(board.state)))
    panel.add_child(weather_picker)
    weather_cycle_picker = OptionButton.new()
    weather_cycle_picker.name = "PronosticoMeteorologicoAvanzado"
    weather_cycle_picker.custom_minimum_size.y = 54
    weather_cycle_picker.add_item("Clima fijo (partida tradicional)",0)
    weather_cycle_picker.add_item("El clima cambia durante la batalla",1)
    weather_cycle_picker.select(1 if board.state.has("weather_cycle") else 0)
    panel.add_child(weather_cycle_picker)

    var fog_help := Label.new()
    fog_help.text = "Niebla: Guardia y otras clases ven 3 casillas, Francotirador y exploradores clásicos ven 5. Las montañas bloquean la vista; solo puedes atacar objetivos visibles."
    fog_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    fog_help.add_theme_font_size_override("font_size", 14)
    panel.add_child(fog_help)

    var relay_heading := Label.new()
    relay_heading.text = "OBJETIVO DE LA BATALLA"
    relay_heading.add_theme_font_size_override("font_size", 16)
    panel.add_child(relay_heading)
    relay_picker = OptionButton.new()
    relay_picker.custom_minimum_size.y = 54
    relay_picker.add_theme_font_size_override("font_size", 16)
    relay_picker.add_item("Eliminar al enemigo (clásico)", 0)
    relay_picker.add_item("Controlar relés y acumular señal", 1)
    relay_picker.select(1 if board.state.has("control") else 0)
    panel.add_child(relay_picker)

    var relay_help := Label.new()
    relay_help.text = "Los relés cambian de bando al finalizar el turno sobre ellos. Cada relé controlado produce 1 punto de señal por turno. Gana al llegar a 5."
    relay_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    relay_help.add_theme_font_size_override("font_size", 14)
    panel.add_child(relay_help)

    var urban_heading := Label.new()
    urban_heading.text = "ECONOMÍA Y PRODUCCIÓN"
    urban_heading.add_theme_font_size_override("font_size", 16)
    panel.add_child(urban_heading)
    economy_picker = OptionButton.new()
    economy_picker.custom_minimum_size.y = 54
    economy_picker.add_theme_font_size_override("font_size", 16)
    economy_picker.add_item("Sin economía (clásico)",0)
    economy_picker.add_item("Ciudades e instalaciones conquistables",1)
    economy_picker.select(1 if board.state.has("economy") else 0)
    panel.add_child(economy_picker)
    var urban_help := Label.new()
    urban_help.text = "Economía básica: 300 créditos, +100 por ciudad. Arsenal moderno: 2500 créditos, +250 por ciudad y bases especializadas. Infantería captura; selecciona instalaciones propias para comprar."
    urban_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    urban_help.add_theme_font_size_override("font_size", 14)
    panel.add_child(urban_help)

    var restart_button := Button.new()
    restart_button.text = "Nueva partida"
    restart_button.custom_minimum_size.y = 52
    restart_button.add_theme_font_size_override("font_size", 18)
    restart_button.pressed.connect(_restart_complete)
    panel.add_child(restart_button)
    _polish_battle_sidebar(panel,heading,camera_row,unit_heading)

    new_game_dialog = ConfirmationDialog.new()
    new_game_dialog.title = "Comenzar nueva partida"
    new_game_dialog.dialog_text = "Se reemplazará el autoguardado. Tu partida manual se conservará. ¿Continuar?"
    GameUiTheme.style_confirmation(new_game_dialog,"EMPEZAR","Cancelar")
    new_game_dialog.confirmed.connect(_confirm_new_game)
    new_game_dialog.canceled.connect(func():
        _pending_visual_factions.clear()
        _pending_local_map.clear())
    var shade := ColorRect.new()
    shade.name = "FondoConfirmacionPartida"
    shade.color = Color(0.0,0.02,0.05,0.62)
    shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    shade.hide()
    add_child(shade)
    new_game_dialog.visibility_changed.connect(func():
        if is_instance_valid(shade):
            shade.visible = new_game_dialog.visible
            if shade.visible:
                shade.move_to_front())
    add_child(new_game_dialog)
    new_game_dialog.visibility_changed.connect(_on_safe_dialog_visibility.bind(new_game_dialog))

    command_menu = CommandMenu.new()
    add_child(command_menu)
    command_menu.close_requested.connect(_close_command_menu)
    command_menu.visibility_changed.connect(_on_safe_command_visibility)
    for dialog in [command_menu.command_confirm_exit,command_menu.surrender_confirm_dialog,command_menu.production_confirm_dialog]:
        dialog.visibility_changed.connect(_on_safe_dialog_visibility.bind(dialog))
    command_menu.save_requested.connect(_save_from_command)
    command_menu.save_elsewhere_requested.connect(_open_saved_matches_from_battle.bind(true))
    command_menu.load_requested.connect(_open_saved_matches_from_battle.bind(false))
    command_menu.new_battle_requested.connect(_prepare_skirmish)
    command_menu.campaign_requested.connect(_open_campaign)
    command_menu.battery_requested.connect(_toggle_battery_saver)
    command_menu.ai_speed_requested.connect(_toggle_ai_speed)
    command_menu.minimap_requested.connect(_toggle_minimap)
    command_menu.full_screen_requested.connect(_toggle_full_screen_battle)
    command_menu.ranges_requested.connect(_toggle_view_option.bind("ranges"))
    command_menu.fps_requested.connect(_toggle_view_option.bind("fps"))
    command_menu.graphics_changed.connect(_on_graphics_changed)
    command_menu.inspect_unit_requested.connect(_focus_command_unit)
    command_menu.purchase_requested.connect(_purchase_command_unit)
    command_menu.home_requested.connect(_show_home_menu)
    command_menu.surrender_requested.connect(_surrender_battle)
    command_menu.objectives_requested.connect(_open_objectives_radar)

    # The backdrop is translucent so the map remains visible, but it stops
    # battlefield taps and end-turn shortcuts while the drawer is open.
    objectives_scrim = ColorRect.new()
    objectives_scrim.color = Color(0.0,0.015,0.035,0.20)
    objectives_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
    objectives_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(objectives_scrim)
    objectives_scrim.hide()
    objectives_panel = ObjectivesPanel.new()
    add_child(objectives_panel)
    objectives_panel.close_requested.connect(_close_objectives_radar)
    objectives_panel.visibility_changed.connect(_on_safe_partial_visibility)
    objectives_panel.locate_site_requested.connect(_locate_objective_site)
    objectives_panel.locate_unit_requested.connect(_locate_objective_unit)

    results_scrim = ColorRect.new()
    results_scrim.color = Color(0.005,0.015,0.025,0.48)
    results_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
    results_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(results_scrim)
    results_scrim.hide()
    results_panel = ResultsPanel.new()
    add_child(results_panel)
    results_panel.map_requested.connect(_close_results_screen)
    results_panel.visibility_changed.connect(_on_safe_partial_visibility)
    results_panel.new_battle_requested.connect(_results_new_battle)
    results_panel.home_requested.connect(_results_to_home)

    home_menu = HomeMenu.new()
    add_child(home_menu)
    home_menu._exit_dialog.visibility_changed.connect(_on_safe_dialog_visibility.bind(home_menu._exit_dialog))
    home_menu.continue_requested.connect(_continue_from_home)
    home_menu.quick_battle_requested.connect(_quick_battle)
    home_menu.visibility_changed.connect(_refresh_continue)
    _refresh_continue()
    home_menu.story_requested.connect(_open_story_selector)
    home_menu.skirmish_requested.connect(_prepare_skirmish)
    home_menu.arsenal_requested.connect(_open_arsenal_from_home)
    home_menu.settings_requested.connect(_open_settings_from_home)
    home_menu.academy_requested.connect(_open_academy_from_home)
    home_menu.saves_requested.connect(_open_saved_matches_from_home)
    home_menu.credits_requested.connect(_open_credits_from_home)

    home_settings_menu = SettingsHomeScreen.new()
    add_child(home_settings_menu)
    home_settings_menu.close_requested.connect(_close_settings_from_home)
    home_settings_menu.setting_requested.connect(_apply_home_setting)
    home_settings_menu.graphics_changed.connect(_on_graphics_changed)

    home_credits_menu = CreditsHomeScreen.new()
    add_child(home_credits_menu)
    home_credits_menu.close_requested.connect(_close_credits_from_home)

    lan_screen = LanScreen.new()
    add_child(lan_screen)
    home_menu.online_requested.connect(_open_lan_screen)
    lan_screen.back_requested.connect(_close_lan_screen)
    lan_screen.create_requested.connect(_create_lan_match)
    lan_screen.join_requested.connect(_join_lan_match)
    lan_screen.network_requested.connect(_next_lan_network)
    lan_screen.resume_requested.connect(_resume_lan_battle)
    lan_screen.leave_requested.connect(_leave_lan_match)
    lan_screen.restore_requested.connect(_restore_lan_match)
    lan_screen.begin_requested.connect(func(): lan_match.begin())
    lan_screen.seat_requested.connect(func(command: int): lan_match.choose(command))

    story_chapter_menu = StoryChapterMenu.new()
    add_child(story_chapter_menu)
    story_chapter_menu.back_requested.connect(_story_to_home)
    # Finish dispatching the touch before replacing its source scene.
    story_chapter_menu.play_chapter_requested.connect(_launch_story_chapter,CONNECT_DEFERRED)

    saved_matches_menu = SavedMatchesMenu.new()
    add_child(saved_matches_menu)
    saved_matches_menu.back_requested.connect(_back_from_saved_matches)
    saved_matches_menu.load_requested.connect(_load_saved_match)
    saved_matches_menu.save_requested.connect(_save_in_chosen_slot)
    saved_matches_menu.copied.connect(_after_copy)

    skirmish_setup = SkirmishSetup.new()
    add_child(skirmish_setup)
    skirmish_setup.back_requested.connect(_back_from_skirmish)
    skirmish_setup.start_requested.connect(_start_skirmish_setup)
    skirmish_setup.factions_requested.connect(_open_faction_selection)
    skirmish_setup.custom_map_requested.connect(_request_local_map)

    faction_selector = FactionSelection.new()
    add_child(faction_selector)
    faction_selector.back_requested.connect(_cancel_faction_selection)
    faction_selector.confirmed.connect(_confirm_faction_selection)

    # These eight full-screen opaque siblings own the viewport during menu
    # navigation. Partial tactical overlays (command/results/objectives)
    # intentionally are NOT included: their underlying battle stays visible.
    for screen: Control in _opaque_navigation_screens():
        screen.visibility_changed.connect(_sync_tactical_layout_visibility)
    _sync_tactical_layout_visibility()

    _bind_touch_feedback()
    get_viewport().size_changed.connect(_on_viewport_resized)
    layout_for_size(get_viewport_rect().size)
    _set_compact_hud(OS.has_feature("mobile"))
    # Restore only visual preferences. Defaults favor isometric/minimap on
    # Android and the classic view on desktop, without touching a battle save.
    var display: Dictionary = DisplayPrefs.load_config(OS.has_feature("mobile"))
    board.set_battery_saver(bool(display["battery_saver"]))
    board.set_ai_detailed(bool(display.get("ai_detailed",false)))
    board.set_isometric(bool(display["isometric"]) or _default_live_3d)
    _show_flat_board(not _default_live_3d)
    _minimap_preference = bool(display["minimap_enabled"])
    battery_saver_button.text = ("Ahorro de batería: activado" if board.battery_saver else "Ahorro de batería: desactivado")
    iso_view_button.text = "Vista clásica" if board.iso_enabled else "Vista isométrica"
    camera_reset.text = "Centrar isométrico" if board.iso_enabled else "Centrar cámara"
    _apply_minimap_visibility()
    call_deferred("_frame_camera_after_layout")
    if get_tree().has_meta("tarvoka_return_to_story"):
        var campaign_return = get_tree().get_meta("tarvoka_return_to_story")
        get_tree().remove_meta("tarvoka_return_to_story")
        _startup_navigation_pending = true
        call_deferred("_open_story_selector",campaign_return if campaign_return is int else 0)
    elif OS.has_feature("mobile"):
        _startup_navigation_pending = true
        call_deferred("_show_home_menu")
    set_process(true)
    _process(0.0)

# The overlay is a separate input layer on the board, never an overlay
# inside TouchBoard. Empty space passes through to the terrain below.
func _polish_battle_sidebar(panel: VBoxContainer, heading: Label, camera_row: HBoxContainer, unit_heading: Label) -> void:
    # Actual battle controls are grouped into readable instrument cards. All
    # existing references, permissions, handlers and data bindings are kept;
    # this is layout only, not a replacement UI that merely looks interactive.
    heading.text = "TARVOKA  /  CENTRO TÁCTICO"
    heading.add_theme_color_override("font_color",GameUiTheme.GOLD)
    heading.add_theme_font_size_override("font_size",24)

    polished_status_card = PanelContainer.new()
    polished_status_card.name = "SituacionTactica"
    polished_status_card.add_theme_stylebox_override("panel",GameUiTheme.box_style(Color("#122638"),GameUiTheme.EDGE_BRIGHT,10,12))
    panel.add_child(polished_status_card)
    var intel := VBoxContainer.new()
    intel.add_theme_constant_override("separation",5)
    polished_status_card.add_child(intel)
    var section := Label.new()
    section.text = "SITUACIÓN DE BATALLA"
    GameUiTheme.section(section)
    intel.add_child(section)
    for item in [status_label,economy_status,battlefield_status,weather_status,relay_status,economy_event,enemy_turn_label,autosave_alert]:
        item.reparent(intel,false)
    status_label.add_theme_font_size_override("font_size",19)
    battlefield_status.add_theme_font_size_override("font_size",15)
    economy_status.add_theme_font_size_override("font_size",16)

    minimap_shell = PanelContainer.new()
    minimap_shell.name = "NavegacionEstratégica"
    minimap_shell.add_theme_stylebox_override("panel",GameUiTheme.box_style(Color("#0F2635"),GameUiTheme.EDGE,10,10))
    panel.add_child(minimap_shell)
    var nav := VBoxContainer.new()
    nav.add_theme_constant_override("separation",5)
    minimap_shell.add_child(nav)
    minimap_caption.reparent(nav,false)
    battle_minimap.reparent(nav,false)
    minimap_caption.add_theme_color_override("font_color",GameUiTheme.GOLD)

    sidebar_compare_panel = DestinationComparisonPanel.new()
    sidebar_compare_panel.name = "AlternativasMovimientoLateral"
    sidebar_compare_panel.destination_chosen.connect(_prepare_compared_destination)
    panel.add_child(sidebar_compare_panel)

    polished_unit_card = PanelContainer.new()
    polished_unit_card.name = "FichaDeUnidad"
    polished_unit_card.add_theme_stylebox_override("panel",GameUiTheme.box_style(Color("#102332"),GameUiTheme.EDGE,10,11))
    panel.add_child(polished_unit_card)
    var dossier_column := VBoxContainer.new()
    dossier_column.add_theme_constant_override("separation",6)
    polished_unit_card.add_child(dossier_column)
    for widget in [unit_heading,inspection_title,sidebar_dossier,sidebar_site_actions,inspection_detail,unit_label,order_preview_label,sidebar_combat_preview]:
        widget.reparent(dossier_column,false)
    sidebar_move_risk_card = MoveRiskCard.new()
    sidebar_move_risk_card.name = "ComparacionDeMovimientoLateral"
    dossier_column.add_child(sidebar_move_risk_card)
    dossier_column.move_child(sidebar_move_risk_card,order_preview_label.get_index()+1)
    sidebar_tile_context = TileContextCard.new()
    sidebar_tile_context.name = "TerrenoYEdificiosExpanded"
    dossier_column.add_child(sidebar_tile_context)
    dossier_column.move_child(sidebar_tile_context,2)
    GameUiTheme.section(unit_heading)
    unit_heading.text = "INSPECCIÓN Y ÓRDENES"
    unit_label.add_theme_font_size_override("font_size",15)

    polished_actions_card = PanelContainer.new()
    polished_actions_card.name = "AccionesDeTurno"
    polished_actions_card.add_theme_stylebox_override("panel",GameUiTheme.box_style(Color("#101E2E"),GameUiTheme.EDGE,10,10))
    panel.add_child(polished_actions_card)
    var orders := VBoxContainer.new()
    orders.add_theme_constant_override("separation",7)
    polished_actions_card.add_child(orders)
    var orders_title := Label.new()
    orders_title.text = "ACCIONES DISPONIBLES"
    GameUiTheme.section(orders_title)
    orders.add_child(orders_title)
    for widget in [sidebar_camp_button,sidebar_target_button,confirm_button,cancel_button,end_button,resupply_button, factory_status,production_picker,produce_button]:
        widget.reparent(orders,false)
    GameUiTheme.emphasize(confirm_button,"success")
    GameUiTheme.emphasize(end_button,"danger")
    GameUiTheme.emphasize(produce_button,"primary")
    GameUiTheme.emphasize(command_menu_button,"primary")
    GameUiTheme.emphasize(objectives_button,"secondary")

    # Frontload actual battle intelligence. Campaign, galleries and advanced
    # scenario controls remain accessible farther down the scroll but no
    # longer displace combat status and unit actions from the first viewport.
    var priority: Array = [heading,commander_sidebar_strip,polished_status_card,command_menu_button,objectives_button,
        sidebar_alerts_button,sidebar_navigation_row,sidebar_threat_button,sidebar_compare_button,sidebar_compare_panel,minimap_shell,polished_unit_card,polished_actions_card,result_banner,
        camera_row,iso_view_button,battery_saver_button]
    for index in range(priority.size()):
        panel.move_child(priority[index],index)
    minimap_shell.hide() # Main restores actual saved preference after menus exist.

func _build_battle_hud() -> void:
    battle_hud_overlay = Control.new()
    battle_hud_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    battle_hud_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    board_holder.add_child(battle_hud_overlay)

    battle_hud_commands = VBoxContainer.new()
    battle_hud_commands.mouse_filter = Control.MOUSE_FILTER_IGNORE
    battle_hud_commands.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    battle_hud_commands.add_theme_constant_override("separation",6)
    battle_hud_overlay.add_child(battle_hud_commands)

    var top_panel := PanelContainer.new()
    top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var top_style := StyleBoxFlat.new()
    top_style.bg_color = Color(0.035,0.060,0.083,0.88)
    top_style.content_margin_left = 9
    top_style.content_margin_right = 9 # Buttons have their own row on small phones.
    top_style.content_margin_top = 5
    top_style.content_margin_bottom = 5
    top_panel.add_theme_stylebox_override("panel",top_style)
    battle_hud_commands.add_child(top_panel)
    var title_row := VBoxContainer.new()
    title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top_panel.add_child(title_row)
    compact_status = Label.new()
    compact_status.add_theme_font_size_override("font_size",16)
    compact_status.add_theme_color_override("font_color",Color("#F5E6B1"))
    compact_status.clip_text = true
    title_row.add_child(compact_status)
    compact_turn_cue = Label.new()
    compact_turn_cue.name = "EstadoDeUnidadMovil"
    compact_turn_cue.clip_text = true
    compact_turn_cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
    compact_turn_cue.add_theme_font_size_override("font_size",12)
    compact_turn_cue.add_theme_color_override("font_color",Color("#75DFB0"))
    title_row.add_child(compact_turn_cue)
    compact_weather = Label.new()
    compact_weather.name = "ClimaEnHUDAndroid"
    compact_weather.add_theme_font_size_override("font_size",12)
    compact_weather.add_theme_color_override("font_color",Color("#B7E0EC"))
    compact_weather.mouse_filter = Control.MOUSE_FILTER_IGNORE
    title_row.add_child(compact_weather)
    commander_compact_strip = CommanderIdentityStrip.new()
    commander_compact_strip.compact = true
    commander_compact_strip.name = "ComandantesEnPantallaMovil"
    title_row.add_child(commander_compact_strip)
    compact_detail = Label.new()
    compact_detail.add_theme_font_size_override("font_size",14)
    compact_detail.add_theme_color_override("font_color",Color("#D9E6ED"))
    compact_detail.clip_text = true
    title_row.add_child(compact_detail)

    # Separate touch controls from status/commander portraits. Anchoring
    # three floating buttons over the top card clipped both names and art.
    compact_top_shortcuts = HBoxContainer.new()
    compact_top_shortcuts.mouse_filter = Control.MOUSE_FILTER_IGNORE
    compact_top_shortcuts.add_theme_constant_override("separation",5)
    battle_hud_commands.add_child(compact_top_shortcuts)

    var spacer := Control.new()
    spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
    battle_hud_commands.add_child(spacer)

    # Combat decisions use a dedicated preview, not a vague popup or
    # execution button. The actual shot still requires confirmation.
    compact_combat_preview = CombatPanel.new()
    compact_combat_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
    battle_hud_commands.add_child(compact_combat_preview)
    compact_compare_panel = DestinationComparisonPanel.new()
    compact_compare_panel.name = "AlternativasMovimientoMovil"
    compact_compare_panel.compact = true
    compact_compare_panel.destination_chosen.connect(_prepare_compared_destination)
    battle_hud_commands.add_child(compact_compare_panel)
    compact_move_risk_card = MoveRiskCard.new()
    compact_move_risk_card.name = "ComparacionDeMovimientoMovil"
    compact_move_risk_card.compact = true
    compact_move_risk_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
    battle_hud_commands.add_child(compact_move_risk_card)

    # Read-only context card: always below the battlefield and above actions.
    # Mouse events pass through it so pinch-zoom and map taps still work.
    compact_info_panel = PanelContainer.new()
    compact_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    compact_info_panel.visible = false
    var info_style := StyleBoxFlat.new()
    info_style.bg_color = Color(0.035,0.060,0.083,0.90)
    info_style.content_margin_left = 10
    info_style.content_margin_right = 10
    info_style.content_margin_top = 6
    info_style.content_margin_bottom = 6
    compact_info_panel.add_theme_stylebox_override("panel",info_style)
    battle_hud_commands.add_child(compact_info_panel)
    var info_column := VBoxContainer.new()
    info_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
    info_column.add_theme_constant_override("separation",3)
    compact_info_panel.add_child(info_column)
    compact_info_title = Label.new()
    compact_info_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    compact_info_title.add_theme_font_size_override("font_size",16)
    compact_info_title.add_theme_color_override("font_color",Color("#F5D982"))
    info_column.add_child(compact_info_title)
    compact_tile_context = TileContextCard.new()
    compact_tile_context.name = "TerrenoYEdificiosAndroid"
    compact_tile_context.compact = true
    info_column.add_child(compact_tile_context)
    compact_dossier = DossierView.new()
    compact_dossier.compact = true
    info_column.add_child(compact_dossier)
    compact_site_actions = SiteActions.new()
    compact_site_actions.capturer_requested.connect(_locate_capture_unit)
    compact_site_actions.production_requested.connect(_open_site_production)
    info_column.add_child(compact_site_actions)
    compact_info_body = Label.new()
    compact_info_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
    compact_info_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    compact_info_body.add_theme_font_size_override("font_size",14)
    info_column.add_child(compact_info_body)

    var bottom_panel := PanelContainer.new()
    bottom_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var bottom_style := StyleBoxFlat.new()
    bottom_style.bg_color = Color(0.035,0.060,0.083,0.90)
    bottom_style.content_margin_left = 6
    bottom_style.content_margin_right = 6
    bottom_style.content_margin_top = 6
    bottom_style.content_margin_bottom = 6
    bottom_panel.add_theme_stylebox_override("panel",bottom_style)
    battle_hud_commands.add_child(bottom_panel)
    var actions := HBoxContainer.new()
    actions.add_theme_constant_override("separation",5)
    actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var action_rows := VBoxContainer.new()
    action_rows.add_theme_constant_override("separation",4)
    bottom_panel.add_child(action_rows)
    action_rows.add_child(actions)

    compact_menu_button = Button.new()
    compact_menu_button.text = "Menú"
    compact_menu_button.custom_minimum_size.y = 48
    compact_menu_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_menu_button.pressed.connect(_open_command_menu)
    actions.add_child(compact_menu_button)

    compact_objectives_button = Button.new()
    compact_objectives_button.text = "Objetivos"
    compact_objectives_button.custom_minimum_size.y = 48
    compact_objectives_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_objectives_button.pressed.connect(_open_objectives_radar)
    actions.add_child(compact_objectives_button)

    compact_cancel = Button.new()
    compact_cancel.text = "Cancelar"
    compact_cancel.custom_minimum_size.y = 48
    compact_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_cancel.pressed.connect(_cancel_selection)
    actions.add_child(compact_cancel)

    compact_confirm = Button.new()
    compact_confirm.text = "Confirmar"
    compact_confirm.custom_minimum_size.y = 48
    compact_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_confirm.pressed.connect(_confirm_order)
    actions.add_child(compact_confirm)

    # Mobile supply must be reachable without opening the hidden desktop sidebar.
    compact_resupply = Button.new()
    compact_resupply.text = "Cargar"
    compact_resupply.custom_minimum_size.y = 48
    compact_resupply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_resupply.visible = false
    compact_resupply.pressed.connect(_resupply_unit)
    actions.add_child(compact_resupply)

    compact_end_turn = Button.new()
    compact_end_turn.text = "Fin turno"
    compact_end_turn.custom_minimum_size.y = 48
    compact_end_turn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_end_turn.pressed.connect(_end_turn)
    actions.add_child(compact_end_turn)
    # Split actions into two touch rows, without hiding or removing any
    # existing callbacks. A single 6-button row clipped "Fin turno" on phones.
    var other_actions := HBoxContainer.new()
    other_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
    other_actions.add_theme_constant_override("separation",5)
    action_rows.add_child(other_actions)
    compact_target_button=_new_attack_target_button("ElegirObjetivoMovil")
    action_rows.add_child(compact_target_button)
    for shortcut in [compact_menu_button,compact_objectives_button,compact_resupply]:
        shortcut.reparent(other_actions,false)
    compact_compare_button = Button.new()
    compact_compare_button.name = "CompararHastaTresDestinosMovil"
    compact_compare_button.text = "Comparar"
    compact_compare_button.custom_minimum_size.y = 48
    compact_compare_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_compare_button.pressed.connect(_toggle_destination_comparison)
    other_actions.add_child(compact_compare_button)
    # Strong hierarchy: order confirmation is the positive command;
    # finishing a turn stays distinct and visually cautionary.
    GameUiTheme.emphasize(compact_confirm,"success")
    GameUiTheme.emphasize(compact_end_turn,"danger")
    GameUiTheme.emphasize(compact_menu_button,"secondary")
    GameUiTheme.emphasize(compact_objectives_button,"primary")

    # Desktop/tablet battlefield: preserve the map as the protagonist while
    # exposing a true bottom command rail and a slim intelligence header.
    # Both surfaces use the SAME existing callbacks and authoritative guards.
    expanded_header = PanelContainer.new()
    expanded_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
    expanded_header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    expanded_header.offset_left = 12
    expanded_header.offset_right = -145
    expanded_header.offset_top = 8
    expanded_header.offset_bottom = 98
    expanded_header.add_theme_stylebox_override("panel",GameUiTheme.box_style(Color("#09263F"),GameUiTheme.EDGE_BRIGHT,6,9))
    battle_hud_overlay.add_child(expanded_header)
    var header_column := VBoxContainer.new()
    header_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
    header_column.add_theme_constant_override("separation",3)
    expanded_header.add_child(header_column)
    expanded_summary = Label.new()
    expanded_summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
    expanded_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    expanded_summary.add_theme_font_size_override("font_size",15)
    expanded_summary.add_theme_color_override("font_color",GameUiTheme.TEXT)
    header_column.add_child(expanded_summary)
    expanded_turn_cue = Label.new()
    expanded_turn_cue.name = "EstadoDeUnidadExpandido"
    expanded_turn_cue.clip_text = true
    expanded_turn_cue.mouse_filter = Control.MOUSE_FILTER_IGNORE
    expanded_turn_cue.add_theme_font_size_override("font_size",13)
    var alert_header_row := HBoxContainer.new()
    alert_header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    alert_header_row.add_theme_constant_override("separation",8)
    header_column.add_child(alert_header_row)
    expanded_turn_cue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    alert_header_row.add_child(expanded_turn_cue)
    expanded_alerts_button = Button.new()
    expanded_alerts_button.name = "PrioridadesTacticasExpandido"
    expanded_alerts_button.text = "Alertas"
    expanded_alerts_button.custom_minimum_size = Vector2(126,40)
    expanded_alerts_button.pressed.connect(_open_tactical_alerts)
    alert_header_row.add_child(expanded_alerts_button)
    expanded_threat_button = Button.new()
    expanded_threat_button.name = "InteligenciaDeAmenazaExpandida"
    expanded_threat_button.text = "Riesgo"
    expanded_threat_button.custom_minimum_size = Vector2(108,40)
    expanded_threat_button.pressed.connect(_toggle_threat_preview)
    alert_header_row.add_child(expanded_threat_button)
    expanded_compare_button = Button.new()
    expanded_compare_button.name = "CompararHastaTresDestinosExpandido"
    expanded_compare_button.text = "Comparar"
    expanded_compare_button.custom_minimum_size = Vector2(112,40)
    expanded_compare_button.pressed.connect(_toggle_destination_comparison)
    alert_header_row.add_child(expanded_compare_button)

    expanded_actions = PanelContainer.new()
    expanded_actions.mouse_filter = Control.MOUSE_FILTER_PASS
    expanded_actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    expanded_actions.offset_left = 12
    expanded_actions.offset_right = -12
    expanded_actions.offset_top = -73
    expanded_actions.offset_bottom = -9
    expanded_actions.add_theme_stylebox_override("panel",GameUiTheme.box_style(Color("#09263F"),GameUiTheme.EDGE_BRIGHT,8,10))
    battle_hud_overlay.add_child(expanded_actions)
    var tactical_rail := HBoxContainer.new()
    tactical_rail.add_theme_constant_override("separation",6)
    expanded_actions.add_child(tactical_rail)
    for definition in [
        ["≡  MANDO",Callable(self,"_open_command_menu")],
        ["⌖  OBJETIVOS",Callable(self,"_open_objectives_radar")]
    ]:
        var shortcut := Button.new()
        shortcut.text = str(definition[0])
        shortcut.custom_minimum_size.y = 48
        shortcut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        shortcut.pressed.connect(definition[1])
        tactical_rail.add_child(shortcut)
    expanded_cancel = Button.new()
    expanded_cancel.text = "CANCELAR"
    expanded_cancel.custom_minimum_size.y = 48
    expanded_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    expanded_cancel.pressed.connect(_cancel_selection)
    tactical_rail.add_child(expanded_cancel)
    expanded_confirm = Button.new()
    expanded_confirm.text = "CONFIRMAR"
    expanded_confirm.custom_minimum_size.y = 48
    expanded_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    expanded_confirm.pressed.connect(_confirm_order)
    GameUiTheme.emphasize(expanded_confirm,"success")
    tactical_rail.add_child(expanded_confirm)
    expanded_target_button=_new_attack_target_button("ElegirObjetivoAmpliado")
    expanded_target_button.text="Otro objetivo"
    tactical_rail.add_child(expanded_target_button)
    expanded_end_turn = Button.new()
    expanded_end_turn.text = "FIN TURNO  »"
    expanded_end_turn.custom_minimum_size.y = 48
    expanded_end_turn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    expanded_end_turn.pressed.connect(_end_turn)
    GameUiTheme.emphasize(expanded_end_turn,"danger")
    tactical_rail.add_child(expanded_end_turn)

    battle_hud_toggle = Button.new()
    battle_hud_toggle.text = "Ampliar mapa"
    battle_hud_toggle.custom_minimum_size = Vector2(130,46)
    battle_hud_toggle.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    battle_hud_toggle.offset_left = -140
    battle_hud_toggle.offset_right = -6
    battle_hud_toggle.offset_top = 7
    battle_hud_toggle.offset_bottom = 53
    battle_hud_toggle.pressed.connect(_toggle_battle_hud)
    battle_hud_overlay.add_child(battle_hud_toggle)

    # A non-interactive turn announcement appears briefly over the battlefield.
    # No screen-wide scrim, no timer and no blocked taps.
    turn_banner = PanelContainer.new()
    turn_banner.name = "AvisoDeCambioDeTurno"
    turn_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
    turn_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
    turn_banner.offset_left = -205
    turn_banner.offset_right = 205
    turn_banner.offset_top = 129
    turn_banner.offset_bottom = 174
    turn_banner.add_theme_stylebox_override("panel",GameUiTheme.box_style(
        Color("#10283A"),GameUiTheme.GOLD,8,10))
    battle_hud_overlay.add_child(turn_banner)
    turn_banner_label = Label.new()
    turn_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    turn_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    turn_banner_label.add_theme_font_size_override("font_size",19)
    turn_banner.add_child(turn_banner_label)
    turn_banner.hide()

    # Separate responsive camera shortcut row avoids overlaying commander
    # portraits and the status label on narrow Android displays.
    compact_center = Button.new()
    compact_center.text = "Ejército"
    compact_center.custom_minimum_size.y = 44
    compact_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_center.pressed.connect(func(): board.frame_player_force())
    compact_top_shortcuts.add_child(compact_center)
    compact_iso = Button.new()
    compact_iso.text = "Vista"
    compact_iso.custom_minimum_size.y = 44
    compact_iso.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_iso.pressed.connect(_toggle_isometric_view)
    compact_top_shortcuts.add_child(compact_iso)
    compact_3d = Button.new()
    compact_3d.name = "Batalla3DMobile"
    compact_3d.text = "3D"
    compact_3d.custom_minimum_size.y = 44
    compact_3d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_3d.tooltip_text = "Abrir batalla 3D jugable con el bioma de esta partida"
    compact_3d.pressed.connect(_open_battle_3d)
    compact_top_shortcuts.add_child(compact_3d)
    compact_options_button = Button.new()
    compact_options_button.text = "Opciones"
    compact_options_button.custom_minimum_size.y = 44
    compact_options_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_options_button.pressed.connect(_toggle_battle_hud)
    compact_top_shortcuts.add_child(compact_options_button)
    compact_alerts_button = Button.new()
    compact_alerts_button.name = "PrioridadesTacticasMovil"
    compact_alerts_button.text = "Alertas"
    compact_alerts_button.custom_minimum_size.y = 44
    compact_alerts_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_alerts_button.pressed.connect(_open_tactical_alerts)
    compact_top_shortcuts.add_child(compact_alerts_button)
    compact_next_unit = Button.new()
    compact_next_unit.name = "SiguienteUnidadMovil"
    compact_next_unit.text = "Sig."
    compact_next_unit.custom_minimum_size.y = 44
    compact_next_unit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_next_unit.pressed.connect(_next_ready_unit)
    compact_top_shortcuts.add_child(compact_next_unit)
    compact_attention_unit = Button.new()
    compact_attention_unit.name = "SiguienteAlertaMovil"
    compact_attention_unit.text = "Atención"
    compact_attention_unit.custom_minimum_size.y = 44
    compact_attention_unit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_attention_unit.pressed.connect(_next_attention_unit)
    compact_top_shortcuts.add_child(compact_attention_unit)
    compact_threat_button = Button.new()
    compact_threat_button.name = "InteligenciaDeAmenazaMovil"
    compact_threat_button.text = "Riesgo"
    compact_threat_button.custom_minimum_size.y = 44
    compact_threat_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    compact_threat_button.pressed.connect(_toggle_threat_preview)
    compact_top_shortcuts.add_child(compact_threat_button)
    GameUiTheme.emphasize(compact_options_button,"primary")
    # This is the actual playable Godot battlefield: the map remains visible
    # while a slim top ribbon, fog-safe minimap and contextual hints float on it.
    immersive_battle_hud = ImmersiveHud.new()
    immersive_battle_hud.name = "PantallaDeBatallaV15"
    battle_hud_overlay.add_child(immersive_battle_hud)
    immersive_battle_hud.attach_board(board)
    immersive_battle_hud.menu_requested.connect(_open_command_menu)
    immersive_battle_hud.battle_3d_requested.connect(_open_battle_3d)
    immersive_battle_hud.expand_requested.connect(_toggle_battle_hud)
    immersive_battle_hud.objectives_requested.connect(_open_objectives_radar)
    immersive_battle_hud.cancel_order_requested.connect(_cancel_prepared_order)
    immersive_battle_hud.camp_action_requested.connect(_prepare_contextual_camp)
    immersive_battle_hud.attack_target_requested.connect(_cycle_attack_target)
    immersive_battle_hud.camp_confirm_requested.connect(_confirm_order)
    immersive_battle_hud.end_turn_requested.connect(_end_turn)
    immersive_battle_hud.zoom_requested.connect(
        func(step: int): board.change_view_zoom(step))
    immersive_battle_hud.center_requested.connect(
        func(): board.frame_player_force())
    immersive_battle_hud.resupply_requested.connect(_resupply_unit)
    immersive_battle_hud.undo_requested.connect(func(): board.undo_move())
    immersive_battle_hud.cargo_requested.connect(func(): board.use_cargo_action())
    immersive_battle_hud.unit_details_requested.connect(_open_unit_detail)
    # The active map-first HUD must own its actual comparison controls.
    # Keep the old command stack hidden; only move these two controls.
    compact_compare_button.reparent(immersive_battle_hud,false)
    compact_compare_panel.reparent(immersive_battle_hud,false)
    compact_compare_button.z_index = 5
    compact_compare_panel.z_index = 5
    compact_compare_button.hide()
    compact_compare_panel.hide()
    # Reuse the existing controls, signals and authority. The legacy
    # shortcut container is hidden by design, so it cannot host these.
    compact_tactical_shortcuts = GridContainer.new()
    compact_tactical_shortcuts.columns = 4
    compact_tactical_shortcuts.name = "AtajosTacticosEnMapa"
    compact_tactical_shortcuts.mouse_filter = Control.MOUSE_FILTER_IGNORE
    compact_tactical_shortcuts.add_theme_constant_override("h_separation",4)
    compact_tactical_shortcuts.add_theme_constant_override("v_separation",4)
    compact_tactical_shortcuts.z_index = 5
    immersive_battle_hud.add_child(compact_tactical_shortcuts)
    for button in [compact_next_unit,compact_attention_unit,compact_threat_button,compact_alerts_button]:
        button.reparent(compact_tactical_shortcuts,false)
        button.custom_minimum_size = Vector2(44,44)
        # Natural text width is part of the layout contract. On narrow
        # phones the entire row reflows rather than clipping counters.
        button.clip_text = false
        button.add_theme_font_size_override("font_size",12)
    compact_tactical_shortcuts.hide()
    immersive_battle_hud.resized.connect(_layout_compact_comparison)
    # The native containers may settle their actual size after a font,
    # order or orientation update; recompute against those real bounds.
    for chrome in [immersive_battle_hud.top_bar,immersive_battle_hud.radar_panel,immersive_battle_hud.camera_buttons,immersive_battle_hud.order_panel,immersive_battle_hud.unit_panel]:
        chrome.resized.connect(_layout_compact_tactical_shortcuts,CONNECT_DEFERRED)
    battle_hud_commands.hide()
    compact_center.hide()
    compact_iso.hide()
    expanded_header.show()
    expanded_actions.show()

# A site tap now opens a real Android/desktop building card above the map.
# The legacy compact info widgets are hidden by ImmersiveBattleHud on mobile;
# this card is a sibling of that HUD, so its button remains touchable.
func _install_building_info_panel() -> void:
    building_info_panel = BuildingInfoCard.new()
    building_info_panel.name = "MenuInformacionDeEdificio"
    battle_hud_overlay.add_child(building_info_panel)
    building_info_panel.z_index = 16
    building_info_panel.production_requested.connect(_open_site_production)
    building_info_panel.close_requested.connect(_close_building_info)
    battle_hud_overlay.resized.connect(_layout_building_info)
    building_info_panel.minimum_size_changed.connect(_layout_building_info)
    building_info_panel.hide()
    _layout_building_info()

# Use the actual overlay allocation after container margins and resize.
func _fit_inspection_card(panel: Control, width_fraction: float,
        min_width: float, max_width: float, max_height: float,
        preferred_top: float, preferred_bottom: float, align_bottom: bool) -> void:
    if battle_hud_overlay == null:
        return
    if is_instance_valid(immersive_battle_hud):
        var safe: Rect2 = immersive_battle_hud.safe_parent_rect()
        if safe.has_area():
            InspectionLayout.fit_in_rect(panel,safe,width_fraction,min_width,max_width,
                max_height,preferred_top,preferred_bottom,align_bottom)
            return
    InspectionLayout.fit(panel,battle_hud_overlay.size,width_fraction,min_width,max_width,
        max_height,preferred_top,preferred_bottom,align_bottom)

func _layout_building_info() -> void:
    _fit_inspection_card(building_info_panel,0.43,288.0,404.0,378.0,
        70.0,74.0 if battle_hud_compact else 82.0,true)

func _close_building_info() -> void:
    if building_info_panel == null:
        return
    _dismissed_building_cell = building_info_panel.site_pos
    building_info_panel.hide()

# The small unit card at the bottom left is now an accessible shortcut to
# the FULL, read-only current-unit dossier. This uses exactly the same
# authoritative game state as combat and resupply, never default placeholders.
func _install_unit_detail_panel() -> void:
    unit_detail_panel = FullUnitPanel.new()
    unit_detail_panel.name = "PantallaEstadisticasUnidad"
    battle_hud_overlay.add_child(unit_detail_panel)
    unit_detail_panel.z_index = 20
    unit_detail_panel.close_requested.connect(_close_unit_detail)
    battle_hud_overlay.resized.connect(_layout_unit_detail)
    unit_detail_panel.minimum_size_changed.connect(_layout_unit_detail)
    unit_detail_panel.hide()
    immersive_battle_hud.safe_layout_changed.connect(_relayout_safe_inspection_cards,CONNECT_DEFERRED)
    _layout_unit_detail()

func _relayout_safe_inspection_cards() -> void:
    _layout_building_info()
    _layout_unit_detail()

func _layout_unit_detail() -> void:
    _fit_inspection_card(unit_detail_panel,0.46,300.0,420.0,420.0,
        114.0,74.0,false)

func _open_unit_detail(unit_id: String) -> void:
    if board == null or not board.pending_order.is_empty() or _live_3d_covers_board():
        return
    if unit_id.is_empty() or unit_id != str(board.selected_id):
        return
    var viewer: int = 0 if board.ai_enabled else int(board.state.get("faction",-1))
    var info: Dictionary = FullUnitData.inspect(board.state,unit_id,viewer)
    if info.is_empty():
        return
    if building_info_panel != null:
        building_info_panel.hide()
    unit_detail_panel.bind_dossier(info)
    _layout_unit_detail()

func _close_unit_detail() -> void:
    if unit_detail_panel != null:
        unit_detail_panel.hide()

func _refresh_unit_detail() -> void:
    if unit_detail_panel == null or not unit_detail_panel.visible:
        return
    if board == null or not board.pending_order.is_empty() or (
            str(board.selected_id) != str(unit_detail_panel.inspected_id)):
        unit_detail_panel.hide()
        return
    var viewer: int = 0 if board.ai_enabled else int(board.state.get("faction",-1))
    var info: Dictionary = FullUnitData.inspect(board.state,str(board.selected_id),viewer)
    unit_detail_panel.bind_dossier(info)

func _set_compact_hud(compact: bool) -> void:
    battle_hud_compact = compact
    sidebar.visible = not compact
    # Previous vertically stacked developer HUD is kept for compatibility,
    # but replaced by the map-first floating battlefield in compact mode.
    battle_hud_commands.visible = false
    immersive_battle_hud.visible = compact
    compact_center.visible = compact
    compact_iso.visible = compact
    compact_options_button.visible = compact
    compact_alerts_button.visible = compact
    compact_next_unit.visible = compact
    compact_attention_unit.visible = compact
    compact_threat_button.visible = compact
    compact_top_shortcuts.visible = compact
    expanded_header.visible = not compact
    expanded_actions.visible = not compact
    battle_hud_toggle.visible = not compact
    battle_hud_toggle.text = "Ampliar mapa"
    layout_for_size(get_viewport_rect().size)
    if board != null and compact_compare_button != null:
        _update_comparison_buttons()

# Fit the comparison in the map space above the existing bottom actions.
# The compact list scrolls instead of expanding across those controls.
func _layout_compact_comparison() -> void:
    if not is_instance_valid(immersive_battle_hud) or not is_instance_valid(compact_compare_panel):
        return
    var dims: Vector2 = immersive_battle_hud.size
    compact_compare_button.position = Vector2(maxf(8.0,dims.x-118.0),65.0)
    compact_compare_button.size = Vector2(109.0,44.0)
    if dims.x >= 520.0:
        # Side by side with the toggle, clear of the minimap and bottom card.
        var panel_width: float = minf(390.0,dims.x-292.0)
        compact_compare_panel.position = Vector2(dims.x-panel_width-125.0,65.0)
        compact_compare_panel.size = Vector2(panel_width,maxf(100.0,dims.y-175.0))
    else:
        # Portrait: use the available width below the camera shortcuts.
        compact_compare_panel.position = Vector2(9.0,210.0)
        compact_compare_panel.size = Vector2(maxf(150.0,dims.x-18.0),maxf(100.0,dims.y-320.0))
    _layout_compact_tactical_shortcuts()

# Measure each natural button and try a four-column row first, then a
# two-column fallback. Use the actual occupied rectangles; the bottom
# unit card does not reserve the entire width of the battlefield.
func _tactical_shortcut_minimum(columns: int) -> Vector2:
    var widths: Array[float] = []
    var heights: Array[float] = []
    for child in compact_tactical_shortcuts.get_children():
        var button: Control = child as Control
        var index: int = button.get_index()
        var column: int = index % columns
        var row: int = index / columns
        if widths.size() <= column:
            widths.append(0.0)
        if heights.size() <= row:
            heights.append(0.0)
        var minimum: Vector2 = button.get_combined_minimum_size()
        widths[column] = maxf(widths[column],maxf(44.0,minimum.x))
        heights[row] = maxf(heights[row],maxf(44.0,minimum.y))
    var result := Vector2(4.0*(widths.size()-1),4.0*(heights.size()-1))
    for width in widths:
        result.x += width
    for height in heights:
        result.y += height
    return result

func _find_tactical_shortcut_slot(dims: Vector2, minimum: Vector2, obstacles: Array[Rect2]) -> Rect2:
    # Resized/visibility signals can arrive before the initial Control sort.
    # Never pass a negative or empty rectangle to Godot geometry methods.
    if not dims.is_finite() or not minimum.is_finite() or minimum.x <= 0.0 or minimum.y <= 0.0 or dims.x < minimum.x+18.0 or dims.y < minimum.y+18.0:
        return Rect2()
    var bounds := Rect2(Vector2(9,9),dims-Vector2(18,18))
    var xs: Array[float] = [bounds.position.x,bounds.end.x-minimum.x]
    var ys: Array[float] = [bounds.position.y,65.0]
    for obstacle in obstacles:
        xs.append(obstacle.end.x)
        xs.append(obstacle.position.x-minimum.x)
        ys.append(obstacle.end.y)
    xs.sort()
    ys.sort()
    # Earliest free horizontal band first. All possible free rectangles
    # have a top or left edge on a boundary or a blocking control.
    for y in ys:
        for x in xs:
            var candidate := Rect2(Vector2(x,y),minimum)
            if not bounds.encloses(candidate):
                continue
            var blocked := false
            for obstacle in obstacles:
                if candidate.intersects(obstacle):
                    blocked = true
                    break
            if not blocked:
                return candidate
    return Rect2()

func _layout_compact_tactical_shortcuts() -> void:
    if not is_instance_valid(compact_tactical_shortcuts) or not is_instance_valid(immersive_battle_hud) or board == null:
        return
    if not battle_hud_compact or board.compare_mode:
        compact_tactical_shortcuts.hide()
        return
    var hud: Control = immersive_battle_hud
    var obstacles: Array[Rect2] = []
    for chrome in [hud.top_bar,hud.radar_panel,hud.camera_buttons,hud.unit_panel,hud.idle_label,hud.end_turn_button,hud.supply_button,hud.order_panel,compact_compare_button]:
        if is_instance_valid(chrome) and chrome.visible:
            if chrome.position.is_finite() and chrome.size.is_finite() and chrome.size.x >= 0.0 and chrome.size.y >= 0.0:
                obstacles.append(Rect2(chrome.position,chrome.size).grow(5.0))
    for columns in [4,2]:
        var minimum: Vector2 = _tactical_shortcut_minimum(columns)
        var slot: Rect2 = _find_tactical_shortcut_slot(hud.size,minimum,obstacles)
        if slot.has_area():
            if compact_tactical_shortcuts.columns != columns:
                compact_tactical_shortcuts.columns = columns
            compact_tactical_shortcuts.position = slot.position
            compact_tactical_shortcuts.size = slot.size
            compact_tactical_shortcuts.show()
            return
    # On exceptionally small windows preserve cancellation and other
    # essential orders rather than overlaying them with optional controls.
    compact_tactical_shortcuts.hide()

func _toggle_battle_hud() -> void:
    var current_cell: Vector2i = board.screen_cell(board.size * 0.5)
    _set_compact_hud(not battle_hud_compact)
    call_deferred("_recenter_camera_after_layout",current_cell)

func _recenter_camera_after_layout(cell: Vector2i) -> void:
    if not board.focus_view_cell(cell):
        board.frame_player_force()

func _frame_camera_after_layout() -> void:
    if board != null and not board.frame_small_map():
        board.frame_player_force()

# The pure sizing entry point is called on both initial layout and resize.
# It also enables reproducible portrait/landscape checks in headless Godot CI.
func layout_for_size(view_size: Vector2) -> void:
    if main_layout == null or sidebar == null or board_holder == null:
        return
    var portrait := view_size.y > view_size.x * 1.12
    # Five-command action rail belongs to the large-screen battlefield only.
    # The phone's compact HUD has its own touch-sized controls; never cram a
    # five-button desktop rail into 320–700px portrait board widths.
    if expanded_actions != null:
        expanded_actions.visible = not battle_hud_compact and view_size.x >= 760.0
    if expanded_header != null:
        expanded_header.visible = not battle_hud_compact and view_size.x >= 760.0
    main_layout.vertical = portrait
    if portrait:
        sidebar.custom_minimum_size = Vector2(0, 220)
        board_holder.custom_minimum_size = Vector2(0, clampf(view_size.y * 0.54, 245.0, 660.0))
    else:
        sidebar.custom_minimum_size = Vector2(clampf(view_size.x * 0.31, 300.0, 490.0), 0)
        board_holder.custom_minimum_size = Vector2(255, 0)
    if immersive_battle_hud != null:
        immersive_battle_hud.reflow_for_size(view_size)
    _layout_building_info()
    _layout_unit_detail()
    _layout_compact_comparison()

func _on_viewport_resized() -> void:
    _menu_safe_native_raw = ""
    _invalidate_safe_command_receipt()
    # Camera offsets from the previous orientation can place the entire
    # battlefield off screen after rotating Android or resizing a window.
    var previous_center: Vector2i = board.screen_cell(board.size * 0.5) if board != null else Vector2i(-1,-1)
    layout_for_size(get_viewport_rect().size)
    if _menu_safe_viewport.has_area():
        _menu_safe_poll_remaining = 0.0
        _menu_safe_last_receipt = ""
        call_deferred("_apply_cached_safe_menus")
    if board != null:
        if board.map_dimensions().x <= 12 and board.map_dimensions().y <= 10:
            call_deferred("_frame_camera_after_layout")
        else:
            call_deferred("_recenter_camera_after_layout",previous_center)

# Single canonical key for Main's tactical refresh and the independent
# 3D lifecycle. Tests can force a real cache hit without copying its schema.
func _battle_summary_key()->int:
    return hash([board.state,board.ai_enabled,board._ai_running,board.telling(),
        board.campaign_locked,board.require_order_confirmation,
        board.selected_id,board.inspected_enemy_id,board.selected_factory_pos,
        board.inspected_cell,board.pending_order,board.threat_preview_enabled,
        board.compare_mode,board.compare_candidates,board.comparison_state_replaced()])

func _process(_delta: float) -> void:
    if board == null or status_label == null or unit_label == null:
        return
    if OS.has_feature("android") and is_instance_valid(main_layout) and (not main_layout.visible or (is_instance_valid(command_menu) and command_menu.is_visible_in_tree()) or _has_visible_safe_partial() or _has_visible_safe_dialog()):
        _menu_safe_poll_remaining -= _delta
        if _menu_safe_poll_remaining <= 0.0:
            _menu_safe_poll_remaining = 0.25
            _poll_menu_safe_area()
    # The previous implementation recalculated Dijkstra movement ranges on
    # every rendered frame (~60 times/second), even with no player input.
    # A battle-state snapshot hash updates the tactical summary only on change.
    var summary_key: int = _battle_summary_key()
    if _resume_default_3d_after_overlay:
        _prepare_default_battle_3d()
    elif is_instance_valid(_battle_loading) and _battle_loading.visible:
        if _battle_loading.revealing() and _live_3d_covers_board():
            _battle_loading.step_reveal()
        else:
            _battle_loading.finish()
    # A drawer can be opened under a temporary lock between Main frames.
    # Its authority must recover even if the canonical key returns to its
    # previous value. This is a cheap boolean update, not a data rebuild.
    if is_instance_valid(objectives_panel) and objectives_panel.visible:
        objectives_panel._set_navigation_allowed(_site_navigation_context_available())
    if is_instance_valid(command_menu) and command_menu.visible:
        command_menu.sync_live(summary_key)
    # The player plays in 3D and never sees the panels of the flat board:
    # writing them again after every touch took longer than drawing the battle.
    var flat: bool = battle_hud_overlay.modulate.a > 0.0
    var minimap_key: int = hash([summary_key,board.iso_enabled,board.iso_zoom,board.iso_pan,
        board.view_zoom,board.view_pan,board.size,board.map_dimensions(),board.battery_saver])
    if flat and minimap_key != _minimap_view_key:
        _minimap_view_key = minimap_key
        if battle_minimap != null and board.iso_enabled:
            battle_minimap.queue_redraw()
        # The compact HUD has a separate radar in both camera modes.
        # Reuse the existing invalidation key, avoiding a second per-frame
        # state hash or rebuilding terrain solely because the camera moved.
        if immersive_battle_hud != null and immersive_battle_hud.radar != null:
            immersive_battle_hud.radar.queue_redraw()
    # A newly opened 3D view owns its own invalidation key. Never rely on
    # the previous match's Main summary cache to drive a live viewport.
    if is_instance_valid(battle_3d_view) and battle_3d_view.visible:
        battle_3d_view.sync_live_battle(hash([summary_key,board.battery_saver]))
    if summary_key != _objectives_key:
        _objectives_key = summary_key
        if objectives_panel != null and objectives_panel.visible:
            objectives_panel.refresh_from_state(board.state,_radar_viewer(),board.ai_enabled,_site_navigation_context_available())
    if flat and summary_key != _unit_summary_cache_key:
        _unit_summary_cache_key = summary_key
        _refresh_unit_detail()
        unit_summary_refresh_count += 1
        _refresh_legacy_resupply()
        _refresh_legacy_economy()
        if immersive_battle_hud != null:
            immersive_battle_hud.refresh_from_board()
        _refresh_camp_controls()
        _refresh_attack_target_controls()
        _power_cue()
        var readout: Dictionary = TurnReadout.snapshot(
            board.acting(),board.selected_id,board.pending_order,board.ai_enabled)
        var climate: String = Weather.from_state(board.state)
        var forecast: Dictionary = Weather.forecast(board.state)
        var conditions: String = (
            "Movilidad normal" if climate == Weather.CLEAR else
                ("Barro: ruedas fuera de carretera" if climate == Weather.RAIN else "Nieve: suelo difícil y hielo"))
        var ahead: String = " · Pronóstico: %s en %s" % [
            Weather.label(str(forecast["next"])),"1 turno" if int(forecast["remaining"]) == 1 else "%d turnos" % int(forecast["remaining"])] if bool(forecast["dynamic"]) else " · Clima fijo"
        _update_text(weather_status,"CLIMA · %s · %s%s" % [
            Weather.label(climate),conditions,ahead])
        _update_text(compact_weather,"CLIMA: %s%s" % [
            Weather.label(climate),
            " · %s en %dT" % [Weather.label(str(forecast["next"])),
                int(forecast["remaining"])] if bool(forecast["dynamic"]) else " · Fijo"])
        compact_weather.tooltip_text = "Pronóstico público para ambos bandos." if bool(forecast["dynamic"]) else "Clima fijo durante la batalla."
        var active_side: int = int(board.acting().get("faction",-1))
        if _last_turn_side == -2:
            _last_turn_side = active_side
        elif _last_turn_side != active_side:
            _last_turn_side = active_side
            if int(board.state.get("winner",-1)) == -1:
                _show_turn_banner(str(readout["title"])+" · "+str(readout["turn_text"]),
                    readout["tint"])
        var cue: String = str(readout["title"])+"  ·  "+str(readout["detail"])
        _update_text(compact_turn_cue,cue)
        compact_turn_cue.tooltip_text = cue
        compact_turn_cue.add_theme_color_override("font_color",readout["tint"])
        _update_text(expanded_turn_cue,cue)
        expanded_turn_cue.tooltip_text = cue
        expanded_turn_cue.add_theme_color_override("font_color",readout["tint"])
        # The broader HUD key includes selection and UI locks. The queue
        # data depends only on the match and its viewer, while the native
        # controls below still update their enabled states on every lock.
        _refresh_tactical_queue_data()
        var pending_count: int = int(_tactical_alerts_snapshot.get("total",0))
        var badge_text: String = "Alertas %d" % pending_count
        _update_alert_button(compact_alerts_button,badge_text,pending_count)
        _update_alert_button(expanded_alerts_button,badge_text,pending_count)
        _update_alert_button(sidebar_alerts_button,"ALERTAS TÁCTICAS · %d" % pending_count,pending_count)
        var ready_count: int = _quick_navigation_snapshot.get("ready",[]).size()
        var needs_count: int = _quick_navigation_snapshot.get("attention",[]).size()
        var can_navigate: bool = _navigation_context_available() and bool(_quick_navigation_snapshot.get("valid",false))
        _update_navigation_button(compact_next_unit,"Sig. %d" % ready_count,ready_count,can_navigate)
        _update_navigation_button(compact_attention_unit,"Atenc. %d" % needs_count,needs_count,can_navigate)
        _update_navigation_button(sidebar_next_unit,"SIGUIENTE · %d" % ready_count,ready_count,can_navigate)
        _update_navigation_button(sidebar_attention_unit,"ATENCIÓN · %d" % needs_count,needs_count,can_navigate)
        _update_threat_controls()
        var chosen_cells: Array[Vector2i] = board.comparison_cells()
        _destination_comparison_snapshot = DestinationComparison.compare(
            board.state,board.selected_id,chosen_cells,_radar_viewer(),board.ai_enabled)
        sidebar_compare_panel.bind_comparison(_destination_comparison_snapshot,board.compare_mode)
        compact_compare_panel.bind_comparison(_destination_comparison_snapshot,board.compare_mode)
        _update_comparison_buttons()
        # Source of truth is the current match, including restored saves.
        # Portrait ribbons remain presentation-only and fog-safe.
        commander_sidebar_strip.bind_state(board.state,board.ai_enabled)
        commander_compact_strip.bind_state(board.state,board.ai_enabled)
        _update_text(unit_label, board.selected_unit_summary())
        var viewer: int = 0 if board.ai_enabled else int(board.state.get("faction",0))
        var info: Dictionary = InspectorData.inspect(board.state,board.selected_id,board.inspected_enemy_id,
            board.selected_factory_pos,board.inspected_cell,viewer)
        var show_info: bool = str(info.get("kind","none")) != "none"
        inspection_title.visible = show_info
        inspection_detail.visible = show_info
        compact_info_panel.visible = show_info
        _update_text(inspection_title,str(info.get("title","")))
        _update_text(inspection_detail,str(info.get("body","")))
        _update_text(compact_info_title,str(info.get("title","")))
        _update_text(compact_info_body,str(info.get("body","")))
        var dossier: Dictionary = DossierData.inspect(board.state,board.selected_id,board.inspected_enemy_id,
            board.selected_factory_pos,board.inspected_cell,viewer)
        var dossier_side: Variant = dossier.get("faction")
        var dossier_tint: Color = Identity.color_for(board.state,dossier_side) if dossier_side is int and dossier_side in [0,1] else Color.WHITE
        sidebar_dossier.bind_dossier(dossier,dossier_tint)
        compact_dossier.bind_dossier(dossier,dossier_tint)
        # Only a real inspected tile gets the compact domain-cost card.
        # A selected unit or enemy always takes precedence over that tile.
        var context: Dictionary = {}
        if board.selected_id.is_empty() and board.inspected_enemy_id.is_empty():
            var cell: Vector2i = board.selected_factory_pos if board.selected_factory_pos != Vector2i(-1,-1) else board.inspected_cell
            context = TileContextData.snapshot(board.state,cell,viewer)
        sidebar_tile_context.bind_context(context)
        compact_tile_context.bind_context(context)
        var context_visible: bool = str(context.get("kind","none")) in ["terrain","building","unknown"]
        if context_visible:
            inspection_title.hide()
            inspection_detail.hide()
            compact_info_title.hide()
            compact_info_body.hide()
            # The new facts strip takes the place of the existing building
            # dossier instead of stacking duplicate cards on a 540px screen.
            if str(context.get("kind","none")) == "building":
                sidebar_dossier.hide()
                compact_dossier.hide()
        else:
            compact_info_title.visible = show_info
        var site_info: Dictionary = {}
        if str(context.get("kind","")) == "building" and board.pending_order.is_empty():
            var site_cell: Vector2i = board.selected_factory_pos if board.selected_factory_pos != Vector2i(-1,-1) else board.inspected_cell
            site_info = SiteInteraction.describe(board.state,site_cell,viewer)
        sidebar_site_actions.bind_site(site_info)
        compact_site_actions.bind_site(site_info)
        # The new building card is the actual visible Android entry point.
        # It uses the fog-filtered site description and never purchases on tap.
        if building_info_panel != null:
            # The live 3D view owns its own building card. This 2D card sits
            # in the HUD overlay with z_index 16, so it would be DRAWN above
            # the 3D view while its close button stays under it (Edwin, S23:
            # "aparece durante las partidas y no hay forma de cerrarlo").
            var site_visible: bool = bool(site_info.get("valid",false)) and (
                board.selected_id.is_empty() and board.inspected_enemy_id.is_empty()
                and not board.compare_mode) and not _live_3d_covers_board()
            var site_cell: Vector2i = site_info.get("pos",Vector2i(-1,-1))
            if not site_visible:
                building_info_panel.hide()
                _dismissed_building_cell = Vector2i(-1,-1)
            elif site_cell != _dismissed_building_cell and (
                    unit_detail_panel == null or not unit_detail_panel.visible):
                var can_open_catalog: bool = bool(site_info.get("production",false)) and (
                    int(board.state.get("winner",-1)) == -1) and (
                    Identity.Commands.at_the_controls(board.state,board.ai_enabled))
                building_info_panel.bind_site(site_info,can_open_catalog)
            else:
                building_info_panel.hide()
        # A context action receives taps; all unrelated map regions continue
        # forwarding touch/pinch to the tactical board.
        compact_info_panel.mouse_filter = Control.MOUSE_FILTER_PASS if compact_site_actions.visible else Control.MOUSE_FILTER_IGNORE
        var info_container: Control = compact_info_panel.get_child(0) as Control
        if info_container != null:
            info_container.mouse_filter = Control.MOUSE_FILTER_PASS if compact_site_actions.visible else Control.MOUSE_FILTER_IGNORE
        # Terrain and unknown cells keep the familiar descriptive text.
        # For units and buildings the graphical compact card replaces it,
        # rather than consuming a third of the map with duplicate details.
        compact_info_body.visible = not compact_dossier.visible and not context_visible
        var field_text: String = BattleReport.field_summary(board.state,_radar_viewer())
        if board.state.has("opening"):
            var remaining_orders: int = int(board.state["opening"]["limit"]) - int(board.state["opening"]["used"])
            field_text += "\nAPERTURA EQUILIBRADA: %d/%d órdenes restantes. Después, turnos normales." % [remaining_orders,int(board.state["opening"]["limit"])]
        _update_text(battlefield_status,field_text)
        # Reuse the shared HUD's fresh public quote. A pure forecast alone
        # cannot establish actor selection, viewer or current UI locks.
        var visible_order:Dictionary=board.pending_order if _public_pending_available() else {}
        var order_text:String=BattleReport.pending_preview(board.state,visible_order)
        if visible_order.is_empty() and not board.pending_order.is_empty():
            order_text="Orden no disponible. Cancela la selección."
        _update_text(order_preview_label,order_text)
        var combat_quote: Dictionary = sidebar_combat_preview.update_forecast(board.state,visible_order)
        compact_combat_preview.bind_forecast(combat_quote)
        # This card is evaluated once per changed state/selection/order,
        # regardless of whether the optional full-map Risk overlay is active.
        _last_move_risk_snapshot = MoveRiskData.evaluate(
            board.state,visible_order,_radar_viewer(),board.ai_enabled)
        sidebar_move_risk_card.bind_comparison(_last_move_risk_snapshot)
        compact_move_risk_card.bind_comparison(_last_move_risk_snapshot)
        if is_instance_valid(immersive_battle_hud):
            immersive_battle_hud.bind_order_advisory(visible_order,_last_move_risk_snapshot,combat_quote)
        if board.compare_mode or str(board.pending_order.get("kind","")) in ["attack","move"]:
            compact_info_panel.hide() # Avoid stacking redundant cards on small phones.
        var action_kind := str(board.pending_order.get("kind", ""))
        var button_text := "Confirmar ataque" if action_kind == "attack" else ("Confirmar movimiento" if action_kind == "move" else "Confirmar orden")
        if confirm_button.text != button_text:
            confirm_button.text = button_text

    var winner := int(board.state.get("winner", -1))
    if flat:
        _refresh_flat_controls(summary_key,winner)
    _refresh_terminal_summary(summary_key,winner)
    # Show final results only once per terminal state. Closing the panel to
    # inspect the field must never auto-open it again on subsequent frames.
    if results_panel != null:
        if winner == -1 or not _terminal_report_valid:
            _in_play = _in_play or winner == -1
            _results_seen_signature = -1
            if results_panel.report_viewer != -1 or results_panel.visible:
                results_panel.retire_report()
            if results_scrim.visible:
                _close_results_screen()
        elif not _terminal_results_blocked():
            if _terminal_match_signature != _results_seen_signature:
                _results_seen_signature = _terminal_match_signature
                # A saved match that was already over is only being looked at.
                if _in_play and lan_match == null:
                    AdBreak.battle_over()
                _in_play = false
                _open_results_screen()
            elif results_panel.visible and results_panel.report_viewer != _results_viewer():
                # Refresh the perspective of an OPEN result, not a dismissed
                # report. The seen signature still identifies the same match.
                _open_results_screen()

func _refresh_flat_controls(summary_key: int, winner: int) -> void:
    _refresh_strategic_header(summary_key)
    # Compact controls mirror exactly the same guards as the full sidebar.
    # Never bypass pending-order confirmation or turn ownership.
    var command_locked:bool=board.campaign_locked or board._ai_running
    var pending_available:bool=_public_pending_available()
    compact_confirm.disabled = int(board.state.get("winner",-1)) == -1 and not pending_available
    compact_confirm.text = "Resultados" if int(board.state.get("winner",-1)) != -1 else ("No disponible" if not board.pending_order.is_empty() and not pending_available else ("Atacar" if str(board.pending_order.get("kind","")) == "attack" else "Confirmar"))
    compact_cancel.disabled = board.pending_order.is_empty() and board.selected_id.is_empty() and board.inspected_enemy_id.is_empty() and board.selected_factory_pos == Vector2i(-1,-1)
    compact_end_turn.disabled = command_locked or int(board.state.get("winner",-1)) != -1 or not board.pending_order.is_empty() or not Identity.Commands.at_the_controls(board.state,board.ai_enabled)
    _refresh_legacy_purchase(summary_key)
    _update_text(economy_event,board.last_economy_report)
    economy_event.visible = board.state.has("economy") and not board.last_economy_report.is_empty()
    _update_text(enemy_turn_label, board.last_enemy_turn_report)
    enemy_turn_label.visible = not board.last_enemy_turn_report.is_empty()
    _update_text(autosave_alert, board.autosave_warning)
    autosave_alert.visible = not board.autosave_warning.is_empty()
    battlefield_status.visible = winner == -1
    order_preview_label.visible = winner == -1 and not board.pending_order.is_empty()
    end_button.disabled = compact_end_turn.disabled
    cancel_button.disabled = compact_cancel.disabled
    confirm_button.disabled = compact_confirm.disabled
    confirm_button.text = "Ver resultados" if winner != -1 else ("Orden no disponible" if not board.pending_order.is_empty() and not pending_available else ("Confirmar ataque" if str(board.pending_order.get("kind","")) == "attack" else ("Confirmar movimiento" if str(board.pending_order.get("kind","")) == "move" else "Confirmar orden")))
    result_banner.visible = winner != -1
    if winner in [0,1]:
        _update_text(status_label, "Batalla terminada")
    else:
        var team_id: int = int(board.state.get("faction",0))
        var team_label := Identity.name_for(board.state,team_id)
        if board.state.has(Identity.STATE_FIELD):
            team_label = "%s · Bando %d" % [Identity.name_for(board.state,team_id),team_id+1]
        _update_text(status_label, "%s | %s" % [team_label,board.message])
    compact_status.text = status_label.text
    compact_detail.text = unit_label.text.replace("\n","  ")
    if expanded_header != null:
        expanded_confirm.text = "RESULTADOS" if winner != -1 else ("CONFIRMAR" if board.pending_order.is_empty() else str(confirm_button.text).to_upper())
        expanded_confirm.disabled = confirm_button.disabled
        expanded_cancel.disabled = cancel_button.disabled
        expanded_end_turn.disabled = end_button.disabled

# The strategic rails share a single typed projection and update only
# when the canonical HUD input changes. Dynamic order buttons remain live.
func _refresh_strategic_header(summary_key: int) -> void:
    var key: Array = [summary_key]
    if key == _strategic_header_key:
        return
    _strategic_header_key = key
    strategic_header_refresh_count += 1
    var facts: Dictionary = TurnReadout.strategic_header(board.state,board.ai_enabled)
    relay_status.visible = facts["relay_visible"]
    _update_text(relay_status,facts["relay_text"])
    if is_instance_valid(expanded_summary):
        _update_text(expanded_summary,facts["title"])

# A completed enemy turn must not interrupt a home/settings/setup task.
# Leave the signature unseen until returning to the actual battlefield.
func _terminal_results_blocked() -> bool:
    if _startup_navigation_pending or (is_instance_valid(battle_3d_view) and battle_3d_view.visible and battle_3d_view.last_look()):
        return true
    for screen in [home_menu,home_settings_menu,home_credits_menu,lan_screen,
            story_chapter_menu,saved_matches_menu,skirmish_setup,
            faction_selector,unit_art_gallery]:
        if is_instance_valid(screen) and screen.visible:
            return true
    return is_instance_valid(new_game_dialog) and new_game_dialog.visible

# The terminal text and its match signature depend on the authoritative
# state, not on render time. Preserve the separate seen signature so a
# successful load of the same save still reopens results on demand.
func _results_viewer() -> int:
    return _radar_viewer()

func _refresh_terminal_summary(summary_key: int, winner: int) -> void:
    if winner == -1:
        _terminal_projection_key.clear()
        _terminal_match_signature = -1
        _terminal_report_valid = false
        return
    var key: Array = [summary_key,winner,_results_viewer()]
    if key == _terminal_projection_key:
        return
    _terminal_projection_key = key
    terminal_summary_refresh_count += 1
    var banner: Dictionary = ResultsData.banner(board.state,_results_viewer())
    _terminal_report_valid = banner["valid"]
    _terminal_match_signature = hash([winner,board.state.get("units",[]),
        board.state.get("economy",{}),board.state.get("control",{}),board.state.get("terrain",[])]) if _terminal_report_valid else -1
    var result_tint := Color(0.23,0.25,0.28)
    if banner["valid"]:
        result_tint = Color(0.10,0.32,0.20) if banner["victory"] else Color(0.44,0.14,0.16)
    if _result_style.bg_color != result_tint:
        _result_style.bg_color = result_tint
    _update_text(result_title,banner["title"])
    _update_text(result_detail,banner["detail"])

func _is_relay_win(winner: int) -> bool:
    var facts: Dictionary = ResultsData.report(board.state)
    return facts["valid"] and facts["winner"] == winner and facts["relay_victory"]

func _battle_summary() -> String:
    return ResultsData.banner(board.state,_results_viewer())["summary"]

# The canonical battle summary includes stock, credits, selection, pending
# orders, campaign lock and AI authority. Reuse it for the legacy supply
# presentation; callbacks still validate a fresh transaction in TouchBoard.
func _refresh_legacy_resupply() -> void:
    legacy_supply_refresh_count += 1
    # ImmersiveBattleHud owns its own disabled state and tooltip. Do not
    # overwrite its fresh projection with a legacy sidebar calculation.
    resupply_button.visible = board.state.has("economy") and bool(board.state["economy"].get("modern", false))
    resupply_button.disabled = not board.can_resupply_selected()
    var supply_order: Dictionary = {}
    if not resupply_button.disabled:
        supply_order = Logistics.quote(board.state, board.selected_id)
        if int(supply_order["fuel"]) > 0:
            resupply_button.text = "Recargar M+%d F+%d (%d cr.)" % [
                int(supply_order["ammo"]), int(supply_order["fuel"]), int(supply_order["cost"])
            ]
        else:
            resupply_button.text = "Recargar munición +%d (%d cr.)" % [int(supply_order["ammo"]), int(supply_order["cost"])]
        if int(supply_order["cargo_ammo"]) + int(supply_order["cargo_fuel"]) > 0:
            resupply_button.text = "Reponer camión (%d cr.)" % int(supply_order["cost"])
    else:
        resupply_button.text = "Reabastecer unidad"
    compact_resupply.visible = resupply_button.visible and not board.selected_id.is_empty() and board.inspected_enemy_id.is_empty()
    compact_resupply.disabled = resupply_button.disabled
    compact_resupply.text = "Cargar"
    if not compact_resupply.disabled:
        compact_resupply.text = "Cargar M/F" if int(supply_order.get("fuel", 0)) + int(supply_order.get("cargo_fuel", 0)) > 0 else "Cargar mun."

# Economic labels and the factory catalog are a projection of the existing
# tactical key. Changing only the picker must still revalidate purchase.
func _refresh_legacy_economy() -> void:
    legacy_economy_refresh_count += 1
    if _radar_viewer() not in [0,1]:
        economy_status.hide()
        factory_status.hide()
        production_picker.hide()
        produce_button.hide()
        produce_button.disabled = true
        _update_text(economy_status,"")
        _update_text(factory_status,"")
        return
    economy_status.visible = board.state.has("economy")
    factory_status.visible = board.state.has("economy")
    production_picker.visible = board.state.has("economy")
    produce_button.visible = board.state.has("economy")
    if board.state.has("economy"):
        var economy: Dictionary = board.state["economy"]
        var economy_viewer: int = _radar_viewer()
        var own_city_count := 0
        var own_factory_count := 0
        for site in economy["sites"]:
            if int(site["owner"]) == economy_viewer:
                if site["kind"] == "city":
                    own_city_count += 1
                else:
                    own_factory_count += 1
        _update_text(economy_status, "RECURSOS: %d créditos | %d ciudades (+%d/turno) | %d bases." % [
            int(economy["credits"][economy_viewer]), own_city_count, Economy.income_for(economy,economy_viewer), own_factory_count
        ])
        _refresh_production_catalog()
        var site: Dictionary = Economy.site_at(economy,board.selected_factory_pos)
        var site_label: String = preload("res://scripts/ui/SiteNames.gd").of(str(site.get("kind","")),"Base")
        _update_text(factory_status, "%s (%d,%d) seleccionado" % [site_label,board.selected_factory_pos.x+1,board.selected_factory_pos.y+1] if not site.is_empty() else "Toca una base propia (F/B/A/D/H/P) y elige unidad.")

func _refresh_legacy_purchase(summary_key: int) -> void:
    var role: String = str(production_picker.get_item_metadata(production_picker.get_selected_id())) if production_picker.get_selected_id() >= 0 else ""
    var key: Array = [summary_key,role]
    if key == _legacy_purchase_key:
        return
    _legacy_purchase_key = key
    legacy_purchase_refresh_count += 1
    produce_button.disabled = _radar_viewer() not in [0,1] or not board.state.has("economy") or not board.can_purchase_selected(role) or int(board.state.get("winner",-1)) != -1

func _update_text(label: Label, content: String) -> void:
    if label.text != content:
        label.text = content

func _update_alert_button(button: Button, title: String, count: int) -> void:
    if button == null:
        return
    if button.text != title:
        button.text = title
    button.tooltip_text = "Abrir prioridades tácticas sin ejecutar órdenes"
    button.add_theme_color_override("font_color",
        Color("#FFD981") if count > 0 else Color("#BDD5E1"))

func _update_navigation_button(button: Button, title: String, count: int,
        can_navigate: bool) -> void:
    if button == null:
        return
    button.text = title
    button.disabled = not can_navigate or count <= 0
    button.tooltip_text = ("Confirma o cancela la orden antes de navegar."
        if not board.pending_order.is_empty()
        else "Solo centra y selecciona la unidad. No ejecuta órdenes.")

func _toggle_threat_preview() -> void:
    if board == null:
        return
    board.threat_preview_enabled = not board.threat_preview_enabled
    # Turn off without affecting this battle, map position, pending orders or
    # the player's preferred layout. Visual intel is opt-in and unsaved.
    board.queue_redraw()
    if battle_minimap != null:
        battle_minimap.queue_redraw()
    _unit_summary_cache_key = -1
    _process(0.0)

func _update_threat_controls() -> void:
    var active: bool = board.threat_preview_enabled
    var snapshot: Dictionary = board.threat_preview() if active else {}
    var valid: bool = bool(snapshot.get("valid",false))
    var count: int = int(snapshot.get("danger",0)) if valid else 0
    var label_text: String = "Riesgo %d" % count if active and valid else ("Riesgo ON" if active else "Riesgo")
    var explanation := ("Rojo: ataques POSIBLES de rivales visibles, incluidos movimientos teóricos. "
        + "Verde: cobertura real de la unidad seleccionada. No revela enemigos ocultos "
        + "ni garantiza casillas seguras.")
    for button in [compact_threat_button,expanded_threat_button,sidebar_threat_button]:
        if button == null:
            continue
        button.text = ("OCULTAR RIESGOS · %d" % count if active and valid else
            "OCULTAR RIESGOS" if active else "AMENAZAS Y COBERTURA") if button == sidebar_threat_button else label_text
        button.tooltip_text = explanation
        button.add_theme_color_override("font_color",
            Color("#FF9F83") if active and count > 0 else
            (Color("#8EE3B1") if active and valid else Color("#C6DCE5")))

func _toggle_destination_comparison() -> void:
    if board == null:
        return
    board.toggle_destination_comparison()
    _unit_summary_cache_key = -1
    if battle_minimap != null:
        battle_minimap.queue_redraw()
    _process(0.0)

func _prepare_compared_destination(cell: Vector2i) -> void:
    if board == null or not board.stage_compared_destination(cell):
        return
    _unit_summary_cache_key = -1
    if battle_minimap != null:
        battle_minimap.queue_redraw()
    _process(0.0)

func _update_comparison_buttons() -> void:
    var count:int=board.comparison_cells().size()
    var active:bool=board.compare_mode
    var legal:bool=active or board.can_compare_destinations()
    if compact_compare_button != null:
        compact_compare_button.visible = battle_hud_compact and legal
    for button in [sidebar_compare_button,compact_compare_button,expanded_compare_button]:
        if button == null:
            continue
        button.disabled = not legal
        if button == sidebar_compare_button:
            button.text = "TERMINAR COMPARACIÓN (%d/3)" % count if active else "COMPARAR DESTINOS"
        else:
            button.text = "Cerrar %d/3" % count if active else "Comparar"
        button.tooltip_text = ("Pulsa hasta tres destinos legales. Selecciona Preparar "
            + "para colocar una orden pendiente; después confirma normalmente."
            + " No mueve tropas ni revela rivales ocultos.")
    _layout_compact_tactical_shortcuts()

func _next_ready_unit() -> void:
    _navigate_unit("ready")

func _next_attention_unit() -> void:
    _navigate_unit("attention")

# Called only on a broad HUD invalidation, not every render frame.
# The detached typed key detects in-place state edits and distinguishes
# malformed flags from numerically equal legal values.
func _refresh_tactical_queue_data() -> void:
    var viewer: int = _radar_viewer()
    var signature: PackedByteArray = var_to_bytes([board.state,viewer,board.ai_enabled])
    if not _tactical_queue_signature.is_empty() and signature == _tactical_queue_signature:
        tactical_queue_reuse_count += 1
        return
    _tactical_queue_signature = signature
    _tactical_alerts_snapshot = TacticalAlerts.build(board.state,viewer,board.ai_enabled)
    _quick_navigation_snapshot = QuickNavigation.queues(board.state,viewer,board.ai_enabled)
    tactical_queue_refresh_count += 1

func _navigation_context_available() -> bool:
    return board != null and board.pending_order.is_empty() and not board.compare_mode and not board.campaign_locked and not board._ai_running

func _navigate_unit(mode: String) -> void:
    # Never clear prepared orders or a live comparison implicitly, even
    # when a stale signal arrives while the corresponding button is locked.
    if not _navigation_context_available():
        return
    var fresh: Dictionary = QuickNavigation.queues(board.state,_radar_viewer(),board.ai_enabled)
    var candidate: Dictionary = QuickNavigation.next_unit(fresh,mode,board.selected_id)
    if candidate.is_empty():
        return
    var uid: String = str(candidate.get("id",""))
    var pos: Vector2i = candidate.get("pos",Vector2i(-1,-1))
    if uid.is_empty() or not board.focus_view_cell(pos):
        return
    board.selected_factory_pos = Vector2i(-1,-1)
    board.inspected_enemy_id = ""
    board.selected_id = uid
    board.inspected_cell = pos
    board.message = "%s · %d/%d · %s. Sin órdenes ejecutadas." % [
        Roles.called(candidate),int(candidate["index"]),int(candidate["total"]),
        "atención" if mode == "attention" else "disponible"]
    board.queue_redraw()

func _show_turn_banner(message: String, tint: Color) -> void:
    if turn_banner == null or board == null:
        return
    if _turn_banner_tween != null and _turn_banner_tween.is_running():
        _turn_banner_tween.kill()
    turn_banner.hide()
    if board.battery_saver or message.is_empty():
        return
    turn_banner_label.text = message
    turn_banner_label.add_theme_color_override("font_color",tint)
    turn_banner.modulate.a = 1.0
    turn_banner.show()
    _turn_banner_tween = create_tween()
    _turn_banner_tween.tween_interval(0.42)
    _turn_banner_tween.tween_property(turn_banner,"modulate:a",0.0,0.32).set_trans(
        Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
    _turn_banner_tween.tween_callback(turn_banner.hide)

func _end_turn() -> void:
    # Never discard an unconfirmed attack or movement with an accidental tap.
    # Players can explicitly confirm or cancel and then finish the turn.
    if not board.pending_order.is_empty():
        board.message = "Confirma o cancela la orden antes de terminar turno."
        return
    var prior: Dictionary = board.state
    board.finish_turn()
    # Fast single-player AI finishes synchronously and returns to the same side:
    # the observed faction need not change, but a valid end turn still deserves
    # feedback. The normal _process change detector covers local hotseat.
    if board.state != prior and int(board.state.get("faction",-1)) == int(prior.get("faction",-2)) and int(board.state.get("winner",-1)) == -1:
        var readout: Dictionary = TurnReadout.snapshot(
            board.state,board.selected_id,board.pending_order,board.ai_enabled)
        _show_turn_banner(str(readout["title"])+" · "+str(readout["turn_text"]),
            readout["tint"])

func _save_game() -> void:
    if _lan_forbids():
        return
    board.save_game()

func _load_game(path: String = "user://tarvoka_battle_v1.json") -> bool:
    if _lan_forbids():
        return false
    # The automatic save goes on with the slot it already had.
    var slot: String = SaveSlots.current() if path == SaveSlots.PATHS[SaveSlots.AUTO] else SaveSlots.key_of(path)
    if not board.load_game(path):
        return false
    _sync_restored_battle()
    SaveSlots.remember(slot)
    return true

# One touch saves without ever replacing another battle: in the slot this one
# already has or in a free one. With all of them taken the player chooses.
func _save_from_command() -> void:
    var slot: String = SaveSlots.current()
    if slot.is_empty():
        slot = SaveSlots.first_free()
    if slot.is_empty():
        _open_saved_matches_from_battle(true)
    else:
        _save_in_slot(slot)

func _save_in_slot(slot: String) -> void:
    var saved: bool = not _lan_forbids() and board.save_game(SaveSlots.PATHS[slot])
    if saved:
        SaveSlots.remember(slot)
        board.message = "Partida guardada en %s." % SaveSlots.called(slot)
    command_menu.refresh()
    command_menu.say(board.message,saved)
    if saved:
        command_menu.command_buttons["save"].text = "▣  GUARDADA EN LA %s" % SaveSlots.title(slot)

func _save_in_chosen_slot(path: String) -> void:
    if SaveSlots.key_of(path) in SaveSlots.HAND:
        _back_from_saved_matches()
        _save_in_slot(SaveSlots.key_of(path))

func _sync_restored_battle() -> void:
    # A successful restore is a new presentation lifecycle even when
    # the saved terminal state is identical to a previously seen match.
    # Rejected loads must not disturb the current results or renderer.
    _close_live_3d_for_navigation(false)
    _close_results_screen()
    _results_seen_signature = -1
    _in_play = false
    scenario_picker.select(board.current_scenario_id)
    biome_picker.select(Winter.index_for(board.state))
    var grid: Vector2i = board.map_dimensions()
    map_size_picker.select(maxi(0,Scenarios.Rules.SIZES.find(grid)))
    balance_picker.select(1 if board.symmetric_setup else 0)
    roster_picker.select(Conquest.ROSTER_ID if board.state.get("economy",{}).get(Economy.CONQUEST_FIELD,false) else (2 if board.modern_roster else (1 if board.specialized_roster else 0)))
    fog_picker.select(1 if board.state.get("fog_enabled", false) else 0)
    weather_picker.select(Weather.TYPES.find(Weather.from_state(board.state)))
    weather_cycle_picker.select(1 if board.state.has("weather_cycle") else 0)
    relay_picker.select(1 if board.state.has("control") else 0)
    economy_picker.select(1 if board.state.has("economy") else 0)
    if board.state.has("map_seed"):
        map_seed_picker.value = int(board.state["map_seed"])
    if board.state.has("control") and board.state["control"].has("first_faction"):
        first_picker.select(int(board.state["control"]["first_faction"]))
    call_deferred("_frame_camera_after_layout")
    _schedule_default_battle_3d()
    battle_session_replaced.emit()

func _selected_signal_target() -> int:
    # The legacy sidebar has no target picker. Abandoning setup clears its
    # faction context and must also discard any unconfirmed long game.
    if Identity.is_valid(_pending_visual_factions):
        return _pending_signal_target
    return SkirmishSetup.Relays.DEFAULT_TARGET

# Matches the player creates always have the complete army and its bases; the
# smaller ones only live on in old saves (Edwin, 23-dic).
func _restart_complete() -> void:
    if roster_picker.get_selected_id() != Conquest.ROSTER_ID:
        roster_picker.select(2)
    _new_game()

func _new_game() -> void:
    if _lan_forbids():
        return
    _pending_local_map.clear()
    var mode_name := "Simétrico" if balance_picker.get_selected_id() == 1 else "Entrenamiento"
    var fog_name := "Con niebla de guerra" if fog_picker.get_selected_id() == 1 else "Mapa visible"
    var weather_name: String = Weather.label(str(Weather.TYPES[weather_picker.get_selected_id()]))
    weather_name += " (cambia al azar)" if weather_cycle_picker.get_selected_id() == 1 else " (fijo)"
    var objective_name := "Eliminación"
    if relay_picker.get_selected_id() == 1:
        objective_name = "Control de relés · %d puntos de señal" % _selected_signal_target()
    var roster_name := "ejército moderno" if roster_picker.get_selected_id() == 2 else ("cinco clases básicas" if roster_picker.get_selected_id() == 1 else "soldados clásicos")
    var conquest: bool = roster_picker.get_selected_id() == Conquest.ROSTER_ID
    if conquest and not Conquest.available(scenario_picker.get_selected_id(),_selected_map_size()):
        board.message = "Conquista no está disponible en este mapa."
        return
    if roster_picker.get_selected_id() == 2 or conquest:
        economy_picker.select(1)
    if conquest:
        balance_picker.select(1)
    if economy_picker.get_selected_id() == 1 and roster_picker.get_selected_id() == 0:
        board.message = "La economía necesita el ejército básico o el moderno. Selecciónalo primero."
        return
    if conquest:
        mode_name = "Simétrico"
        roster_name = "Conquista: infantería y ciudades"
    var urban_name := "ciudades e instalaciones" if economy_picker.get_selected_id() == 1 else "sin economía"
    var starter_name := first_picker.get_item_text(first_picker.selected)
    var dimensions: Vector2i = _selected_map_size()
    var map_name: String = "%s (%d × %d)" % [Scenarios.label(scenario_picker.get_selected_id()),dimensions.x,dimensions.y]
    var biome_name: String = Winter.label_for(
        Winter.from_index(biome_picker.get_selected_id()))
    if Scenarios.uses_seed(scenario_picker.get_selected_id()):
        map_name += " (semilla %d)" % int(map_seed_picker.value)
    if _lan_creating:
        # Nothing is replaced: the saved battle waits for its player.
        _confirm_new_game()
        return
    new_game_dialog.dialog_text = "%s\n%s · %s\n%s · %s · %s\n%s · bioma %s · %s" % [
        map_name, objective_name, starter_name, mode_name, roster_name, urban_name,
        fog_name, biome_name, weather_name]
    var match_identity: Dictionary = _pending_visual_factions if Identity.is_valid(_pending_visual_factions) else Identity.from_state(board.state)
    if Identity.is_valid(match_identity):
        var rules:String="evolución y poderes activos" if _pending_evolution and Identity.is_valid(_pending_visual_factions) else "identidad visual"
        new_game_dialog.dialog_text += ("\n%s contra %s · "+rules) % [
            Identity.name_for({Identity.STATE_FIELD:match_identity},0),
            Identity.name_for({Identity.STATE_FIELD:match_identity},1)]
        if conquest and Conquest.Commands.FORMATS.has(_pending_format):
            new_game_dialog.dialog_text += "\n"+SkirmishSetup.format_name(_pending_format)
    if board.ai_enabled:
        new_game_dialog.dialog_text += "\nDificultad: "+Difficulty.title(board.computer_level)
    if board.round_limit > 0:
        new_game_dialog.dialog_text += "\nDuración: %d rondas" % board.round_limit
    _warn_about_replacing()
    # Avoid opening a native modal in the headless test runner.
    if DisplayServer.get_name() != "headless":
        # Give the wrapped label its final width before the engine computes
        # minimum height. Otherwise the first popup keeps a narrow layout.
        new_game_dialog.size = Vector2i(clampi(int(get_viewport_rect().size.x)-32,424,680),180)
        new_game_dialog.popup_centered(new_game_dialog.size)

# Only a battle that is still being played is worth a warning.
func _warn_about_replacing() -> void:
    var kept: Dictionary = SavedMatchesMenu.SaveStore.load(SavedMatchesMenu.AUTO_PATH) if FileAccess.file_exists(SavedMatchesMenu.AUTO_PATH) else {}
    var pending: bool = not kept.is_empty() and int(kept.get("winner",-1)) == -1
    if pending:
        new_game_dialog.dialog_text += "\nLa batalla que tienes a medias se perderá. La que guardaste a mano se conserva."
        GameUiTheme.style_confirmation(new_game_dialog,"ABANDONAR Y EMPEZAR","Cancelar","danger")
    else:
        GameUiTheme.style_confirmation(new_game_dialog,"EMPEZAR","Cancelar")

func _request_local_map(state: Dictionary) -> void:
    if board._ai_running or board.campaign_locked:
        return
    if not _pending_local_map.is_empty() or new_game_dialog.visible or state.is_empty():
        return
    var editor = skirmish_setup.map_editor
    if not is_instance_valid(editor) or not editor.is_visible_in_tree():
        return
    _pending_local_map = state.duplicate(true)
    _pending_local_map[Identity.STATE_FIELD] = Identity.resolved(skirmish_setup.selected_factions)
    # In a room only the seats of a map for several can be left to the computer.
    var rival: String = skirmish_setup.level_picker.level() if not _lan_creating or Identity.Commands.present(_pending_local_map.get("economy")) else Difficulty.USUAL
    if Difficulty.stored(rival):
        _pending_local_map["ai_level"] = rival
    if skirmish_setup.rounds() > 0 and _pending_local_map.has("economy") and not Identity.Commands.everyone_alone(_pending_local_map["economy"]):
        _pending_local_map["round_limit"] = skirmish_setup.rounds()
    if _lan_creating:
        # Nothing is replaced: the saved battle waits for its player.
        _confirm_local_map()
        return
    var dims := Rules.map_size(state["terrain"])
    var opponent := "contra la IA" if board.ai_enabled else "para dos jugadores"
    var goal: String = editor.play_summary() if editor.has_method("play_summary") else "Objetivo de eliminación."
    new_game_dialog.dialog_text = "¿Iniciar mapa propio %d × %d %s?\n%s" % [dims.x,dims.y,opponent,goal]
    if board.ai_enabled:
        new_game_dialog.dialog_text += "\nDificultad: "+Difficulty.title(_pending_local_map.get("ai_level",Difficulty.USUAL))
    _warn_about_replacing()
    if editor.has_method("victory_warning") and not editor.victory_warning().is_empty():
        new_game_dialog.dialog_text += "\n" + editor.victory_warning()
    if DisplayServer.get_name() != "headless":
        new_game_dialog.popup_centered()

func _confirm_local_map() -> void:
    var candidate := _pending_local_map
    _pending_local_map = {}
    var editor = skirmish_setup.map_editor
    if not is_instance_valid(editor) or not editor.is_visible_in_tree() or candidate.is_empty():
        return
    if not editor.save_before_play():
        return
    var opener := int(candidate["faction"])
    var for_lan := _lan_creating
    if for_lan:
        board.autosave_enabled = false
        board.ai_enabled = false # Red is the other phone, not the computer.
    if not board.begin_custom_map(candidate):
        if for_lan:
            board.autosave_enabled = true
            board.ai_enabled = true
        editor.show_start_error()
        return
    _pending_visual_factions.clear()
    skirmish_setup.close_map_editor()
    skirmish_setup.hide()
    if not for_lan:
        SaveSlots.remember("")
    first_picker.select(opener)
    _set_compact_hud(OS.has_feature("mobile"))
    _sync_restored_battle()
    if for_lan:
        _host_lan_match()

func _confirm_new_game() -> void:
    if is_instance_valid(skirmish_setup.map_editor) or not _pending_local_map.is_empty():
        _confirm_local_map()
        return
    var conquest: bool = roster_picker.get_selected_id() == Conquest.ROSTER_ID
    if conquest and not Conquest.available(scenario_picker.get_selected_id(),_selected_map_size()):
        board.message = "Conquista no está disponible en este mapa."
        return
    if roster_picker.get_selected_id() == 2 or conquest:
        economy_picker.select(1)
    if conquest:
        balance_picker.select(1)
    if economy_picker.get_selected_id() == 1 and roster_picker.get_selected_id() == 0:
        board.message = "La economía necesita el ejército básico o el moderno."
        return
    _close_live_3d_for_navigation(false)
    _close_results_screen()
    var for_lan := _lan_creating
    if for_lan:
        board.autosave_enabled = false
        board.ai_enabled = false # Red is the other phone, not the computer.
    var seed: int = int(map_seed_picker.value) if Scenarios.uses_seed(scenario_picker.get_selected_id()) else 0
    var next_identity: Dictionary = _pending_visual_factions if Identity.is_valid(_pending_visual_factions) else (Identity.from_state(board.state) if board.state.has(Identity.STATE_FIELD) else {})
    board.new_game(scenario_picker.get_selected_id(), balance_picker.get_selected_id() == 1, fog_picker.get_selected_id() == 1, relay_picker.get_selected_id() == 1, roster_picker.get_selected_id() != 0, economy_picker.get_selected_id() == 1, roster_picker.get_selected_id() == 2, first_picker.get_selected_id(), seed, _selected_map_size(), next_identity,
        str(Weather.TYPES[weather_picker.get_selected_id()]),
        weather_cycle_picker.get_selected_id() == 1,
        Winter.from_index(biome_picker.get_selected_id()),conquest,
        _pending_evolution and Identity.is_valid(_pending_visual_factions),
        _pending_enemy_intel_basic and Identity.is_valid(_pending_visual_factions), _selected_signal_target(),
        _pending_format if conquest and Identity.is_valid(_pending_visual_factions) else "",_pending_nations,
        _pending_without if Identity.is_valid(_pending_visual_factions) else [],randi_range(1,Weather.ROLLS-1))
    _pending_evolution=false
    _pending_format=""
    _pending_nations=[]
    _pending_without=[]
    _pending_enemy_intel_basic=false
    board.computer_level = ""
    board.round_limit = 0
    if not for_lan:
        SaveSlots.remember("") # Another battle: it does not touch the slot of the last one.
    _results_seen_signature = -1
    _pending_visual_factions.clear()
    call_deferred("_frame_camera_after_layout")
    if skirmish_setup != null and skirmish_setup.visible:
        skirmish_setup.hide()
        _set_compact_hud(OS.has_feature("mobile"))
    if for_lan:
        _host_lan_match()
    _schedule_default_battle_3d()
    battle_session_replaced.emit()

func _selected_map_size() -> Vector2i:
    return Scenarios.Rules.SIZES[map_size_picker.get_selected_id()]

func _reroll_map_seed() -> void:
    var previous: int = int(map_seed_picker.value)
    var next: int = randi_range(Scenarios.MIN_SEED, Scenarios.MAX_SEED)
    if next == previous:
        next = (next % Scenarios.MAX_SEED) + 1
    map_seed_picker.value = next
    if not Scenarios.uses_seed(scenario_picker.get_selected_id()):
        scenario_picker.select(Scenarios.RANDOM_SCENARIO_ID)

func _new_attack_target_button(node_name:String)->Button:
    var button:=Button.new()
    button.name=node_name
    button.text="Otro objetivo"
    button.custom_minimum_size.y=44
    button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    button.pressed.connect(_cycle_attack_target)
    button.hide()
    return button

func _refresh_attack_target_controls()->void:
    var choices:Dictionary=board.attack_target_choices()
    for button in [sidebar_target_button,compact_target_button,expanded_target_button]:
        if button==null:
            continue
        button.visible=not choices.is_empty()
        button.disabled=choices.is_empty()
        button.tooltip_text="Cambiar al otro enemigo de la casilla sin atacar."

func _cycle_attack_target()->void:
    if board==null or not board.cycle_pending_attack_target():
        return
    _unit_summary_cache_key=-1
    _process(0.0)

func _refresh_camp_controls() -> void:
    var intent:Dictionary=board.contextual_camp_intent()
    var buttons:Array=[sidebar_camp_button]
    if immersive_battle_hud!=null:
        buttons.append(immersive_battle_hud.camp_action_button)
    for button in buttons:
        if button==null:
            continue
        button.visible=not intent.is_empty()
        if intent.is_empty():
            continue
        var construction:bool=intent["kind"]=="deploy_camp"
        button.text="Construir camp." if construction else "Atacar camp."
        var detail:Dictionary=intent["details"]
        button.tooltip_text=("%s · %d créditos" % [intent["target_id"],int(detail["cost"])]) if construction else ("Campamento · -%d PV" % int(detail["damage"]))

func _prepare_contextual_camp() -> void:
    if board==null or not board.prepare_contextual_camp():
        return
    _unit_summary_cache_key=-1
    _process(0.0)

func _cancel_selection() -> void:
    board.cancel_selection()

func _cancel_prepared_order() -> void:
    board.cancel_prepared_order()

func _public_pending_available()->bool:
    return is_instance_valid(immersive_battle_hud) and immersive_battle_hud.pending_order_available

func _confirm_order() -> void:
    if int(board.state.get("winner",-1)) != -1:
        _open_results_screen()
        return
    # A signal can arrive after a frame's UI was rendered. Recheck before
    # dispatch instead of treating an enabled legacy button as authority.
    if is_instance_valid(immersive_battle_hud):
        immersive_battle_hud.refresh_from_board()
    if not _public_pending_available():
        return
    board.confirm_pending_order()

func _resupply_unit() -> void:
    board.resupply_selected()

func _produce_unit() -> void:
    if _radar_viewer() not in [0,1] or not board.state.has("economy") or production_picker.get_selected_id() < 0:
        return
    var role: String = str(production_picker.get_item_metadata(production_picker.get_selected_id()))
    board.buy_selected(role)

# The picker narrows from all 32 catalogue entries to the roles actually
# produced by the selected installation. Rebuilt only when selection changes.
func _refresh_production_catalog() -> void:
    if production_picker == null or not board.state.has("economy"):
        return
    var modern: bool = bool(board.state["economy"].get("modern",false))
    var site: Dictionary = Economy.site_at(board.state["economy"],board.selected_factory_pos)
    var kind: String = str(site.get("kind","all"))
    var key: String = str(modern) + ":" + kind
    if key == _production_catalog_key:
        return
    _production_catalog_key = key
    production_picker.clear()
    var roles: Array = Roles.catalog(modern)
    for role in roles:
        if kind != "all" and Economy.producer_for(str(role),modern) != kind:
            continue
        var n: int = production_picker.item_count
        production_picker.add_item("%s - %d créditos" % [Roles.label(str(role)),Economy.cost(str(role))],n)
        production_picker.set_item_metadata(n,str(role))
    if production_picker.item_count > 0:
        production_picker.select(0)

# Rendering visibility only: do not pause AI, alter orders, replace state,
# toggle the compact HUD preference or change the saved battle.
func _opaque_navigation_screens() -> Array:
    return [home_menu,home_settings_menu,home_credits_menu,lan_screen,story_chapter_menu,
        saved_matches_menu,skirmish_setup,faction_selector,unit_art_gallery]

# Menus remain full-screen opaque siblings. Only their PanelContainer
# content margins are changed; board/map geometry and modal routing stay intact.
func _poll_menu_safe_area() -> void:
    if not is_instance_valid(_menu_safe_plugin):
        if not Engine.has_singleton("TarvokaSafeInsets"):
            _menu_safe_native_raw = ""
            _invalidate_safe_command_receipt()
            return
        _menu_safe_plugin = Engine.get_singleton("TarvokaSafeInsets")
    var raw: String = str(_menu_safe_plugin.call("requestSnapshot"))
    var decoded: Dictionary = MenuSafeRect.decode_canvas_snapshot(raw,get_viewport_rect())
    if decoded.is_empty() or not apply_safe_menu_viewport_rect(decoded["logical_safe"]):
        # Keep provisional layout, but never keep touch evidence alive.
        _menu_safe_native_raw = ""
        _invalidate_safe_command_receipt()
        return
    if raw!=_menu_safe_native_raw:
        _invalidate_safe_command_receipt()
    _menu_safe_native_raw = raw
    call_deferred("_emit_safe_menu_geometry",raw,get_viewport_rect())

func _invalidate_safe_command_receipt() -> void:
    if not _menu_safe_command_receipt_live:
        return
    _menu_safe_command_receipt_live = false
    _menu_safe_last_receipt = ""
    print("TARVOKA_SAFE_COMMAND_INVALID")

# Distinct receipt for the live command overlay. Its underlying battle is
# intentionally still visible, unlike the eight opaque navigation menus.
func _safe_command_geometry(raw: String, measured_canvas: Rect2) -> Dictionary:
    if not is_instance_valid(command_menu) or not command_menu.is_visible_in_tree() or not is_instance_valid(command_menu.tabs):
        return {}
    if not _menu_safe_viewport.has_area() or measured_canvas!=get_viewport_rect() or _menu_safe_canvas!=measured_canvas:
        return {}
    # A visible confirmation owns input even when the buttons behind it
    # are still visible in the scene tree. Do not certify those targets.
    for dialog in _safe_dialogs():
        if is_instance_valid(dialog) and dialog.visible:
            return {}
    var measured: Dictionary = MenuSafeRect.decode_canvas_snapshot(raw,measured_canvas)
    if measured.is_empty() or not _menu_safe_viewport.is_equal_approx(measured["logical_safe"]):
        return {}
    var controls := {}
    for key in ["save","resume"]:
        var geometry: Dictionary = MenuSafeLayout.target_geometry(command_menu.command_buttons.get(key),command_menu)
        if not geometry.is_empty():
            controls[key]=geometry
    return {"screen":"command","snapshot":raw,"viewport":MenuSafeLayout.rect_array(measured_canvas),
        "safe":MenuSafeLayout.rect_array(_menu_safe_viewport),"root":MenuSafeLayout.rect_array(command_menu.get_global_rect()),
        "tabs":MenuSafeLayout.rect_array(command_menu.tabs.get_global_rect()),"tab":command_menu.tabs.current_tab,
        "controls":controls}

func _emit_safe_menu_geometry(raw: String, measured_canvas: Rect2) -> void:
    # A queued callback cannot revive a measurement retired by a newer poll.
    if raw.is_empty() or raw!=_menu_safe_native_raw:
        return
    if not _menu_safe_viewport.has_area() or measured_canvas != get_viewport_rect() or _menu_safe_canvas != measured_canvas:
        _invalidate_safe_command_receipt()
        return
    if is_instance_valid(command_menu) and command_menu.is_visible_in_tree():
        var command: Dictionary = _safe_command_geometry(raw,measured_canvas)
        if command.is_empty():
            _invalidate_safe_command_receipt()
        else:
            var command_encoded: String = JSON.stringify(command)
            if not _menu_safe_command_receipt_live or command_encoded!=_menu_safe_last_receipt:
                _menu_safe_last_receipt=command_encoded
                _menu_safe_command_receipt_live=true
                # A separate tag preserves existing navigation parsers.
                print("TARVOKA_SAFE_COMMAND "+command_encoded)
        return
    _invalidate_safe_command_receipt()
    if main_layout.visible:
        return
    # A deferred receipt may run after a newer sample or viewport resize.
    # Never label provisional/rebased or superseded geometry as measured.
    var measured: Dictionary = MenuSafeRect.decode_canvas_snapshot(raw,get_viewport_rect())
    if measured.is_empty() or not _menu_safe_viewport.is_equal_approx(measured["logical_safe"]):
        return
    var ids: Array[String] = ["home","settings","credits","story","saves","skirmish","factions","arsenal"]
    var screens: Array = _opaque_navigation_screens()
    var active: Array[int] = []
    for index in range(screens.size()):
        if is_instance_valid(screens[index]) and screens[index].is_visible_in_tree():
            active.append(index)
    if active.size()!=1:
        return
    var screen: Control = screens[active[0]]
    var id: String = ids[active[0]]
    var targets := {}
    match id:
        "home":
            for pair in [["story","Modo historia"],["skirmish","Escaramuza"],["arsenal","Arsenal"],["saves","Partidas guardadas"],["settings","Ajustes"],["credits","Créditos"],["continue","Continuar"]]:
                targets[pair[0]]=home_menu.primary_buttons.get(pair[1])
        "settings","credits","saves","arsenal":
            targets["back"]=screen.get("back_button")
        "factions":
            targets["back"]=faction_selector.header_back_button
        "story","skirmish":
            var text: String = "‹ VOLVER" if id=="story" else "Volver"
            for button in screen.find_children("*","Button",true,false):
                if button.is_visible_in_tree() and button.text==text:
                    targets["back"]=button
            if id=="skirmish":
                targets["factions"]=skirmish_setup.footer_faction_button
    var controls := {}
    for key in targets:
        var geometry: Dictionary = MenuSafeLayout.target_geometry(targets[key],screen)
        if not geometry.is_empty():
            controls[key]=geometry
    var row := {"screen":id,"snapshot":raw,"viewport":MenuSafeLayout.rect_array(get_viewport_rect()),
        "safe":MenuSafeLayout.rect_array(_menu_safe_viewport),"root":MenuSafeLayout.rect_array(screen.get_global_rect()),
        "controls":controls}
    if id=="home":
        row["scroll_y"]=home_menu.home_scroll.scroll_vertical
        row["scroll_rect"]=MenuSafeLayout.rect_array(home_menu.home_scroll.get_global_rect())
    var encoded: String = JSON.stringify(row)
    if encoded!=_menu_safe_last_receipt:
        _menu_safe_last_receipt=encoded
        print("TARVOKA_SAFE_MENU "+encoded)

func apply_safe_menu_viewport_rect(safe: Rect2) -> bool:
    if not safe.position.is_finite() or not safe.size.is_finite() or not safe.has_area():
        return false
    var viewport: Rect2 = get_viewport_rect()
    if not viewport.grow(0.01).encloses(safe) or safe.size.x < 560.0 or safe.size.y < 280.0:
        return false
    _menu_safe_viewport = safe
    _menu_safe_canvas = viewport
    return _apply_cached_safe_menus()

func _on_safe_command_visibility() -> void:
    if not is_instance_valid(command_menu):
        return
    # Each open is a new command lifecycle, even if its layout matches
    # the previous open. Never let deduplication suppress fresh evidence.
    _invalidate_safe_command_receipt()
    _menu_safe_last_receipt = ""
    if not command_menu.is_visible_in_tree():
        return
    _menu_safe_poll_remaining = 0.0
    if _menu_safe_viewport.has_area():
        call_deferred("_apply_cached_safe_menus")

func _safe_dialogs() -> Array:
    var dialogs: Array=[faction_gallery,new_game_dialog]
    if is_instance_valid(skirmish_setup) and is_instance_valid(skirmish_setup.map_editor):
        # The workshop tools ask before leaving; the 3D editor saves instead.
        var prompt: Variant = skirmish_setup.map_editor.get("_confirm")
        if prompt is ConfirmationDialog:
            dialogs.append(prompt)
    if is_instance_valid(home_menu):
        dialogs.append(home_menu._exit_dialog)
    if is_instance_valid(command_menu):
        dialogs.append(command_menu.command_confirm_exit)
        dialogs.append(command_menu.surrender_confirm_dialog)
        dialogs.append(command_menu.production_confirm_dialog)
    return dialogs

func _has_visible_safe_dialog() -> bool:
    for dialog in _safe_dialogs():
        if is_instance_valid(dialog) and dialog.visible and dialog.is_embedded():
            return true
    return false

func _on_safe_dialog_visibility(dialog: Window) -> void:
    if not is_instance_valid(dialog):
        return
    _invalidate_safe_command_receipt()
    if not dialog.visible:
        SafeDialogs.clear(dialog)
        _menu_safe_poll_remaining=0.0
        return
    _menu_safe_poll_remaining=0.0
    if _menu_safe_viewport.has_area():
        call_deferred("_apply_cached_safe_menus")

func _safe_partial_screens() -> Array:
    return [objectives_panel,results_panel]

func _has_visible_safe_partial() -> bool:
    if not is_instance_valid(main_layout) or not main_layout.visible:
        return false
    for panel in _safe_partial_screens():
        if is_instance_valid(panel) and panel.is_visible_in_tree():
            return true
    return false

func _on_safe_partial_visibility() -> void:
    if not _has_visible_safe_partial():
        return
    _menu_safe_poll_remaining = 0.0
    if _menu_safe_viewport.has_area():
        call_deferred("_apply_cached_safe_menus")

func _safe_content_screens() -> Array:
    var screens: Array = _opaque_navigation_screens()
    # Do not classify command center as an opaque navigation screen:
    # the live tactical board and pending order authority must remain.
    if is_instance_valid(main_layout) and main_layout.visible and is_instance_valid(command_menu):
        screens.append(command_menu)
    return screens

func _apply_cached_safe_menus() -> bool:
    if not _menu_safe_viewport.has_area():
        return false
    var viewport: Rect2 = get_viewport_rect()
    if _menu_safe_canvas != viewport:
        var provisional: Rect2 = MenuSafeRect.rebase_logical(_menu_safe_viewport,_menu_safe_canvas,viewport)
        if provisional.size.x < 560.0 or provisional.size.y < 280.0:
            return false # Wait for compatible native geometry; do not apply old absolute coordinates.
        _menu_safe_viewport = provisional
        _menu_safe_canvas = viewport
        _menu_safe_last_receipt = ""
    var found := false
    var valid := true
    for screen in _safe_content_screens():
        if is_instance_valid(screen) and screen.is_visible_in_tree():
            found = true
            if not MenuSafeLayout.apply(screen,_menu_safe_viewport):
                valid = false
    if is_instance_valid(main_layout) and main_layout.visible:
        for panel in _safe_partial_screens():
            if is_instance_valid(panel) and panel.is_visible_in_tree():
                found = true
                if not panel.apply_safe_viewport_rect(_menu_safe_viewport):
                    valid = false
    for dialog in _safe_dialogs():
        if is_instance_valid(dialog) and dialog.visible and dialog.is_embedded():
            found=true
            if not SafeDialogs.apply(dialog,_menu_safe_viewport):
                valid=false
    return found and valid

func clear_safe_menu_viewport_rect() -> void:
    _menu_safe_native_raw = ""
    _invalidate_safe_command_receipt()
    _menu_safe_viewport = Rect2()
    _menu_safe_canvas = Rect2()
    _menu_safe_last_receipt = ""
    for screen in _opaque_navigation_screens():
        if is_instance_valid(screen):
            MenuSafeLayout.clear(screen)
    if is_instance_valid(command_menu):
        MenuSafeLayout.clear(command_menu)
    for panel in _safe_partial_screens():
        if is_instance_valid(panel):
            panel.clear_safe_viewport_rect()
    for dialog in _safe_dialogs():
        if is_instance_valid(dialog):
            SafeDialogs.clear(dialog)

func _sync_tactical_layout_visibility() -> void:
    if not is_instance_valid(main_layout):
        return
    var opaque_visible := false
    for screen: Control in _opaque_navigation_screens():
        if is_instance_valid(screen) and screen.visible:
            opaque_visible = true
            break
    main_layout.visible = not opaque_visible
    if not opaque_visible:
        _menu_safe_last_receipt = ""
    if opaque_visible and _menu_safe_viewport.has_area():
        call_deferred("_apply_cached_safe_menus")
    if opaque_visible:
        _menu_safe_poll_remaining = 0.0
    # Command remains a live-battle overlay, but its full panel must
    # draw above high-z tactical shortcuts and inspectors. If a later
    # opaque sibling is visible, restore normal sibling ordering.
    if is_instance_valid(command_menu):
        command_menu.z_index = 0 if opaque_visible else COMMAND_CENTER_DRAW_LAYER

# Central navigation is an independent non-destructive overlay. It never
# changes saved battle rules, campaign ownership, or confirmation semantics.
func _show_home_menu() -> void:
    _startup_navigation_pending = false
    _close_live_3d_for_navigation()
    if lan_match != null:
        # The rival is waiting: leaving is asked for, never done on the way.
        _close_results_screen()
        command_menu.hide()
        _refresh_lan()
        _reveal_screen(lan_screen)
        return
    _pending_visual_factions.clear()
    if faction_selector != null:
        faction_selector.hide()
    _command_from_home = false
    _close_results_screen()
    command_menu.hide()
    skirmish_setup.hide()
    saved_matches_menu.hide()
    story_chapter_menu.hide()
    home_settings_menu.hide()
    home_credits_menu.hide()
    home_menu.show()
    _reveal_screen(home_menu)
    AdBreak.take(self)

func _open_saved_matches_from_home() -> void:
    home_menu.hide()
    skirmish_setup.hide()
    saved_matches_menu.against_computer = board.ai_enabled
    saved_matches_menu.open_for(false,false)
    _reveal_screen(saved_matches_menu)

func _open_saved_matches_from_battle(saving: bool) -> void:
    if saving and board._ai_running:
        board.message = "Espera a que termine el turno enemigo para guardar."
        command_menu.say(board.message,false)
        return
    if _lan_forbids():
        command_menu.say(board.message,false)
        return
    command_menu.hide()
    _close_live_3d_for_navigation()
    _resume_default_3d_after_overlay = _default_live_3d
    saved_matches_menu.against_computer = board.ai_enabled
    saved_matches_menu.open_for(saving,true)
    _reveal_screen(saved_matches_menu)

# Back to where it was opened from: the main menu or the battle.
func _back_from_saved_matches() -> void:
    saved_matches_menu.hide()
    if saved_matches_menu.over_battle:
        command_menu.open_for(board,"Batalla")
        _reveal_screen(command_menu)
        return
    _reveal_screen(home_menu)

# The battle that goes on is the one in the automatic save. When a copy
# changes it, the old one must not be written over it by the next order.
func _after_copy(battle: bool) -> void:
    if not battle:
        return
    if not board.resume_autosave():
        board.autosave_enabled = false
        board.new_game()
        board.autosave_enabled = true
    _sync_restored_battle()

func _load_saved_match(path: String) -> void:
    # The save UI only emits the paths of its slots.
    if SaveSlots.key_of(path).is_empty():
        return
    if _load_game(path):
        saved_matches_menu.hide()
        home_menu.hide()
        if OS.has_feature("mobile"):
            _set_compact_hud(true)
    else:
        saved_matches_menu.refresh_slots()
        saved_matches_menu.status_label.text = "No se pudo cargar este guardado. La partida actual se conserva."

func _continue_from_home() -> void:
    home_menu.hide()
    if OS.has_feature("mobile"):
        _set_compact_hud(true)
    _schedule_default_battle_3d()

# A player who has never begun a battle, or has finished the last one, has
# nothing to go back to.
func _refresh_continue() -> void:
    home_menu.battle_waiting = (not BattleViewMode.always_3d() or BattleViewMode.plain_battle
        or int(board.state.get("winner",-1)) == -1
            and (board.modern_roster or FileAccess.file_exists(board.autosave_path)))

# One touch to play: a map of its own that is not too big, with everything in it.
func _quick_battle() -> void:
    if lan_match != null:
        _show_home_menu()
        return
    skirmish_setup.set_duel(false)
    skirmish_setup.quick_choices(Identity.resolved(Identity.from_state(board.state)))
    _take_configuration(skirmish_setup.options())
    home_menu.hide()
    _set_compact_hud(OS.has_feature("mobile"))
    _confirm_new_game()

func _prepare_skirmish() -> void:
    if lan_match != null:
        _show_home_menu()
        return
    skirmish_setup.set_duel(false)
    _close_live_3d_for_navigation()
    _close_results_screen()
    home_menu.hide()
    story_chapter_menu.hide()
    saved_matches_menu.hide()
    command_menu.hide()
    faction_selector.hide()
    if board.campaign_locked or not board.modern_roster:
        # Nothing to continue from: a map of its own with everything in it.
        var factions: Dictionary = Identity.from_state(board.state)
        skirmish_setup.apply_defaults()
        skirmish_setup.seed_picker.value = randi_range(Scenarios.MIN_SEED,Scenarios.MAX_SEED)
        skirmish_setup.set_factions(Identity.resolved(factions))
        _reveal_screen(skirmish_setup)
        AdBreak.take(self)
        return
    skirmish_setup.load_choices({
        "enemy_intel":int(board.state.get("enemy_intel")=="basic"),
        "level":Difficulty.preferred(),
        "rounds":board.state.get("round_limit",0),
        "signal_target":board.state.get("control",{}).get("target",SkirmishSetup.Relays.DEFAULT_TARGET),
        "format":Identity.Commands.format_of(board.state.get("economy")),
        "nations":board.state.get("economy",{}).get(Identity.Commands.FIELD,{}).get(Identity.Commands.NATIONS,[]),
        "factions":Identity.from_state(board.state),
        "scenario":scenario_picker.get_selected_id(), "size":map_size_picker.get_selected_id(),
        "roster":roster_picker.get_selected_id(), "fog":fog_picker.get_selected_id(),
        "weather":weather_picker.get_selected_id(),
        "biome":biome_picker.get_selected_id(),
        "economy":economy_picker.get_selected_id(), "objective":relay_picker.get_selected_id(),
        "balance":balance_picker.get_selected_id(), "first":first_picker.get_selected_id(),
        "seed":int(map_seed_picker.value)
    })
    _reveal_screen(skirmish_setup)
    AdBreak.take(self)

func _open_faction_selection() -> void:
    skirmish_setup.hide()
    faction_selector.open_for(skirmish_setup.selected_factions)
    _reveal_screen(faction_selector)

func _cancel_faction_selection() -> void:
    faction_selector.hide()
    _reveal_screen(skirmish_setup)

func _confirm_faction_selection(values: Dictionary) -> void:
    if not Identity.is_valid(values):
        return
    skirmish_setup.set_factions(values)
    faction_selector.hide()
    _reveal_screen(skirmish_setup)

func _back_from_skirmish() -> void:
    _pending_visual_factions.clear()
    skirmish_setup.hide()
    if _lan_creating:
        _open_lan_screen()
        return
    _reveal_screen(home_menu)

func _start_skirmish_setup(configuration: Dictionary) -> void:
    _take_configuration(configuration)
    _new_game()

func _take_configuration(configuration: Dictionary) -> void:
    scenario_picker.select(int(configuration["scenario"]))
    map_size_picker.select(int(configuration["size"]))
    roster_picker.select(int(configuration["roster"]))
    fog_picker.select(int(configuration["fog"]))
    weather_picker.select(int(configuration.get("weather",0)))
    biome_picker.select(int(configuration.get("biome",0)))
    weather_cycle_picker.select(int(configuration.get("weather_cycle",0)))
    economy_picker.select(int(configuration["economy"]))
    relay_picker.select(int(configuration["objective"]))
    balance_picker.select(int(configuration["balance"]))
    first_picker.select(int(configuration["first"]))
    map_seed_picker.value = int(configuration["seed"])
    var target:Variant = configuration.get("signal_target")
    _pending_signal_target = target if target is int and target in SkirmishSetup.SIGNAL_TARGETS else SkirmishSetup.Relays.DEFAULT_TARGET
    _pending_evolution = configuration.get("evolution",false)
    _pending_format = str(configuration.get("format",""))
    _pending_nations = configuration.get("nations",[])
    _pending_without = configuration.get("without",[])
    _pending_visual_factions = Identity.resolved(configuration.get("factions",{}))
    _pending_enemy_intel_basic = int(configuration.get("enemy_intel",0)) == 1
    board.computer_level = str(configuration.get("level",""))
    board.round_limit = int(configuration.get("rounds",0))

func _open_arsenal_from_home() -> void:
    home_menu.hide()
    _gallery_from_home = true
    _open_unit_art_gallery()

func _close_arsenal_screen() -> void:
    unit_art_gallery.hide()
    _return_home_from_arsenal()

func _return_home_from_arsenal() -> void:
    if _gallery_from_home:
        _gallery_from_home = false
        _show_home_menu()

# --- match between two phones over Wi-Fi ---------------------------------

func _open_lan_screen() -> void:
    _lan_creating = false
    skirmish_setup.set_duel(false)
    home_menu.hide()
    _show_lan_start()
    _reveal_screen(lan_screen)

func _show_lan_start(note: String = "") -> void:
    lan_screen.show_start(note,not LanMatch.unfinished().is_empty(),LanMatch.last_code())

# The duel this phone was keeping when Android closed the game.
func _restore_lan_match() -> void:
    var kept: Dictionary = LanMatch.unfinished()
    if kept.is_empty():
        _show_lan_start("Esa partida ya no se puede recuperar.")
        return
    _new_lan_match()
    if not lan_match.resume(kept):
        _leave_lan_match("Este teléfono no está en ninguna red Wi-Fi. Conéctate a una o activa el punto de acceso y vuelve a intentarlo.")
        return
    lan_match.rival_arrived.connect(_begin_lan_battle)
    board.play_remote(lan_match,kept["state"])
    _set_compact_hud(OS.has_feature("mobile"))
    _sync_restored_battle()
    _refresh_lan()
    _reveal_screen(lan_screen)

func _close_lan_screen() -> void:
    lan_screen.hide()
    _reveal_screen(home_menu)

func _create_lan_match() -> void:
    lan_screen.hide()
    _prepare_skirmish()
    _lan_creating = true
    skirmish_setup.set_duel(true)

func _new_lan_match() -> void:
    lan_match = LanMatch.new()
    lan_match.computer_in_background = BattleViewMode.always_3d()
    add_child(lan_match)
    lan_match.status_changed.connect(_refresh_lan)

func _host_lan_match() -> void:
    _lan_creating = false
    skirmish_setup.set_duel(false)
    _new_lan_match()
    if not lan_match.host(board.state):
        _leave_lan_match("Este teléfono no está en ninguna red Wi-Fi. Conéctate a una o activa el punto de acceso y vuelve a intentarlo.")
        return
    lan_match.rival_arrived.connect(_begin_lan_battle)
    board.play_remote(lan_match,{})
    _refresh_lan()
    _reveal_screen(lan_screen)

func _join_lan_match(code: String) -> void:
    _new_lan_match()
    lan_match.joined.connect(_enter_lan_battle)
    lan_match.finished.connect(_leave_lan_match)
    if not lan_match.join(code):
        _leave_lan_match("Ese código no es válido. Revisa las diez letras y números.")
        return
    _refresh_lan()

func _enter_lan_battle() -> void:
    _close_results_screen()
    board.play_remote(lan_match,lan_match.view)
    _set_compact_hud(OS.has_feature("mobile"))
    _sync_restored_battle()
    _resume_lan_battle()

# The first phone: its board has just been dealt with the people who came.
func _begin_lan_battle() -> void:
    if lan_match.teams():
        board.message = "Partida por Wi-Fi."
        _sync_restored_battle()
    _resume_lan_battle()

func _resume_lan_battle() -> void:
    lan_screen.hide()
    _refresh_lan()
    _schedule_default_battle_3d()

func _next_lan_network() -> void:
    lan_match.next_network()
    _refresh_lan()

# Back to the battle that was saved before the match.
func _leave_lan_match(note: String = "") -> void:
    _close_live_3d_for_navigation()
    _close_results_screen()
    board.stop_remote()
    lan_match.leave()
    lan_match.queue_free()
    lan_match = null
    board.ai_enabled = true
    if board.autosave_enabled == false:
        if not board.resume_autosave():
            board.new_game()
        board.autosave_enabled = true
        _sync_restored_battle()
    _refresh_lan()
    _show_lan_start(note)
    _reveal_screen(lan_screen)

func _lan_forbids() -> bool:
    if lan_match == null:
        return false
    board.message = "No disponible en una partida por Wi-Fi."
    return true

func _refresh_lan() -> void:
    if _lan_notice == null:
        var layer := CanvasLayer.new()
        layer.layer = 40
        add_child(layer)
        _lan_notice = PanelContainer.new()
        _lan_notice.name = "AvisoWifi"
        _lan_notice.add_theme_stylebox_override("panel",GameUiTheme.box_style(Color("#102332F2"),GameUiTheme.GOLD,9,9))
        _lan_notice.theme = theme
        layer.add_child(_lan_notice)
        _lan_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
        _lan_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
        _lan_notice.offset_top = 74
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation",14)
        _lan_notice.add_child(row)
        _lan_notice_text = Label.new()
        _lan_notice_text.add_theme_font_size_override("font_size",18)
        row.add_child(_lan_notice_text)
        var options := Button.new()
        options.text = "OPCIONES"
        options.custom_minimum_size = Vector2(110,44)
        options.pressed.connect(_show_home_menu)
        _lan_relief = Button.new()
        _lan_relief.text = "QUE SIGA LA IA"
        _lan_relief.custom_minimum_size = Vector2(160,44)
        _lan_relief.pressed.connect(func(): lan_match.relieve())
        row.add_child(_lan_relief)
        GameUiTheme.emphasize(_lan_relief,"primary")
        row.add_child(options)
        GameUiTheme.emphasize(options,"secondary")
        lan_screen.visibility_changed.connect(_refresh_lan)
    if lan_match == null:
        _lan_notice.hide()
        return
    var status: String = lan_match.status()
    _lan_notice_text.text = status
    var missed: bool = not lan_match.missed().is_empty()
    _lan_relief.visible = missed and lan_match.hosting
    _lan_notice.visible = lan_match.arrived and (missed or not lan_match.connected) and not lan_screen.visible and int(board.state.get("winner",-1)) == -1
    var page := "playing" if lan_match.arrived else ("waiting" if lan_match.hosting else "joining")
    if page != "playing" and lan_match.teams():
        page = "lobby"
    lan_screen.show_match(page,lan_match.code if lan_match.hosting else "",status,lan_match.networks.size())
    lan_screen.show_seats(lan_match.seats,lan_match.command,lan_match.hosting)

func _open_credits_from_home() -> void:
    home_menu.hide()
    command_menu.hide()
    home_credits_menu.open_for()
    _reveal_screen(home_credits_menu)

func _close_credits_from_home() -> void:
    home_credits_menu.hide()
    _reveal_screen(home_menu)

func _open_academy_from_home() -> void:
    _open_settings_from_home(2)

func _open_settings_from_home(category: int = 0) -> void:
    home_menu.hide()
    command_menu.hide()
    _command_from_home = false
    home_settings_menu.academy = category == 2
    home_settings_menu.open_for(board,_minimap_preference,category)
    _reveal_screen(home_settings_menu)

func _apply_home_setting(key: String) -> void:
    match key:
        "ranges","fps":
            _toggle_view_option(key)
        "minimap_enabled":
            _toggle_minimap()
        "battery_saver":
            _toggle_battery_saver()
        "ai_detailed":
            _toggle_ai_speed()
        "full_screen":
            _toggle_full_screen_battle()
        _:
            return
    home_settings_menu.sync_from(board,_minimap_preference)

# Graphics options save themselves (GraphicsPreferences); an existing 3D view
# applies them to its current scene without rebuilding it.
func _on_graphics_changed(_key: String) -> void:
    if battle_3d_view != null and is_instance_valid(battle_3d_view):
        battle_3d_view.apply_graphics_preferences()

func _close_settings_from_home() -> void:
    home_settings_menu.hide()
    _reveal_screen(home_menu)

func _close_command_menu() -> void:
    command_menu.hide()
    if _command_from_home:
        _show_home_menu()

func _close_objectives_radar() -> void:
    objectives_panel.hide()
    objectives_scrim.hide()

func _radar_viewer() -> int:
    # Hotseat has no implicit default viewer: an unconfirmed side may
    # not expose either player's public-facing private army or balance.
    if not is_instance_valid(board):
        return -1
    if board.ai_enabled:
        return 0
    var side: Variant = board.state.get("faction")
    return side if side is int and side in [0,1] else -1

func _open_objectives_radar() -> void:
    if objectives_panel == null or board == null:
        return
    command_menu.hide()
    objectives_scrim.show()
    objectives_panel.open_with_state(board.state,_radar_viewer(),board.ai_enabled,_site_navigation_context_available())
    _reveal_screen(objectives_panel)

func _open_tactical_alerts() -> void:
    if objectives_panel == null or board == null:
        return
    command_menu.hide()
    objectives_scrim.show()
    objectives_panel.open_alerts_with_state(board.state,_radar_viewer(),board.ai_enabled,_site_navigation_context_available())
    _reveal_screen(objectives_panel)

# These routes change selection, unlike the camera-only minimap. A stale
# signal must respect the same locks as the tactical navigation buttons.
func _site_navigation_context_available() -> bool:
    if not _navigation_context_available():
        return false
    var winner: Variant = board.state.get("winner")
    var side: Variant = board.state.get("faction")
    return winner is int and winner == -1 and side is int and side in [0,1] and Identity.Commands.at_the_controls(board.state,board.ai_enabled)

func _focus_located_friendly(unit_id: String) -> bool:
    if unit_id.is_empty() or not board.state.get("units") is Array or not board.state.get("terrain") is Array or not Rules.valid_terrain(board.state["terrain"]):
        return false
    var match_unit: Dictionary = {}
    for unit in board.state["units"]:
        if not unit is Dictionary or not unit.get("id") is String or unit["id"] != unit_id:
            continue
        if not match_unit.is_empty():
            return false # Ambiguous identity must never change selection.
        match_unit = unit
    if match_unit.is_empty() or not match_unit.get("faction") is int or match_unit["faction"] != _radar_viewer() or not match_unit.get("hp") is int or match_unit["hp"] <= 0 or not match_unit.get("pos") is Vector2i:
        return false
    var cell: Vector2i = match_unit["pos"]
    if not board.focus_view_cell(cell):
        return false
    board.cancel_selection()
    board.selected_id = unit_id
    board.inspected_cell = cell
    _show_in_3d = cell
    return true

func _locate_objective_site(cell: Vector2i, category: String) -> void:
    if not _site_navigation_context_available() or category not in ["site","relay"]:
        return
    var snapshot: Dictionary = ObjectivesData.build(board.state,_radar_viewer())
    var known := false
    var choices: Array = snapshot.get("relays",[]) if category == "relay" else snapshot.get("sites",[])
    for item in choices:
        if item is Dictionary and item.get("pos",null) == cell:
            known = true
            break
    if not known or not board.focus_view_cell(cell):
        return
    board.cancel_selection()
    board.inspected_cell = cell
    _show_in_3d = cell
    board.message = "Objetivo localizado. Las órdenes tácticas siguen necesitando confirmación."
    board.queue_redraw()
    _close_objectives_radar()

func _locate_objective_unit(unit_id: String) -> void:
    if not _site_navigation_context_available():
        return
    var snapshot: Dictionary = TacticalAlerts.build(board.state,_radar_viewer(),board.ai_enabled)
    var allowed := false
    for item in snapshot.get("rows",[]):
        if item is Dictionary and str(item.get("kind","")) == "unit" and str(item.get("id","")) == unit_id:
            allowed = true
            break
    if not allowed:
        # Preserve the existing objective radar's own read-only alert rows.
        var old: Dictionary = ObjectivesData.build(board.state,_radar_viewer())
        for item in old.get("alerts",[]):
            if item is Dictionary and str(item.get("id","")) == unit_id:
                allowed = true
                break
    if not allowed or not _focus_located_friendly(unit_id):
        return
    board.message = "Unidad localizada. Comprueba sus estadísticas antes de ordenar."
    board.queue_redraw()
    _close_objectives_radar()

func _surrender_battle() -> void:
    if board.surrender():
        _close_command_menu()

func _close_results_screen() -> void:
    if results_panel != null:
        results_panel.hide()
    if results_scrim != null:
        results_scrim.hide()

func _close_live_3d_for_navigation(restore_map_focus: bool = true) -> void:
    _resume_default_3d_after_overlay = false
    if is_instance_valid(battle_3d_view) and battle_3d_view.visible:
        battle_3d_view.close_view(restore_map_focus)

func _open_results_screen() -> void:
    if results_panel == null:
        return
    if not results_panel.open_for(board.state,_results_viewer()):
        _close_results_screen()
        return
    # A confirmed final 3D attack rebuilds and raises its viewport before
    # Main observes the winner. Release that modal before showing results,
    # just as end-turn and asynchronous AI completion already do.
    _close_live_3d_for_navigation()
    _close_building_info() # It would stay on top of the report.
    # Closing the report to look at the field shows it in 3D again.
    _resume_default_3d_after_overlay = _default_live_3d
    if objectives_panel != null and objectives_panel.visible:
        _close_objectives_radar()
    command_menu.hide()
    results_scrim.show()
    _reveal_screen(results_panel)

func _results_new_battle() -> void:
    _close_results_screen()
    _prepare_skirmish()

func _results_to_home() -> void:
    _close_results_screen()
    _show_home_menu()

func _power_cue()->void:
    var available:=false
    if board.can_develop():
        available=preload("res://scripts/core/CommanderPowers.gd").describe(board.state).ready
    command_menu_button.text="MANDO · PODER LISTO" if available else "CENTRO DE MANDO"
    compact_menu_button.text="Poder" if available else "Menú"
    if immersive_battle_hud!=null:
        var access:Button=immersive_battle_hud.menu_button
        access.text="★" if available else "☰"
        access.tooltip_text="Poder listo · Mando → Evolución" if available else "Centro de mando y ajustes"
        access.modulate=Color("#ffdc72") if available else Color.WHITE

func _open_command_menu() -> void:
    _command_from_home = false
    var section := "Producción" if board.selected_factory_pos != Vector2i(-1,-1) else ("Ejército" if not board.selected_id.is_empty() or not board.inspected_enemy_id.is_empty() else "Batalla")
    command_menu.open_for(board,section)
    _reveal_screen(command_menu)

func _locate_capture_unit(unit_id: String, site_pos: Vector2i) -> void:
    if not _site_navigation_context_available():
        return
    var viewer: int = _radar_viewer()
    var view: Dictionary = SiteInteraction.describe(board.state,site_pos,viewer)
    var authorized := false
    var can_move := false
    for candidate in view.get("capturers",[]):
        if str(candidate.get("id","")) == unit_id:
            authorized = true
            can_move = bool(candidate.get("ready",false))
            break
    if not authorized or not _focus_located_friendly(unit_id):
        return
    board.message = ("Capturador localizado. Selecciona la instalación para planear movimiento." if can_move
        else "Capturador localizado. No tiene movimiento disponible este turno.")
    board.queue_redraw()

func _open_site_production(site_pos: Vector2i) -> void:
    if not _site_navigation_context_available():
        return
    var viewer: int = _radar_viewer()
    var view: Dictionary = SiteInteraction.describe(board.state,site_pos,viewer)
    if not bool(view.get("production",false)) or not board.focus_view_cell(site_pos):
        return
    board.cancel_selection()
    board.selected_factory_pos = site_pos
    board.inspected_cell = site_pos
    board.queue_redraw()
    if building_info_panel != null:
        _dismissed_building_cell = site_pos
        building_info_panel.hide()
    command_menu.open_for(board,"Producción",true)
    _reveal_screen(command_menu)

func _focus_command_unit(unit_id: String) -> void:
    if not _site_navigation_context_available() or not _focus_located_friendly(unit_id):
        return
    board.queue_redraw()
    command_menu.hide()

func _purchase_command_unit(role: String) -> void:
    if board.buy_selected(role):
        command_menu.hide()
    else:
        command_menu.refresh()

func _save_display_preferences() -> void:
    var saved := DisplayPrefs.save_config({
        "isometric":board.iso_enabled,
        "battery_saver":board.battery_saver,
        "ai_detailed":board.ai_detailed,
        "minimap_enabled":_minimap_preference
    })
    if is_instance_valid(home_settings_menu):
        home_settings_menu.show_display_save_result(saved)
    if not saved:
        board.message = "No se pudieron guardar los ajustes visuales."

func _apply_minimap_visibility() -> void:
    # The existing minimap projects the isometric camera; hide it in classic
    # view rather than showing a misleading viewport or inert tap handler.
    var enabled: bool = _minimap_preference and board.iso_enabled
    battle_minimap.visible = enabled
    minimap_caption.visible = enabled
    if minimap_shell != null:
        minimap_shell.visible = enabled
    command_menu.minimap_enabled = _minimap_preference
    # The compact radar is a different control from the sidebar minimap.
    # Keep the same persisted setting across both camera modes and live 3D.
    if immersive_battle_hud != null:
        immersive_battle_hud.radar_panel.visible = _minimap_preference
        if _minimap_preference:
            immersive_battle_hud.radar.queue_redraw()
    if is_instance_valid(battle_3d_view) and battle_3d_view.immersive_hud != null:
        battle_3d_view.set_radar_preference(_minimap_preference)
    _minimap_view_key = -1
    if enabled:
        battle_minimap.queue_redraw()

func _toggle_minimap() -> void:
    _minimap_preference = not _minimap_preference
    _apply_minimap_visibility()
    _save_display_preferences()
    if command_menu != null:
        command_menu.refresh_settings_controls()

# The 3D view reads it every time it opens over a battle.
func _toggle_full_screen_battle() -> void:
    if not BattleViewMode.set_full_screen(not BattleViewMode.full_screen()):
        board.message = "No se pudieron guardar los ajustes visuales."
    if command_menu != null:
        command_menu.refresh_settings_controls()

func _toggle_view_option(key: String) -> void:
    var saved: bool = (BattleViewMode.set_ranges(not BattleViewMode.ranges()) if key == "ranges"
        else BattleViewMode.set_fps(not BattleViewMode.fps()))
    if not saved:
        board.message = "No se pudieron guardar los ajustes visuales."
    if command_menu != null:
        command_menu.refresh_settings_controls()

func _toggle_ai_speed() -> void:
    board.set_ai_detailed(not board.ai_detailed)
    _save_display_preferences()
    if command_menu != null:
        command_menu.refresh_settings_controls()
    if home_settings_menu != null:
        home_settings_menu.sync_from(board,_minimap_preference)

func _toggle_battery_saver() -> void:
    board.set_battery_saver(not board.battery_saver)
    battery_saver_button.text = ("Ahorro de batería: activado"
        if board.battery_saver else "Ahorro de batería: desactivado")
    _save_display_preferences()
    if command_menu != null:
        command_menu.refresh_settings_controls()

# Android matches enter live 3D by default, but opaque navigation and
# terminal screens never start an invisible GPU scene. The flat board under
# it stays hidden (Edwin, 24-dic: no way to change the game to 2D).
func _show_flat_board(shown: bool) -> void:
    for layer in [main_layout,battle_hud_overlay]:
        if is_instance_valid(layer):
            layer.modulate.a = 1.0 if shown else 0.0
    # What is transparent is drawn all the same: its map took 0.2 s to make
    # while the battle was being prepared.
    if is_instance_valid(board):
        board.covered = not shown

func _schedule_default_battle_3d() -> void:
    # Confirmation dialogs can still be closing in the deferred frame.
    # Retain the request until the actual battlefield becomes available.
    _resume_default_3d_after_overlay = _default_live_3d
    if _resume_default_3d_after_overlay:
        call_deferred("_prepare_default_battle_3d")

# Android (21-dic): the first 3D opening built every model in one go and left
# the screen frozen for seconds. The missing ones are now prepared one per
# frame under a progress screen; then the battle opens as always. With nothing
# missing it opens in the same frame.
func _prepare_default_battle_3d() -> void:
    var pending: Array[Dictionary] = []
    if _default_3d_can_open():
        var viewer: int = 0 if board.ai_enabled else int(board.state.get("faction",0))
        var prefer: bool = battle_3d_view._prefer_high_quality if is_instance_valid(battle_3d_view) else _default_high_quality_3d
        var high_quality: bool = prefer and not board.battery_saver
        pending = BattleTerrain.pending_models(board.state,viewer,high_quality)
        if not pending.is_empty():
            _ready_battle_loading()
            # The screen must be on display before the first long step.
            if _battle_loading.advance(pending.size()):
                BattleTerrain.prepare_model(board.state,viewer,high_quality,pending[0])
            return
    _open_default_battle_3d()
    # Its units are at hand, but it is the first one with these biomes and
    # effects: they are still drawn little by little.
    if _live_3d_covers_board() and not (is_instance_valid(_battle_loading) and _battle_loading.visible):
        if BattleLoading.Warmup.strange(battle_3d_view.preview) >= BattleLoading.FEW:
            _ready_battle_loading()
            _battle_loading.appear()
        else:
            BattleLoading.Warmup.slip(battle_3d_view.preview)
    if is_instance_valid(_battle_loading) and not (_live_3d_covers_board() and _battle_loading.reveal(battle_3d_view._scene)):
        _battle_loading.finish()

func _ready_battle_loading() -> void:
    if not is_instance_valid(_battle_loading):
        _battle_loading = BattleLoading.new()
        add_child(_battle_loading)
    if not _battle_loading.visible:
        _battle_loading.present(board.state,0 if board.ai_enabled else int(board.state.get("faction",0)),bool(board.ai_enabled))

func _default_3d_can_open() -> bool:
    if not _default_live_3d or board == null or board.state.is_empty():
        return false
    if is_instance_valid(main_layout) and not main_layout.visible:
        return false # A whole-screen menu over the battle, such as the saved games.
    if is_instance_valid(results_panel) and results_panel.visible:
        return false
    if _terminal_results_blocked() or not board.pending_order.is_empty():
        return false
    if (is_instance_valid(command_menu) and command_menu.visible) or (is_instance_valid(objectives_panel) and objectives_panel.visible):
        return false
    return not (is_instance_valid(battle_3d_view) and battle_3d_view.visible)

func _open_default_battle_3d() -> void:
    if not _default_live_3d:
        _resume_default_3d_after_overlay = false
        return
    if board == null or board.state.is_empty():
        _resume_default_3d_after_overlay = false
        return
    if is_instance_valid(main_layout) and not main_layout.visible:
        return
    if is_instance_valid(results_panel) and results_panel.visible:
        return
    if _terminal_results_blocked() or not board.pending_order.is_empty():
        return
    if (is_instance_valid(command_menu) and command_menu.visible) or (is_instance_valid(objectives_panel) and objectives_panel.visible):
        return
    _resume_default_3d_after_overlay = false
    if not is_instance_valid(battle_3d_view) or not battle_3d_view.visible:
        _open_battle_3d()

func _open_battle_3d() -> void:
    # Lazy allocation on first actual battle, not in the home menu.
    if board == null or board.state.is_empty():
        return
    if not board.pending_order.is_empty():
        board.message = "Confirma o cancela la orden antes de abrir el mapa 3D."
        board.queue_redraw()
        return
    if battle_3d_view == null or not is_instance_valid(battle_3d_view):
        battle_3d_view = BattleView3D.new()
        battle_3d_view._prefer_high_quality = _default_high_quality_3d
        battle_3d_view.name = "Batalla3DConCuatroBiomasV20"
        add_child(battle_3d_view)
        # 2D keeps its own camera on return. A previous 3D selection is
        # not a request to move it. Explicit new/load replaces both cameras.
        battle_session_replaced.connect(battle_3d_view.clear_camera_bookmark)
        # Live 3D shares the same safe battle actions and real command menus.
        # Menu and Objectives close the 3D viewport before opening their
        # existing interfaces, preventing modal input from leaking through.
        battle_3d_view.connect("command_center_requested",func():
            _resume_default_3d_after_overlay = _default_live_3d
            _open_command_menu())
        battle_3d_view.connect("objectives_requested",func():
            _resume_default_3d_after_overlay = _default_live_3d
            _open_objectives_radar())
        battle_3d_view.connect("end_turn_requested",Callable(self,"_end_turn"))
        battle_3d_view.connect("resupply_requested",Callable(self,"_resupply_unit"))
        battle_3d_view.connect("site_production_requested",func(site_pos: Vector2i):
            _resume_default_3d_after_overlay = _default_live_3d
            _open_site_production(site_pos))
    if not battle_3d_view.open_from_board(board):
        # The only case left that shows the flat board: a battle that could
        # not be drawn in 3D must still be playable.
        _show_flat_board(true)
        board.message = "No se pudo abrir el terreno 3D de esta partida."
        board.queue_redraw()
    else:
        _show_flat_board(not _default_live_3d)
        # The live view is created lazily; apply settings even on first open.
        _apply_minimap_visibility()
        _hide_2d_cards_under_3d()
        if _show_in_3d != Vector2i(-1,-1):
            battle_3d_view.point_out(_show_in_3d)
    _show_in_3d = Vector2i(-1,-1)

# True while the live 3D battle covers the 2D board and its HUD overlay.
func _live_3d_covers_board() -> bool:
    return is_instance_valid(battle_3d_view) and battle_3d_view.visible

# The 2D overlay cards use a high z_index: they would be drawn above the
# 3D view while every tap goes to the 3D view, so they could not be closed.
func _hide_2d_cards_under_3d() -> void:
    if not _live_3d_covers_board():
        return
    if building_info_panel != null:
        building_info_panel.hide()
    if unit_detail_panel != null:
        unit_detail_panel.hide()

func _toggle_isometric_view() -> void:
    board.set_isometric(not board.iso_enabled)
    board.frame_player_force()
    iso_view_button.text = "Vista clásica" if board.iso_enabled else "Vista isométrica"
    camera_reset.text = "Centrar isométrico" if board.iso_enabled else "Centrar cámara"
    _apply_minimap_visibility()
    _save_display_preferences()
    if command_menu != null:
        command_menu.refresh_settings_controls()

func _open_unit_art_gallery() -> void:
    if unit_art_gallery != null:
        unit_art_gallery.open_for()
        _reveal_screen(unit_art_gallery)

func _open_story_selector(chapter_id: int = 0) -> void:
    _startup_navigation_pending = false
    # The 50-chapter overview is presentation-only; it cannot spend a turn,
    # replace an autosave or start an unimplemented chapter.
    home_menu.hide()
    saved_matches_menu.hide()
    skirmish_setup.hide()
    command_menu.hide()
    if chapter_id > 0:
        story_chapter_menu.focus_chapter(chapter_id)
    _reveal_screen(story_chapter_menu)
    AdBreak.take(self)

func _story_to_home() -> void:
    story_chapter_menu.hide()
    _reveal_screen(home_menu)

func _launch_story_chapter(chapter_id: int) -> void:
    # A finished chapter opens on its result, as always.
    if CampaignAccess.act_status((chapter_id-1)/10).get(chapter_id) != "completed":
        CampaignShell.announce(get_tree(),chapter_id)
    # Guard against stale UI signals and future chapters without real scenes.
    if chapter_id == 1:
        _open_campaign()
    elif chapter_id == 2 and CampaignAccess.can_start_c02():
        _open_chapter(chapter_id)
    elif chapter_id == 3 and CampaignAccess.can_start_c03():
        _open_chapter(chapter_id)
    elif chapter_id == 4 and CampaignAccess.can_start_c04():
        _open_chapter(chapter_id)
    elif chapter_id == 5 and CampaignAccess.can_start_c05():
        _open_chapter(chapter_id)
    elif chapter_id == 6 and CampaignAccess.can_start_c06():
        _open_chapter(chapter_id)
    elif chapter_id == 7 and CampaignAccess.can_start_c07():
        _open_chapter(chapter_id)
    elif chapter_id == 8 and CampaignAccess.can_start_c08():
        _open_chapter(chapter_id)
    elif chapter_id == 9 and CampaignAccess.can_start_c09():
        _open_chapter(chapter_id)
    elif chapter_id == 10 and CampaignAccess.can_start_c10():
        _open_chapter(chapter_id)
    elif chapter_id == 11 and CampaignAccess.can_start_c11():
        _open_chapter(chapter_id)
    elif chapter_id == 12 and CampaignAccess.can_start_c12():
        _open_chapter(chapter_id)
    elif chapter_id == 13 and CampaignAccess.can_start_c13():
        _open_chapter(chapter_id)
    else:
        var scene: String = CampaignAccess.scenario_scene(chapter_id)
        if not scene.is_empty():
            _open_chapter(chapter_id,scene)

func _open_chapter(number: int, scene: String = "") -> void:
    Curtain.open(get_tree(),number,scene if not scene.is_empty() else "res://scenes/CampaignChapter%02d.tscn" % number)

func _open_campaign() -> void:
    # Main keeps the existing skirmish autosave unchanged. Campaign resumes
    # independently when its own scene opens.
    _open_chapter(1)

func _open_faction_gallery() -> void:
    if faction_gallery != null:
        faction_gallery.popup_centered_ratio(0.85)
