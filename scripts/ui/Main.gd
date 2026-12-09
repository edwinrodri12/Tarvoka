extends Control

const BoardScript = preload("res://scripts/ui/TouchBoard.gd")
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
const SettingsHomeScreen = preload("res://scripts/ui/SettingsHomeScreen.gd")
const StoryChapterMenu = preload("res://scripts/ui/StoryChapterMenu.gd")
const CampaignAccess = preload("res://scripts/core/CampaignAccess.gd")
const SavedMatchesMenu = preload("res://scripts/ui/SavedMatchesMenu.gd")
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
const DisplayPrefs = preload("res://scripts/ui/DisplayPreferences.gd")
const GameUiTheme = preload("res://scripts/ui/GameUiTheme.gd")
const TurnReadout = preload("res://scripts/ui/BattleTurnReadout.gd")
const QuickNavigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const BattleView3D = preload("res://scripts/ui/Battle3DMapView.gd")
const ImmersiveHud = preload("res://scripts/ui/ImmersiveBattleHud.gd")
const MoveRiskData = preload("res://scripts/ui/MoveRiskComparison.gd")
const MoveRiskCard = preload("res://scripts/ui/MoveRiskCard.gd")
const DestinationComparison = preload("res://scripts/ui/DestinationComparison.gd")
const DestinationComparisonPanel = preload("res://scripts/ui/DestinationComparisonPanel.gd")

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
var _terminal_projection_key: Array = []
var _terminal_match_signature := -1
var terminal_summary_refresh_count := 0
var _startup_navigation_pending := false
var objectives_scrim: ColorRect
var objectives_button: Button
var compact_objectives_button: Button
var sidebar_alerts_button: Button
var compact_alerts_button: Button
var expanded_alerts_button: Button
var _tactical_alerts_snapshot: Dictionary = {}
var _quick_navigation_snapshot: Dictionary = {}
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
var home_credits_menu: Control
var home_settings_menu: Control
var story_chapter_menu: Control
var saved_matches_menu: Control
var _command_from_home := false
var _gallery_from_home := false
var skirmish_setup: Control
var faction_selector: Control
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

func _ready() -> void:
    # Install the same game-grade visual language on all native Godot menus,
    # so opening a submenu no longer falls back to developer-theme widgets.
    theme = GameUiTheme.create_theme()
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
    sidebar_alerts_button.tooltip_text = "Prioridades propias, fábricas disponibles y objetivos observados"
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
    battle_3d_button.tooltip_text = "Mapa tridimensional real; inspecciona casillas y confirma órdenes desde el motor tactico"
    battle_3d_button.custom_minimum_size.y = 51
    battle_3d_button.pressed.connect(_open_battle_3d)
    panel.add_child(battle_3d_button)
    battery_saver_button = Button.new()
    battery_saver_button.text = "Ahorro de batería: desactivado"
    battery_saver_button.custom_minimum_size.y = 43
    battery_saver_button.tooltip_text = "Reduce animación ambiental; las órdenes y ataques mantienen sus efectos"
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
    unit_art_gallery_button = Button.new()
    unit_art_gallery_button.text = "Vista previa: 32 unidades"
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
    _refresh_strategic_header(summary_key)
    # Compact controls mirror exactly the same guards as the full sidebar.
    # Never bypass pending-order confirmation or turn ownership.
    var command_locked:bool=board.campaign_locked or board._ai_running
    var pending_available:bool=_public_pending_available()
    compact_confirm.disabled = int(board.state.get("winner",-1)) == -1 and not pending_available
    compact_confirm.text = "Resultados" if int(board.state.get("winner",-1)) != -1 else ("No disponible" if not board.pending_order.is_empty() and not pending_available else ("Atacar" if str(board.pending_order.get("kind","")) == "attack" else "Confirmar"))
    compact_cancel.disabled = board.pending_order.is_empty() and board.selected_id.is_empty() and board.inspected_enemy_id.is_empty() and board.selected_factory_pos == Vector2i(-1,-1)
    compact_end_turn.disabled = command_locked or int(board.state.get("winner",-1)) != -1 or not board.pending_order.is_empty() or (board.ai_enabled and int(board.state.get("faction",0)) != 0)
    _refresh_legacy_purchase(summary_key)
    _update_text(economy_event,board.last_economy_report)
    economy_event.visible = board.state.has("economy") and not board.last_economy_report.is_empty()
    _update_text(enemy_turn_label, board.last_enemy_turn_report)
    enemy_turn_label.visible = not board.last_enemy_turn_report.is_empty()
    _update_text(autosave_alert, board.autosave_warning)
    autosave_alert.visible = not board.autosave_warning.is_empty()
    var winner := int(board.state.get("winner", -1))
    battlefield_status.visible = winner == -1
    order_preview_label.visible = winner == -1 and not board.pending_order.is_empty()
    end_button.disabled = compact_end_turn.disabled
    cancel_button.disabled = compact_cancel.disabled
    confirm_button.disabled = compact_confirm.disabled
    confirm_button.text = "Ver resultados" if winner != -1 else ("Orden no disponible" if not board.pending_order.is_empty() and not pending_available else ("Confirmar ataque" if str(board.pending_order.get("kind","")) == "attack" else ("Confirmar movimiento" if str(board.pending_order.get("kind","")) == "move" else "Confirmar orden")))
    result_banner.visible = winner != -1
    _refresh_terminal_summary(summary_key,winner)
    if winner in [0,1]:
        _update_text(status_label, "Batalla terminada")
    else:
        var team_id: int = int(board.state.get("faction",0))
        var team_label := "Faccion %d" % (team_id+1)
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
    # Show final results only once per terminal state. Closing the panel to
    # inspect the field must never auto-open it again on subsequent frames.
    if results_panel != null:
        if winner == -1:
            _results_seen_signature = -1
            if results_panel.visible:
                _close_results_screen()
        else:
            if _terminal_match_signature != _results_seen_signature and not _terminal_results_blocked():
                _results_seen_signature = _terminal_match_signature
                _open_results_screen()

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
    if _startup_navigation_pending:
        return true
    for screen in [home_menu,home_settings_menu,home_credits_menu,
            story_chapter_menu,saved_matches_menu,skirmish_setup,
            faction_selector,unit_art_gallery]:
        if is_instance_valid(screen) and screen.visible:
            return true
    return is_instance_valid(new_game_dialog) and new_game_dialog.visible

# The terminal text and its match signature depend on the authoritative
# state, not on render time. Preserve the separate seen signature so a
# successful load of the same save still reopens results on demand.
func _refresh_terminal_summary(summary_key: int, winner: int) -> void:
    if winner == -1:
        _terminal_projection_key.clear()
        _terminal_match_signature = -1
        return
    var key: Array = [summary_key,winner,_radar_viewer()]
    if key == _terminal_projection_key:
        return
    _terminal_projection_key = key
    terminal_summary_refresh_count += 1
    _terminal_match_signature = hash([winner,board.state.get("units",[]),
        board.state.get("economy",{}),board.state.get("control",{})])
    var banner: Dictionary = ResultsData.banner(board.state,_radar_viewer())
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
    return ResultsData.banner(board.state,_radar_viewer())["summary"]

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
            resupply_button.text = "Recargar municion +%d (%d cr.)" % [int(supply_order["ammo"]), int(supply_order["cost"])]
        if int(supply_order["cargo_ammo"]) + int(supply_order["cargo_fuel"]) > 0:
            resupply_button.text = "Reponer camion (%d cr.)" % int(supply_order["cost"])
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
        _update_text(economy_status, "RECURSOS: %d creditos | %d ciudades (+%d/turno) | %d bases." % [
            int(economy["credits"][economy_viewer]), own_city_count, Economy.income_for(economy,economy_viewer), own_factory_count
        ])
        _refresh_production_catalog()
        var site: Dictionary = Economy.site_at(economy,board.selected_factory_pos)
        var site_labels := {"factory":"Taller","armor_plant":"Fabrica de blindados","artillery_depot":"Centro de artilleria","drone_center":"Centro de drones","airbase":"Aerodromo","shipyard":"Astillero"}
        var site_label: String = str(site_labels.get(str(site.get("kind","")),"Base"))
        _update_text(factory_status, "%s (%d,%d) seleccionado" % [site_label,board.selected_factory_pos.x+1,board.selected_factory_pos.y+1] if not site.is_empty() else "Toca una base propia (F/B/A/D/H/P) y elige unidad.")

func _refresh_legacy_purchase(summary_key: int) -> void:
    var role: String = str(production_picker.get_item_metadata(production_picker.get_selected_id())) if production_picker.get_selected_id() >= 0 else ""
    var key: Array = [summary_key,role]
    if key == _legacy_purchase_key:
        return
    _legacy_purchase_key = key
    legacy_purchase_refresh_count += 1
    produce_button.disabled = not board.state.has("economy") or not board.can_purchase_selected(role) or int(board.state.get("winner",-1)) != -1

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
    board.message = "Unidad %s · %d/%d · %s. Sin órdenes ejecutadas." % [
        uid,int(candidate["index"]),int(candidate["total"]),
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
    board.save_game()

func _load_game(path: String = "user://tarvoka_battle_v1.json") -> bool:
    if board.load_game(path):
        # A successful restore is a new presentation lifecycle even when
        # the saved terminal state is identical to a previously seen match.
        # Rejected loads must not disturb the current results or renderer.
        _close_live_3d_for_navigation(false)
        _close_results_screen()
        _results_seen_signature = -1
        scenario_picker.select(board.current_scenario_id)
        biome_picker.select(Winter.index_for(board.state))
        var grid: Vector2i = board.map_dimensions()
        map_size_picker.select(0 if grid == Vector2i(10,8) else (1 if grid == Vector2i(24,18) else 2))
        balance_picker.select(1 if board.symmetric_setup else 0)
        roster_picker.select(2 if board.modern_roster else (1 if board.specialized_roster else 0))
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
        return true
    return false

func _new_game() -> void:
    var mode_name := "Simetrico" if balance_picker.get_selected_id() == 1 else "Entrenamiento"
    var fog_name := "niebla de guerra" if fog_picker.get_selected_id() == 1 else "mapa visible"
    var weather_name: String = Weather.label(str(Weather.TYPES[weather_picker.get_selected_id()]))
    weather_name += " (variable cada dos rondas)" if weather_cycle_picker.get_selected_id() == 1 else " (fijo)"
    var objective_name := "control de reles" if relay_picker.get_selected_id() == 1 else "eliminacion"
    var roster_name := "32 clases modernas" if roster_picker.get_selected_id() == 2 else ("5 clases experimentales" if roster_picker.get_selected_id() == 1 else "soldados clasicos")
    if roster_picker.get_selected_id() == 2:
        economy_picker.select(1)
    if economy_picker.get_selected_id() == 1 and roster_picker.get_selected_id() == 0:
        board.message = "La economia necesita formacion experimental. Seleccionala primero."
        return
    var urban_name := "ciudades/talleres" if economy_picker.get_selected_id() == 1 else "sin economia"
    var starter_name := "Azul" if first_picker.get_selected_id() == 0 else "Rojo"
    var dimensions: Vector2i = _selected_map_size()
    var map_name: String = "%s (%d × %d)" % [Scenarios.label(scenario_picker.get_selected_id()),dimensions.x,dimensions.y]
    var biome_name: String = Winter.label_for(
        Winter.from_index(biome_picker.get_selected_id()))
    if scenario_picker.get_selected_id() == Scenarios.RANDOM_SCENARIO_ID:
        map_name += " (semilla %d)" % int(map_seed_picker.value)
    new_game_dialog.dialog_text = "Iniciar %s en modo %s con %s, %s, %s, bioma %s, clima %s y objetivo %s? Comienza %s. Se reemplaza el autoguardado. La partida manual se conserva." % [map_name, mode_name, roster_name, fog_name, urban_name, biome_name, weather_name, objective_name, starter_name]
    var match_identity: Dictionary = _pending_visual_factions if Identity.is_valid(_pending_visual_factions) else Identity.from_state(board.state)
    if Identity.is_valid(match_identity):
        new_game_dialog.dialog_text += "\nBandos: %s contra %s (identidad visual)." % [
            Identity.name_for({Identity.STATE_FIELD:match_identity},0),
            Identity.name_for({Identity.STATE_FIELD:match_identity},1)]
    # Avoid opening a native modal in the headless test runner.
    if DisplayServer.get_name() != "headless":
        new_game_dialog.popup_centered()

func _confirm_new_game() -> void:
    if roster_picker.get_selected_id() == 2:
        economy_picker.select(1)
    if economy_picker.get_selected_id() == 1 and roster_picker.get_selected_id() == 0:
        board.message = "La economia requiere formacion experimental."
        return
    _close_live_3d_for_navigation(false)
    _close_results_screen()
    var seed: int = int(map_seed_picker.value) if scenario_picker.get_selected_id() == Scenarios.RANDOM_SCENARIO_ID else 0
    var next_identity: Dictionary = _pending_visual_factions if Identity.is_valid(_pending_visual_factions) else (Identity.from_state(board.state) if board.state.has(Identity.STATE_FIELD) else {})
    board.new_game(scenario_picker.get_selected_id(), balance_picker.get_selected_id() == 1, fog_picker.get_selected_id() == 1, relay_picker.get_selected_id() == 1, roster_picker.get_selected_id() != 0, economy_picker.get_selected_id() == 1, roster_picker.get_selected_id() == 2, first_picker.get_selected_id(), seed, _selected_map_size(), next_identity,
        str(Weather.TYPES[weather_picker.get_selected_id()]),
        weather_cycle_picker.get_selected_id() == 1,
        Winter.from_index(biome_picker.get_selected_id()))
    _results_seen_signature = -1
    _pending_visual_factions.clear()
    call_deferred("_frame_camera_after_layout")
    if skirmish_setup != null and skirmish_setup.visible:
        skirmish_setup.hide()
        _set_compact_hud(OS.has_feature("mobile"))

func _selected_map_size() -> Vector2i:
    match map_size_picker.get_selected_id():
        1:
            return Vector2i(24,18)
        2:
            return Vector2i(40,30)
    return Vector2i(10,8)

func _reroll_map_seed() -> void:
    var previous: int = int(map_seed_picker.value)
    var next: int = randi_range(Scenarios.MIN_SEED, Scenarios.MAX_SEED)
    if next == previous:
        next = (next % Scenarios.MAX_SEED) + 1
    map_seed_picker.value = next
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
        button.tooltip_text=("%s · %d créditos" % [intent["target_id"],int(detail["cost"])]) if construction else ("%s · -%d PV" % [intent["target_id"],int(detail["damage"])])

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
    if not board.state.has("economy") or production_picker.get_selected_id() < 0:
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
    var roles: Array = Roles.ORDER.duplicate()
    if modern:
        roles.append_array(Arsenal.ORDER)
    for role in roles:
        if kind != "all" and Economy.producer_for(str(role),modern) != kind:
            continue
        var n: int = production_picker.item_count
        production_picker.add_item("%s - %d creditos" % [Roles.label(str(role)),Economy.cost(str(role))],n)
        production_picker.set_item_metadata(n,str(role))
    if production_picker.item_count > 0:
        production_picker.select(0)

# Central navigation is an independent non-destructive overlay. It never
# changes saved battle rules, campaign ownership, or confirmation semantics.
func _show_home_menu() -> void:
    _startup_navigation_pending = false
    _close_live_3d_for_navigation()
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

func _open_saved_matches_from_home() -> void:
    home_menu.hide()
    skirmish_setup.hide()
    saved_matches_menu.refresh_slots()
    _reveal_screen(saved_matches_menu)

func _back_from_saved_matches() -> void:
    saved_matches_menu.hide()
    _reveal_screen(home_menu)

func _load_saved_match(path: String) -> void:
    # The save UI only emits the two existing, fixed save paths.
    if path not in [SavedMatchesMenu.AUTO_PATH,SavedMatchesMenu.MANUAL_PATH]:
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

func _prepare_skirmish() -> void:
    _close_live_3d_for_navigation()
    _close_results_screen()
    home_menu.hide()
    story_chapter_menu.hide()
    saved_matches_menu.hide()
    command_menu.hide()
    faction_selector.hide()
    skirmish_setup.load_choices({
        "factions":Identity.from_state(board.state),
        "scenario":scenario_picker.get_selected_id(), "size":map_size_picker.get_selected_id(),
        "roster":roster_picker.get_selected_id(), "fog":fog_picker.get_selected_id(),
        "weather":weather_picker.get_selected_id(),
        "biome":biome_picker.get_selected_id(),
        "weather_cycle":weather_cycle_picker.get_selected_id(),
        "economy":economy_picker.get_selected_id(), "objective":relay_picker.get_selected_id(),
        "balance":balance_picker.get_selected_id(), "first":first_picker.get_selected_id(),
        "seed":int(map_seed_picker.value)
    })
    _reveal_screen(skirmish_setup)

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
    _reveal_screen(home_menu)

func _show_advanced_skirmish() -> void:
    skirmish_setup.hide()
    _set_compact_hud(false)

func _start_skirmish_setup(configuration: Dictionary) -> void:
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
    _pending_visual_factions = Identity.resolved(configuration.get("factions",{}))
    _new_game() # Same confirmation, permissions and autosave guards.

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

func _open_credits_from_home() -> void:
    home_menu.hide()
    command_menu.hide()
    home_credits_menu.open_for()
    _reveal_screen(home_credits_menu)

func _close_credits_from_home() -> void:
    home_credits_menu.hide()
    _reveal_screen(home_menu)

func _open_settings_from_home() -> void:
    home_menu.hide()
    command_menu.hide()
    _command_from_home = false
    home_settings_menu.open_for(board,_minimap_preference)
    _reveal_screen(home_settings_menu)

func _apply_home_setting(key: String) -> void:
    match key:
        "isometric":
            _toggle_isometric_view()
        "minimap_enabled":
            _toggle_minimap()
        "battery_saver":
            _toggle_battery_saver()
        "ai_detailed":
            _toggle_ai_speed()
        _:
            return
    home_settings_menu.sync_from(board,_minimap_preference)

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
    # Local hotseat uses the active human side; single player always blue.
    return 0 if board.ai_enabled else int(board.state.get("faction",0))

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
    return winner is int and winner == -1 and side is int and side in [0,1] and (not board.ai_enabled or side == 0)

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

func _close_results_screen() -> void:
    if results_panel != null:
        results_panel.hide()
    if results_scrim != null:
        results_scrim.hide()

func _close_live_3d_for_navigation(restore_map_focus: bool = true) -> void:
    if is_instance_valid(battle_3d_view) and battle_3d_view.visible:
        battle_3d_view.close_view(restore_map_focus)

func _open_results_screen() -> void:
    if results_panel == null or not bool(ResultsData.report(board.state).get("valid",false)):
        return
    # A confirmed final 3D attack rebuilds and raises its viewport before
    # Main observes the winner. Release that modal before showing results,
    # just as end-turn and asynchronous AI completion already do.
    _close_live_3d_for_navigation()
    if objectives_panel != null and objectives_panel.visible:
        _close_objectives_radar()
    command_menu.hide()
    results_scrim.show()
    results_panel.open_for(board.state,_radar_viewer())
    _reveal_screen(results_panel)

func _results_new_battle() -> void:
    _close_results_screen()
    _prepare_skirmish()

func _results_to_home() -> void:
    _close_results_screen()
    _show_home_menu()

func _open_command_menu() -> void:
    _command_from_home = false
    var section := "Produccion" if board.selected_factory_pos != Vector2i(-1,-1) else ("Ejercito" if not board.selected_id.is_empty() or not board.inspected_enemy_id.is_empty() else "Batalla")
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
    command_menu.open_for(board,"Produccion")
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
    if not DisplayPrefs.save_config({
        "isometric":board.iso_enabled,
        "battery_saver":board.battery_saver,
        "ai_detailed":board.ai_detailed,
        "minimap_enabled":_minimap_preference
    }):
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
        battle_3d_view.immersive_hud.radar_panel.visible = _minimap_preference
        if _minimap_preference:
            battle_3d_view.immersive_hud.radar.queue_redraw()
    _minimap_view_key = -1
    if enabled:
        battle_minimap.queue_redraw()

func _toggle_minimap() -> void:
    _minimap_preference = not _minimap_preference
    _apply_minimap_visibility()
    _save_display_preferences()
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

func _open_battle_3d() -> void:
    # Lazy creation: a normal Android match pays no 3D GPU/memory cost.
    if board == null or board.state.is_empty():
        return
    if not board.pending_order.is_empty():
        board.message = "Confirma o cancela la orden antes de abrir el mapa 3D."
        board.queue_redraw()
        return
    if battle_3d_view == null or not is_instance_valid(battle_3d_view):
        battle_3d_view = BattleView3D.new()
        battle_3d_view.name = "Batalla3DConCuatroBiomasV20"
        add_child(battle_3d_view)
        battle_3d_view.focus_requested.connect(
            func(cell: Vector2i): board.focus_view_cell(cell))
        # Live 3D shares the same safe battle actions and real command menus.
        # Menu and Objectives close the 3D viewport before opening their
        # existing interfaces, preventing modal input from leaking through.
        battle_3d_view.connect("command_center_requested",Callable(self,"_open_command_menu"))
        battle_3d_view.connect("objectives_requested",Callable(self,"_open_objectives_radar"))
        battle_3d_view.connect("end_turn_requested",Callable(self,"_end_turn"))
        battle_3d_view.connect("resupply_requested",Callable(self,"_resupply_unit"))
        battle_3d_view.connect("site_production_requested",
            Callable(self,"_open_site_production"))
    if not battle_3d_view.open_from_board(board):
        board.message = "No se pudo abrir el terreno 3D de esta partida."
        board.queue_redraw()
    else:
        # The live view is created lazily; apply settings even on first open.
        _apply_minimap_visibility()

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

func _open_story_selector() -> void:
    _startup_navigation_pending = false
    # The 50-chapter overview is presentation-only; it cannot spend a turn,
    # replace an autosave or start an unimplemented chapter.
    home_menu.hide()
    saved_matches_menu.hide()
    skirmish_setup.hide()
    command_menu.hide()
    _reveal_screen(story_chapter_menu)

func _story_to_home() -> void:
    story_chapter_menu.hide()
    _reveal_screen(home_menu)

func _launch_story_chapter(chapter_id: int) -> void:
    # Guard against stale UI signals and future chapters without real scenes.
    if chapter_id == 1:
        _open_campaign()
    elif chapter_id == 2 and CampaignAccess.can_start_c02():
        get_tree().change_scene_to_file("res://scenes/CampaignChapter02.tscn")
    elif chapter_id == 3 and CampaignAccess.can_start_c03():
        get_tree().change_scene_to_file("res://scenes/CampaignChapter03.tscn")
    elif chapter_id == 4 and CampaignAccess.can_start_c04():
        get_tree().change_scene_to_file("res://scenes/CampaignChapter04.tscn")
    elif chapter_id == 5 and CampaignAccess.can_start_c05():
        get_tree().change_scene_to_file("res://scenes/CampaignChapter05.tscn")

func _open_campaign() -> void:
    # Main keeps the existing skirmish autosave unchanged. Campaign resumes
    # independently when its own scene opens.
    get_tree().change_scene_to_file("res://scenes/CampaignChapter01.tscn")

func _open_faction_gallery() -> void:
    if faction_gallery != null:
        faction_gallery.popup_centered_ratio(0.85)
