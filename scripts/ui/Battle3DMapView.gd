extends Control
class_name TarvokaBattle3DMapView

# Modal, read-only 3D camera over the CURRENT battle. No touch event is ever
# forwarded as a move/attack/purchase. Closing may re-center the 2D camera.
signal focus_requested(cell: Vector2i)
signal command_center_requested
signal objectives_requested
signal end_turn_requested
signal resupply_requested
signal site_production_requested(site_pos: Vector2i)

const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const PerfOverlay = preload("res://scripts/ui/BattlePerfOverlay.gd")
const EngineerIndexController = preload("res://scripts/ui/InfantryEngineerBattleIndexController.gd")
const CorvetteReceipts = preload("res://scripts/ui/M03BattleReceiptsV1.gd")
const SurfaceDroneReceipts = preload("res://scripts/ui/M08BattleReceiptsV1.gd")
const FrigateReceipts = preload("res://scripts/ui/M04BattleReceiptsV1.gd")
const TransportReceipts = preload("res://scripts/ui/A06BattleReceipts.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Picker = preload("res://scripts/ui/BattleTerrainPicker3D.gd")
const Ranges = preload("res://scripts/ui/BattleRanges3D.gd")
const Orders = preload("res://scripts/ui/Battle3DOrders.gd")
const CampPlayback = preload("res://scripts/ui/CampOrderPlayback3D.gd")
const A08Continuity = preload("res://scripts/ui/A08WreckContinuity.gd")
const A08AIReceipt = preload("res://scripts/ui/A08AIAttackReceipt.gd")
const A08Payload = preload("res://scripts/ui/A08PayloadImpact3D.gd")
const A08MoveReceipt = preload("res://scripts/ui/A08AIMoveReceipt.gd")
const G11ActionsV29 = preload("res://scripts/ui/G11BattleActionsV29.gd")
const PatrolActions = preload("res://scripts/ui/PatrolBattleActionsV1.gd")
const M02Actions = preload("res://scripts/ui/M02BattleActionsV1.gd")
const M06Actions = preload("res://scripts/ui/M06BattleActionsV1.gd")
const A04Actions = preload("res://scripts/ui/A04BattleActionsV1.gd")
const A03Actions = preload("res://scripts/ui/A03BattleActionsV1.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Climate = preload("res://scripts/ui/BattleWeather3D.gd")
const WeatherRules = preload("res://scripts/core/Weather.gd")
const CampHints = preload("res://scripts/core/TacticalHints.gd")
const ImmersiveHud = preload("res://scripts/ui/ImmersiveBattleHud.gd")
const SiteInteraction = preload("res://scripts/ui/SiteInteractionData.gd")
const BuildingInfoCard = preload("res://scripts/ui/BuildingInfoPanel.gd")
const UnitStatusOverlay = preload("res://scripts/ui/UnitStatusOverlay3D.gd")
const EnemyCard = preload("res://scripts/ui/EnemyUnitCard.gd")
const EnemyIntel = preload("res://scripts/core/TacticalHints.gd")
const FullUnitData = preload("res://scripts/ui/UnitDetailData.gd")
const FullUnitPanel = preload("res://scripts/ui/UnitDetailPanel.gd")
const PublicSight = preload("res://scripts/core/Visibility.gd")
const InspectionLayout = preload("res://scripts/ui/InspectionCardLayout.gd")
const CityPerfProbe = preload("res://scripts/ui/City3DPerfProbeV7.gd")
const Leavers = preload("res://scripts/ui/BattleLeavers3D.gd")

var holder: SubViewportContainer
var preview: SubViewport
var camera: Camera3D
var inspection: Label
var stats_label: Label
var _scene: Node3D
# Android visual-only optimization. Web and desktop default to the existing path.
var _engineer_index = EngineerIndexController.new()
var _engineer_index_enabled: bool = OS.has_feature("android")
var _climate: Climate
var _water_clock := 0.0
var _water_tick := 0.0
var _cursor: MeshInstance3D
var _cells: Dictionary = {}
var _dims := Vector2i.ZERO
var _selected_cell := Vector2i(-1,-1)
var _look_at := Vector3.ZERO
# The approved IsoProjection diamonds are 2:1. With the camera at 45°
# azimuth this requires sin(elevation)=1/2 and equal X/Z foreshortening.
const DEFAULT_YAW := PI*0.25
const ELEVATION := PI/6.0
const GROUND_Y := 0.16
var _yaw: float = DEFAULT_YAW
# ELEVATION, except in the full-screen map (see full_board_tilt).
var _elevation: float = ELEVATION
var _auto_fit := true
var _camera_bookmark := {}
# Board whose remembered unit headings are in _public_motion.
var _headings_board := 0
var _camera_size: float = 28.0
var _state_snapshot: Dictionary = {}
# Per-view invalidation, independent of the Main HUD cache and prior match.
var _live_sync_key: Variant = null
# Equal pending dictionary values can belong to a different live ticket.
# Track the ownership boundary separately from Main's content hash.
var _live_external_pending := false
# One short-lived receipt for the last public detailed AI camp action.
var _camp_ai_receipt: Dictionary = {}
var _viewing_side: int = 0
var _selected_hint_unit_id: String = ""
var _ranges_node: Node3D = null
const RECENT_RANGE_LIMIT := 4
var _recent_ranges: Dictionary = {}
var _ranges_visible: bool = true
var _range_text: Label
const GESTURE_DRAG_LIMIT := 18.0
var _touch_points: Dictionary = {}
# Real-device measurement panel; created on the first three-finger touch.
var _perf_overlay: Label = null
# The 2D board this opaque full-screen view hid while covering it (R1).
var _occluded_board: Control = null
var _touch_origin := Vector2.ZERO
var _touch_suppressed := false
var _pinch_previous_distance: float = 0.0
var _pinch_previous_midpoint := Vector2.ZERO
var _pinch_previous_angle: float = 0.0
var _mouse_down: bool = false
var _mouse_start := Vector2.ZERO
var _mouse_last := Vector2.ZERO
var _mouse_dragged: bool = false
var _live_board: Control = null
var _public_motion := preload("res://scripts/ui/BattlePublicMotion3D.gd").new()
# The receiving side of every exchange; outlives the scene rebuilds.
const HitFeedback = preload("res://scripts/ui/BattleHitFeedback3D.gd")
var hit_feedback: Node3D
var _m07_ai_receipt: Dictionary = {}
var _m03_ai_receipt: Dictionary = {}
var _m08_ai_receipt: Dictionary = {}
var _m04_ai_receipt: Dictionary = {}
var _a06_ai_receipt: Dictionary = {}
var _m02_ai_receipt: Dictionary = {}
var _m06_ai_receipt: Dictionary = {}
var _a04_ai_receipt: Dictionary = {}
var _a03_ai_receipt: Dictionary = {}
var _a08_ai_receipt: Dictionary = {}
var _a08_move_receipt: Dictionary = {}
var _order_quote: Dictionary = {}
var _order_note: Label
var _confirm_order_button: Button
var _cancel_order_button: Button
var _move_here_button: Button
var _choose_unit_button: Button
var _choose_enemy_button: Button
var _legacy_header: PanelContainer
var _legacy_footer: PanelContainer
var immersive_hud: Control
var _three_d_shortcuts: HBoxContainer
var city_perf_probe
var _immersive_mode := false
const NativeFramebuffer = preload("res://scripts/ui/NativeFramebuffer3D.gd")
const GraphicsPrefs = preload("res://scripts/ui/GraphicsPreferences.gd")
const Pace = preload("res://scripts/ui/FramePace.gd")
var _native_framebuffer = NativeFramebuffer.new()
var _last_input_extent := Vector2.ZERO
var _projection_was_ready := false
var _high_quality_live := false
var _prefer_high_quality := OS.has_feature("mobile")
var building_info_panel
var unit_detail_panel
var _dismissed_site_cell := Vector2i(-1,-1)
# True only while a player's own tap inspects a cell that is not an order
# target and holds no friendly unit: the one case that may OPEN a site card.
var _site_card_tap := false
# open_from_state() runs detached (_live_board null) while a live board reopens.
var _opening_live := false
# Health bars over visible units and end-of-turn capture badges (Edwin, 20-dic).
var status_overlay: Control
var enemy_card: PanelContainer
var _card_key: Array = []
# Full-screen mode (Edwin, 20-23-dic): the board uses the whole screen and
# everything needed to play floats over it. Visual only; BattleViewMode keeps
# the choice on this device.
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const FullScreenCapsule = preload("res://scripts/ui/BattleFullScreenCapsule.gd")
const QuickNavigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
var _map_only := false
var full_screen_capsule: PanelContainer
# Shortcuts that only exist in full screen, where the top bar is not shown.
var _full_screen_tools: Array[Button] = []
var _radar_preference := true
# QA escape hatch: false rebuilds every unit, as before 21-dic.
var reuse_unit_models := true
var _map_only_camera := {}
# A turn that was resolved at once is told on the scene of the battle as it is
# when it ends (see TouchBoard). Which one this scene knows of, whether it is
# still on, and who has yet to leave.
var _told_turns := 0
var _telling := false
var _paced := false
var _leaving := Leavers.new()
# The last blow of a battle is seen before its report covers it.
const LAST_LOOK := 8.0
const SHORTEST_LOOK := 1.6
var _look := 0.0

func _ready() -> void:
    hide()
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var backing := ColorRect.new()
    backing.color = Color("#0b1620")
    backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
    backing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(backing)

    holder = SubViewportContainer.new()
    holder.name = "VisorTactico3D"
    holder.stretch = true
    # Full-resolution tactical rendering on ordinary landscape screens.
    # Oversized targets and explicit battery saver still use a bounded budget.
    holder.stretch_shrink = 1
    holder.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR # Reduced resolutions stay smooth.
    holder.mouse_filter = Control.MOUSE_FILTER_STOP
    holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    holder.offset_top = 62
    holder.offset_bottom = -157
    holder.gui_input.connect(_on_viewport_input)
    add_child(holder)
    preview = SubViewport.new()
    # The tactical world must stay isolated when the high-quality target
    # is reparented from the logical holder to its independent texture.
    preview.own_world_3d = true
    preview.size = Vector2i(1024,640)
    preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
    holder.add_child(preview)
    holder.resized.connect(_sync_viewport_size)
    preview.size_changed.connect(_sync_3d_radar_footprint,CONNECT_DEFERRED)
    var env := WorldEnvironment.new()
    var atmosphere := Environment.new()
    atmosphere.background_mode = Environment.BG_COLOR
    atmosphere.background_color = Color("#263f50")
    atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    atmosphere.ambient_light_color = Color("#dce8ef")
    atmosphere.ambient_light_energy = 0.41
    env.environment = atmosphere
    preview.add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-56,-36,0)
    sun.light_energy = 1.06
    sun.shadow_enabled = true
    preview.add_child(sun)
    camera = Camera3D.new()
    camera.name = "CamaraBatalla3D"
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect = Camera3D.KEEP_HEIGHT
    preview.add_child(camera)
    camera.current = true
    hit_feedback = HitFeedback.new()
    preview.add_child(hit_feedback)
    status_overlay = UnitStatusOverlay.new()
    status_overlay.feedback = hit_feedback
    add_child(status_overlay)
    status_overlay.bind(holder,preview,camera)

    var header := PanelContainer.new()
    _legacy_header = header
    header.name = "ControlVisor3D"
    header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    header.offset_bottom = 62
    add_child(header)
    var tools := HBoxContainer.new()
    tools.add_theme_constant_override("separation",8)
    header.add_child(tools)
    var title := Label.new()
    title.text = "TARVOKA  ·  MAPA 3D DE BATALLA"
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    title.add_theme_font_size_override("font_size",19)
    tools.add_child(title)
    for control in [
            ["−",_zoom_out,"Alejar mapa 3D"],
            ["+",_zoom_in,"Acercar mapa 3D"],
            ["Girar",_rotate_camera,"Rotar cámara"],
            ["Alcances",_toggle_ranges,"Mostrar u ocultar las guías tácticas 3D"],
            ["Cerrar",close_view,"Regresar sin emitir órdenes"]]:
        var action := Button.new()
        action.text = str(control[0])
        action.tooltip_text = str(control[2])
        action.custom_minimum_size = Vector2(65,42)
        action.pressed.connect(control[1])
        tools.add_child(action)

    var footer := PanelContainer.new()
    _legacy_footer = footer
    footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    footer.offset_top = -155
    add_child(footer)
    var labels := VBoxContainer.new()
    footer.add_child(labels)
    inspection = Label.new()
    inspection.text = "Toca una casilla para inspeccionarla."
    inspection.add_theme_font_size_override("font_size",16)
    labels.add_child(inspection)
    stats_label = Label.new()
    stats_label.text = "Vista de prueba. No mueve unidades, dispara ni cambia turnos."
    stats_label.add_theme_font_size_override("font_size",13)
    stats_label.add_theme_color_override("font_color",Color("#c6d7df"))
    labels.add_child(stats_label)
    _range_text = Label.new()
    _range_text.text = "Azul: movimiento legal · Naranja: cobertura potencial · Rojo: ataque actual"
    _range_text.add_theme_font_size_override("font_size",13)
    _range_text.add_theme_color_override("font_color",Color("#f0c77d"))
    labels.add_child(_range_text)
    _order_note = Label.new()
    _order_note.text = "Visor de inspección; abre desde la batalla para ordenar."
    _order_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _order_note.add_theme_font_size_override("font_size",14)
    _order_note.add_theme_color_override("font_color",Color("#f6e1ab"))
    labels.add_child(_order_note)
    var commands := HBoxContainer.new()
    commands.add_theme_constant_override("separation",10)
    labels.add_child(commands)
    _move_here_button = Button.new()
    _move_here_button.name = "MoverAqui3D"
    _move_here_button.text = "Mover aquí"
    _move_here_button.custom_minimum_size = Vector2(110,42)
    _move_here_button.pressed.connect(_request_move_here)
    _move_here_button.hide()
    commands.add_child(_move_here_button)
    _choose_unit_button = Button.new()
    _choose_unit_button.name = "ElegirUnidad3D"
    _choose_unit_button.text = "Elegir unidad"
    _choose_unit_button.tooltip_text = "Cambiar entre unidades terrestres y aéreas en una misma casilla"
    _choose_unit_button.custom_minimum_size = Vector2(126,42)
    _choose_unit_button.pressed.connect(_choose_unit_here)
    _choose_unit_button.hide()
    commands.add_child(_choose_unit_button)
    _choose_enemy_button=Button.new()
    _choose_enemy_button.name="ElegirObjetivo3D"
    _choose_enemy_button.text="Otro objetivo"
    _choose_enemy_button.tooltip_text="Cambiar el enemigo seleccionado sin disparar."
    _choose_enemy_button.custom_minimum_size=Vector2(126,44)
    _choose_enemy_button.pressed.connect(_cycle_3d_attack_target)
    commands.add_child(_choose_enemy_button)
    _choose_enemy_button.hide()
    _cancel_order_button = Button.new()
    _cancel_order_button.name = "CancelarOrden3D"
    _cancel_order_button.text = "Cancelar orden"
    _cancel_order_button.custom_minimum_size = Vector2(145,42)
    _cancel_order_button.pressed.connect(_cancel_3d_order)
    _cancel_order_button.hide()
    commands.add_child(_cancel_order_button)
    _confirm_order_button = Button.new()
    _confirm_order_button.name = "ConfirmarOrden3D"
    _confirm_order_button.text = "Confirmar movimiento o ataque"
    _confirm_order_button.custom_minimum_size = Vector2(275,42)
    _confirm_order_button.pressed.connect(_confirm_3d_order)
    _confirm_order_button.hide()
    commands.add_child(_confirm_order_button)

    # Reuse the ACTUAL V15 game HUD, not a second mockup. Its widgets bind
    # directly to TouchBoard's state, real emblem, weather and fog-safe radar.
    # Legacy footer/header remain intact for read-only standalone previews.
    immersive_hud = ImmersiveHud.new()
    immersive_hud.name = "HUD3DDeBatallaV16"
    immersive_hud._fold_map_tools = false
    add_child(immersive_hud)
    immersive_hud.connect("menu_requested",Callable(self,"_open_3d_command_center"))
    immersive_hud.connect("objectives_requested",Callable(self,"_open_3d_objectives"))
    immersive_hud.connect("cancel_order_requested",Callable(self,"_cancel_3d_order"))
    immersive_hud.connect("camp_action_requested",Callable(self,"_request_camp_3d"))
    immersive_hud.connect("attack_target_requested",Callable(self,"_cycle_3d_attack_target"))
    immersive_hud.connect("camp_confirm_requested",Callable(self,"_confirm_3d_order"))
    immersive_hud.connect("end_turn_requested",Callable(self,"_end_turn_3d"))
    immersive_hud.connect("resupply_requested",Callable(self,"_resupply_3d"))
    immersive_hud.connect("undo_requested",Callable(self,"_undo_move_3d"))
    immersive_hud.connect("cargo_requested",Callable(self,"_cargo_3d"))
    immersive_hud.connect("unit_details_requested",Callable(self,"_open_3d_unit_detail"))
    immersive_hud.connect("zoom_requested",Callable(self,"_zoom_from_hud"))
    immersive_hud.connect("center_requested",Callable(self,"_center_camera_on_own_units"))
    # The shared HUD's 3D entry point only has a receiver on the 2D map.
    (immersive_hud.get("battle_3d_button") as Button).hide()
    (immersive_hud.get("expand_button") as Button).hide()
    # Small 3D-only camera controls, separate from on-map combat.
    _three_d_shortcuts = HBoxContainer.new()
    _three_d_shortcuts.name = "GirarYAlcances3D"
    _three_d_shortcuts.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _three_d_shortcuts.alignment = BoxContainer.ALIGNMENT_END
    _three_d_shortcuts.add_theme_constant_override("separation",5)
    add_child(_three_d_shortcuts)
    _three_d_shortcuts.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    _three_d_shortcuts.offset_left = -177
    _three_d_shortcuts.offset_right = -9
    _three_d_shortcuts.offset_top = 67
    _three_d_shortcuts.offset_bottom = 111
    for descriptor in [
        ["⌖",_center_camera_on_own_units,"Centrar fuerzas propias"],
        ["⚑",_open_3d_objectives,"Misión y objetivos"],
        ["☰",_open_3d_command_center,"Centro de mando y ajustes"]
    ]:
        var shortcut := Button.new()
        shortcut.text = str(descriptor[0])
        shortcut.tooltip_text = str(descriptor[2])
        shortcut.custom_minimum_size = Vector2(48,44)
        shortcut.pressed.connect(descriptor[1])
        _three_d_shortcuts.add_child(shortcut)
        shortcut.name = {"⌖":"CentrarCompleta","⚑":"ObjetivosCompleta","☰":"MenuCompleta"}[str(descriptor[0])]
        if shortcut.text != "⌖":
            shortcut.hide()
            _full_screen_tools.append(shortcut)
    _three_d_shortcuts.hide()
    full_screen_capsule = FullScreenCapsule.new()
    add_child(full_screen_capsule)
    city_perf_probe=CityPerfProbe.new()
    add_child(city_perf_probe)
    city_perf_probe.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    city_perf_probe.offset_left=-289
    city_perf_probe.offset_right=-9
    city_perf_probe.offset_top=119
    city_perf_probe.offset_bottom=248
    city_perf_probe.z_index=8
    city_perf_probe.set_recording(false)
    # A 3D building tap now opens the SAME native contextual card as 2D.
    # Add after immersive HUD so its purchase link receives touch events.
    building_info_panel = BuildingInfoCard.new()
    building_info_panel.name = "FichaDeEdificioEnBatalla3D"
    add_child(building_info_panel)
    building_info_panel.z_index = 16
    building_info_panel.production_requested.connect(_request_3d_site_production)
    building_info_panel.close_requested.connect(_close_3d_building_card)
    building_info_panel.minimum_size_changed.connect(_layout_3d_building_card)
    building_info_panel.hide()
    enemy_card = EnemyCard.new()
    add_child(enemy_card)
    enemy_card.z_index = 17
    enemy_card.close_requested.connect(func(): _show_enemy_card(""))
    enemy_card.minimum_size_changed.connect(_layout_3d_enemy_card)
    unit_detail_panel = FullUnitPanel.new()
    unit_detail_panel.name = "FichaDetalladaDeUnidad3D"
    add_child(unit_detail_panel)
    unit_detail_panel.z_index = 20
    unit_detail_panel.close_requested.connect(func(): unit_detail_panel.hide())
    unit_detail_panel.minimum_size_changed.connect(_layout_3d_unit_detail)
    unit_detail_panel.hide()
    resized.connect(_reflow_3d_hud)
    immersive_hud.safe_layout_changed.connect(_relayout_3d_safe_overlays,CONNECT_DEFERRED)
    _layout_3d_building_card()
    _layout_3d_unit_detail()

# The probe is opt-in and only observes publicly drawn meshes;
# it never touches the battle engine or sends telemetry.
func _reflow_3d_hud() -> void:
    if immersive_hud != null:
        immersive_hud.call("reflow_for_size",size)
    _relayout_3d_safe_overlays()
    if _immersive_mode:
        call_deferred("_sync_viewport_size")

func _safe_3d_overlay_rect() -> Rect2:
    if _immersive_mode and is_instance_valid(immersive_hud):
        return immersive_hud.safe_parent_rect()
    return Rect2()

func _relayout_3d_safe_overlays() -> void:
    _layout_3d_building_card()
    _layout_3d_enemy_card()
    _layout_3d_unit_detail()
    if _three_d_shortcuts == null or city_perf_probe == null:
        return
    var safe: Rect2 = _safe_3d_overlay_rect()
    if _map_only:
        var room: Rect2 = safe if safe.has_area() else Rect2(Vector2.ZERO,size)
        full_screen_capsule.position = room.position+Vector2(9.0,9.0)
        full_screen_capsule.reset_size()
        # The order notice uses the free centre of the top edge when it fits
        # between the capsule and the buttons; otherwise it goes under them.
        if immersive_hud.size.x >= 1250.0:
            immersive_hud.order_panel.offset_top = 9.0
            immersive_hud.order_panel.offset_bottom = 66.0
    if safe.has_area():
        var shortcuts_min: Vector2 = _three_d_shortcuts.get_combined_minimum_size()
        var shortcuts_size := Vector2(maxf(168.0,shortcuts_min.x),maxf(44.0,shortcuts_min.y))
        _three_d_shortcuts.set_anchors_preset(Control.PRESET_TOP_LEFT)
        _three_d_shortcuts.position = safe.position+Vector2(safe.size.x-shortcuts_size.x-9.0,9.0 if _map_only else 67.0)
        _three_d_shortcuts.size = shortcuts_size
        var probe_min: Vector2 = city_perf_probe.get_combined_minimum_size()
        var probe_size := Vector2(maxf(280.0,probe_min.x),maxf(129.0,probe_min.y))
        city_perf_probe.set_anchors_preset(Control.PRESET_TOP_LEFT)
        city_perf_probe.position=safe.position+Vector2(safe.size.x-probe_size.x-9.0,119.0)
        city_perf_probe.size=probe_size
    else:
        # Size the corner group to its buttons (four since the map-only toggle).
        var corner_min: Vector2 = _three_d_shortcuts.get_combined_minimum_size()
        _three_d_shortcuts.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
        _three_d_shortcuts.offset_left=-9-maxf(168.0,corner_min.x)
        _three_d_shortcuts.offset_right=-9
        _three_d_shortcuts.offset_top=9 if _map_only else 67
        _three_d_shortcuts.offset_bottom=_three_d_shortcuts.offset_top+44
        city_perf_probe.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
        city_perf_probe.offset_left=-289
        city_perf_probe.offset_right=-9
        city_perf_probe.offset_top=119
        city_perf_probe.offset_bottom=248

func _layout_3d_unit_detail() -> void:
    var safe: Rect2 = _safe_3d_overlay_rect()
    if safe.has_area():
        InspectionLayout.fit_in_rect(unit_detail_panel,safe,0.45,300.0,420.0,414.0,116.0,86.0,false)
    else:
        InspectionLayout.fit(unit_detail_panel,size,0.45,300.0,420.0,414.0,116.0,86.0,false)

func _open_3d_unit_detail(unit_id: String) -> void:
    if _live_board==null or not _order_quote.is_empty() or _has_external_pending_order() or unit_id.is_empty():
        return
    if str(_live_board.get("selected_id"))!=unit_id:
        return
    var data: Dictionary=FullUnitData.inspect(_current_state(),unit_id,_viewing_side)
    if data.is_empty():
        return
    if building_info_panel!=null:
        building_info_panel.hide()
    unit_detail_panel.bind_dossier(data)
    _layout_3d_unit_detail()

func _layout_3d_building_card() -> void:
    var safe: Rect2 = _safe_3d_overlay_rect()
    if safe.has_area():
        InspectionLayout.fit_in_rect(building_info_panel,safe,0.43,285.0,406.0,370.0,116.0,86.0,false)
    else:
        InspectionLayout.fit(building_info_panel,size,0.43,285.0,406.0,370.0,116.0,86.0,false)

func _layout_3d_enemy_card() -> void:
    if enemy_card == null:
        return
    var safe: Rect2 = _safe_3d_overlay_rect()
    if safe.has_area():
        InspectionLayout.fit_in_rect(enemy_card,safe,0.30,250.0,330.0,330.0,116.0,86.0,false)
    else:
        InspectionLayout.fit(enemy_card,size,0.30,250.0,330.0,330.0,116.0,86.0,false)

# A visible, living enemy on this cell that the viewer may inspect.
func _visible_enemy_at(cell: Vector2i) -> String:
    if not _cells.has(cell) or not bool(_cells[cell].get("visible",false)):
        return ""
    var state: Dictionary = _current_state()
    for unit in state.get("units",[]):
        if unit is Dictionary and unit.get("pos") == cell and int(unit.get("hp",0)) > 0 and int(unit.get("faction",-1)) != _viewing_side:
            var id: String = str(unit.get("id",""))
            if bool(EnemyIntel.inspect_enemy(state,id,_viewing_side).get("valid",false)):
                return id
    return ""

# Show (or with "" hide) the enemy card and paint that enemy's reach.
func _show_enemy_card(enemy_id: String, preview:bool=false) -> void:
    if enemy_card == null:
        return
    if enemy_id.is_empty():
        var was_enemy: bool = enemy_card.visible and _selected_hint_unit_id == enemy_card.unit_id
        enemy_card.hide()
        if was_enemy and is_instance_valid(_live_board):
            _selected_hint_unit_id = str(_live_board.get("selected_id"))
            _refresh_ranges()
        return
    var state: Dictionary = _current_state()
    for unit in state.get("units",[]):
        if unit is Dictionary and str(unit.get("id","")) == enemy_id:
            var full: bool = str(state.get("enemy_intel","full")) != "basic"
            enemy_card.bind(unit,full)
            building_info_panel.hide()
            _layout_3d_enemy_card()
            if full and not preview:
                _selected_hint_unit_id = enemy_id
                _refresh_ranges()
            return

func _close_3d_building_card() -> void:
    if building_info_panel == null:
        return
    _dismissed_site_cell = building_info_panel.site_pos
    building_info_panel.hide()

func _inspect_3d_site(cell: Vector2i) -> void:
    if building_info_panel == null:
        return
    var site: Dictionary = SiteInteraction.describe(_current_state(),cell,_viewing_side)
    if site.is_empty() or not _order_quote.is_empty() or _has_external_pending_order():
        building_info_panel.hide()
        if site.is_empty():
            _dismissed_site_cell = Vector2i(-1,-1)
        return
    if _site_card_tap:
        # An explicit tap on the building always reopens its card.
        _dismissed_site_cell = Vector2i(-1,-1)
    elif (_live_board != null or _opening_live) and not (building_info_panel.visible and building_info_panel.site_pos == cell):
        # Rebuilds after each order, the opening focus and selecting a unit
        # that stands on a factory never pop the card up by themselves; they
        # only refresh a card the player already has open for this site.
        building_info_panel.hide()
        return
    if cell == _dismissed_site_cell:
        building_info_panel.hide()
        return
    var allowed: bool = _live_board != null and Orders.can_control(_live_board) and (
        _order_quote.is_empty()) and bool(site.get("production",false))
    building_info_panel.bind_site(site,allowed)

func _request_3d_site_production(site_pos: Vector2i) -> void:
    if _live_board == null or not _order_quote.is_empty() or _has_external_pending_order() or (
            not Orders.can_control(_live_board)):
        return
    var view: Dictionary = SiteInteraction.describe(
        _current_state(),site_pos,_viewing_side)
    if not bool(view.get("production",false)):
        return
    close_view()
    site_production_requested.emit(site_pos)

# Full screen, ranges and the FPS meter are chosen only in the settings.
func apply_view_options() -> void:
    if ViewMode.full_screen() != _map_only:
        set_map_only(ViewMode.full_screen())
    if _ranges_visible != ViewMode.ranges():
        _toggle_ranges()
    city_perf_probe.set_recording(ViewMode.fps())

# Full screen looks at the board from a low angle, because its depth has to
# match the height of a wide screen. Heights then grew over the rows behind:
# aircraft floated two tiles away from their own and units hid each other.
# Lowering every height around the ground gives the picture of a steeper view
# while the board still fills the screen. One transform on the scene and on
# its effects; no unit, animation or rule changes.
const FULL_SCREEN_RELIEF := FullBoard.RELIEF

func relief() -> float:
    return FULL_SCREEN_RELIEF if _map_only else 1.0

func _apply_relief() -> void:
    var flat := FullBoard.flatten(relief())
    if is_instance_valid(hit_feedback):
        hit_feedback.transform = flat
    if is_instance_valid(_scene):
        FullBoard.apply(_scene,_map_only)

func set_radar_preference(enabled: bool) -> void:
    _radar_preference = enabled
    _sync_full_screen_controls()

# Over the map there are only the actions of the game: orders, end of turn,
# objectives, menu and finding the own army. Pinching zooms.
func _sync_full_screen_controls() -> void:
    if immersive_hud == null or _three_d_shortcuts == null:
        return
    immersive_hud.top_bar.visible = not _map_only
    immersive_hud.camera_buttons.hide()
    _show_minimap()
    for shortcut in _full_screen_tools:
        shortcut.visible = _map_only
    full_screen_capsule.visible = _map_only
    if _map_only:
        full_screen_capsule.mirror(immersive_hud)
        _mark_units_in_need()

func _mark_units_in_need() -> void:
    var flag := _three_d_shortcuts.get_node_or_null("ObjetivosCompleta") as Button
    if flag == null or _live_board == null:
        return
    var count: int = QuickNavigation.in_need(_live_board.state,immersive_hud.last_viewer)
    var text: String = "⚑ %d" % count if count > 0 else "⚑"
    if flag.text == text:
        return
    flag.text = text
    flag.tooltip_text = "Misión y objetivos"+(" · %d en peligro o sin recursos" % count if count > 0 else "")
    for state_name in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
        if count > 0:
            flag.add_theme_color_override(state_name,Color("ffb347"))
        else:
            flag.remove_theme_color_override(state_name)

# With the whole board in view the minimap repeats it and only hides the
# corner where an army starts: it comes when part of the map is out of sight.
func _show_minimap() -> void:
    if immersive_hud == null:
        return
    var useful: bool = _radar_preference and (not _map_only or holder == null or FullBoard.crops(_dims,holder.size,_camera_size))
    if immersive_hud.radar_panel.visible != useful:
        immersive_hud.radar_panel.visible = useful
        immersive_hud.radar.queue_redraw()

# Full-screen map: see FullBoardCamera, shared with the story missions.
const FullBoard = preload("res://scripts/ui/FullBoardCamera.gd")
const FULL_BOARD_VOID := FullBoard.VOID

func full_board_tilt(extent: Vector2) -> float:
    return FullBoard.tilt(_dims,extent) if _dims.x > 0 and _dims.y > 0 else ELEVATION

func full_board_size(extent: Vector2) -> float:
    return FullBoard.size(_dims,extent)
func _frame_full_board() -> void:
    if camera == null or holder == null or _dims.x <= 0 or _dims.y <= 0:
        return
    _camera_size = full_board_size(holder.size)
    _look_at = FullBoard.opening(_dims,holder.size,_live_board.state.get("units") if is_instance_valid(_live_board) else [],_viewing_side)
    _auto_fit = false
    _refresh_camera()

# Whatever moved the camera (drag, pinch, rebuild, resize), the full-screen
# map keeps covering the screen.
func _hold_full_board() -> void:
    var extent: Vector2 = holder.size
    var whole: float = full_board_size(extent)
    _elevation = full_board_tilt(extent)
    _yaw = FullBoard.yaw(_dims,extent)
    _camera_size = clampf(_camera_size,minf(FullBoard.CLOSEST,whole),whole)
    _look_at = FullBoard.hold(_dims,extent,_look_at,_camera_size)

func map_only() -> bool:
    return _map_only

func set_map_only(enabled: bool) -> void:
    var was_map_only: bool = _map_only
    _map_only = enabled and _immersive_mode
    # Edwin (21-dic): the full-screen mode must show the BOARD using the
    # whole screen, not only hide the controls. Entering frames the entire
    # map with its long side across the wide screen; leaving restores the
    # player's previous camera exactly. Visual only.
    if _map_only and not was_map_only:
        _map_only_camera = {"look":_look_at,"size":_camera_size,"yaw":_yaw,"fit":_auto_fit}
        _frame_full_board()
    elif was_map_only and not _map_only and not _map_only_camera.is_empty():
        _look_at = _map_only_camera["look"]
        _camera_size = _map_only_camera["size"]
        _yaw = _map_only_camera["yaw"]
        _auto_fit = _map_only_camera["fit"]
        _map_only_camera.clear()
        _refresh_camera()
    _apply_relief()
    if is_instance_valid(_climate) and was_map_only != _map_only:
        _climate.void_color = FULL_BOARD_VOID if _map_only else Color.TRANSPARENT
        _climate.advance(0.0,is_instance_valid(_live_board) and bool(_live_board.get("battery_saver")),
            GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))
    if immersive_hud != null:
        immersive_hud.reflow_for_size(size)
    _sync_full_screen_controls()
    _relayout_3d_safe_overlays()

func _set_immersive_mode(enabled: bool) -> void:
    _immersive_mode = enabled
    if not enabled and _map_only:
        set_map_only(false)
    if building_info_panel != null and not enabled:
        building_info_panel.hide()
    if unit_detail_panel != null and not enabled:
        unit_detail_panel.hide()
    if holder == null:
        return
    _legacy_header.visible = not enabled
    _legacy_footer.visible = not enabled
    holder.offset_top = 0 if enabled else 62
    holder.offset_bottom = 0 if enabled else -157
    if immersive_hud != null:
        immersive_hud.visible = enabled
        (immersive_hud.get("expand_button") as Button).hide()
        immersive_hud.call("reflow_for_size",size)
    _three_d_shortcuts.visible = enabled
    _relayout_3d_safe_overlays()
    call_deferred("_sync_viewport_size")

# Reuse the Main summary hash, but invalidate it per live view opening.
# Hidden enemy actions never trigger expensive visible scene rebuilds.
# Observe the existing authoritative board event, never execute an AI
# command here. The signal is synchronous; playback is deferred to the
# normal visible sync so the board completes its own effect bookkeeping.
func _disconnect_a08_ai_events() -> void:
    _a08_ai_receipt.clear()
    _a08_move_receipt.clear()
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_a08_ai_attack):
        _live_board.disconnect("tactical_action_committed",_record_a08_ai_attack)

func _record_a08_ai_attack(facts:Dictionary) -> void:
    _a08_ai_receipt.clear()
    _a08_move_receipt.clear()
    if not visible or not is_instance_valid(_live_board) or not bool(_live_board.get("ai_enabled")) or not bool(_live_board.get("ai_detailed")):
        return
    if facts.get("kind")=="move":
        _a08_move_receipt=A08MoveReceipt.capture(facts,_state_snapshot,_current_state(),_scene,_viewing_side,
            bool(_live_board.get("_ai_running")),bool(_live_board.get("_ai_last_action_observable")))
    else:
        _a08_ai_receipt=A08AIReceipt.capture(facts,_state_snapshot,_current_state(),_scene,_viewing_side,
            bool(_live_board.get("_ai_running")),bool(_live_board.get("_ai_last_action_observable")))

func _consume_a08_ai_attack(current:Dictionary) -> Dictionary:
    if not is_instance_valid(_live_board) or not bool(_live_board.get("ai_enabled")) or not bool(_live_board.get("ai_detailed")) or not bool(_live_board.get("_ai_running")) or not bool(_live_board.get("_ai_last_action_observable")):
        _a08_ai_receipt.clear()
        return {}
    return A08AIReceipt.consume(_a08_ai_receipt,current)

func _consume_a08_ai_move(current:Dictionary) -> Dictionary:
    if not is_instance_valid(_live_board) or not bool(_live_board.get("ai_enabled")) or not bool(_live_board.get("ai_detailed")) or not bool(_live_board.get("_ai_running")) or not bool(_live_board.get("_ai_last_action_observable")):
        _a08_move_receipt.clear()
        return {}
    return A08MoveReceipt.consume(_a08_move_receipt,current)

func _play_a08_ai_move(record:Dictionary) -> void:
    if record.is_empty() or not is_instance_valid(_scene):
        return
    var actions:=_scene.get_node_or_null("A08_AccionesBatalla") as Terrain.BomberActions
    if actions==null:
        return
    var origin:Vector2i=record["origin"]
    var target:Vector2i=record["target"]
    if not _cells.has(origin) or not _cells.has(target):
        return
    var world:Vector3=Terrain.spot(_cells,origin,"bomber")+Vector3.UP*2.45
    if actions.play_observed_move(str(record["id"]),origin,target,world,record["heading"]):
        _claim_action_audio(actions,str(record["id"]),"move","bomber")

func _play_a08_ai_impacts(participants:Dictionary) -> void:
    if not is_instance_valid(_scene):
        return
    var actions:=_scene.get_node_or_null("A08_AccionesBatalla") as Terrain.BomberActions
    if actions==null:
        return
    for id in participants:
        var record:Dictionary=participants[id]
        if int(record.get("after_hp",0))<=0:
            continue
        var heading:Vector2i=record.get("attack_heading",Vector2i.ZERO)
        var damaged:bool=int(record.get("hp",0))>int(record["after_hp"])
        var primary:bool=false
        if heading!=Vector2i.ZERO:
            var model:=_scene.get_node_or_null("Unidad3D_"+str(id)) as Node3D
            if is_instance_valid(model):
                primary=actions.play_observed_attack(str(id),model.position,heading,damaged)
                if primary and record.get("attack_target") is Vector2i and record.get("target_anchor") is Dictionary:
                    var pulse: Node3D=A08Payload.start(_scene,str(id),record["cell"],record["attack_target"],str(record.get("target_domain","")),
                        Terrain.BomberActions.AI_COUNTER_ATTACK_TIME if damaged else Terrain.BomberActions.AI_ATTACK_TIME,record["target_anchor"])
                    _claim_payload_audio(pulse,str(id))
        if damaged:
            if actions.queue_observed_impact(str(id),primary):
                _claim_target_audio(actions,str(id),"bomber")

# M08 shares the established detailed-AI policy. No hidden actor or
# uncommitted preview can start a presentation effect.
func _disconnect_m08_ai_events()->void:
    _m08_ai_receipt={}
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_m08_ai_action):
        _live_board.disconnect("tactical_action_committed",_record_m08_ai_action)

func _record_m08_ai_action(event:Dictionary)->void:
    _m08_ai_receipt={}
    if not _m07_detailed_ai_active():
        return
    var kind:Variant=event.get("kind")
    var result:Variant=event.get("result")
    var actor:Variant=event.get("unit_id")
    if kind not in ["move","attack"] or not result is Dictionary or not actor is String or actor.is_empty():
        return
    var order:Dictionary={"kind":kind,"unit_id":actor}
    if kind=="move":
        order["cell"]=result.get("destination")
    else:
        order["target_id"]=result.get("defender_id")
    var captured:Dictionary=SurfaceDroneReceipts.capture(_scene,_state_snapshot,order,_viewing_side,Terrain.CELL,true)
    _m08_ai_receipt=SurfaceDroneReceipts.seal(captured,event,_current_state())

func _play_m08_effects(effects:Dictionary)->void:
    var retired_ids:Array[String]=[]
    for entry in effects.get("retired",[]):
        if entry.get("cell")==_selected_cell:
            retired_ids.append(str(entry.get("id","")))
    SurfaceDroneReceipts.play(effects,_scene,_current_state(),Terrain.CELL,_bind_m08_move_audio,_bind_m08_hit_audio,_bind_m08_wreck_audio)
    if is_instance_valid(_scene) and is_instance_valid(_cursor):
        for id in retired_ids:
            if _scene.get_node_or_null("EfectoRetiroM08_"+id)!=null:
                _cursor.hide()
                break

func _bind_m08_hit_audio(driver:Node,id:String)->void:
    _claim_target_audio(driver,id,"usv")

func _bind_m08_wreck_audio(driver:Node,model:Node3D,id:String)->void:
    _claim_wreck_audio(driver,model,id,"usv")

func _bind_m08_move_audio(driver:Node,id:String)->void:
    if not is_instance_valid(driver) or not driver.has_method("bind_confirmed_move_sfx") or not is_instance_valid(_live_board) or not _live_board.has_method("claim_native_sfx"):
        return
    var audio:Node=_live_board.call("claim_native_sfx",self,id,"move","usv") as Node
    if is_instance_valid(audio):
        driver.call("bind_confirmed_move_sfx",id,audio,self)

func _disconnect_m04_ai_events()->void:
    _m04_ai_receipt={}
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_m04_ai_action):
        _live_board.disconnect("tactical_action_committed",_record_m04_ai_action)

func _record_m04_ai_action(event:Dictionary)->void:
    _m04_ai_receipt={}
    if not _m07_detailed_ai_active():
        return
    var kind:Variant=event.get("kind")
    var result:Variant=event.get("result")
    var actor:Variant=event.get("unit_id")
    if kind not in ["move","attack"] or not result is Dictionary or not actor is String or actor.is_empty():
        return
    var order:Dictionary={"kind":kind,"unit_id":actor}
    if kind=="move":
        order["cell"]=result.get("destination")
    else:
        order["target_id"]=result.get("defender_id")
    var captured:Dictionary=FrigateReceipts.capture(_scene,_state_snapshot,order,_viewing_side,Terrain.CELL,true)
    _m04_ai_receipt=FrigateReceipts.seal(captured,event,_current_state())

func _play_m04_effects(effects:Dictionary)->void:
    var retired_ids:Array[String]=[]
    for entry in effects.get("retired",[]):
        if entry.get("cell")==_selected_cell:
            retired_ids.append(str(entry.get("id","")))
    FrigateReceipts.play(effects,_scene,_current_state(),Terrain.CELL,_bind_m04_move_audio,_bind_m04_hit_audio,_bind_m04_wreck_audio)
    if is_instance_valid(_scene) and is_instance_valid(_cursor):
        for id in retired_ids:
            if _scene.get_node_or_null("EfectoHundimientoM04_"+id)!=null:
                _cursor.hide()
                break

func _disconnect_m03_ai_events() -> void:
    _m03_ai_receipt={}
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_m03_ai_action):
        _live_board.disconnect("tactical_action_committed",_record_m03_ai_action)

func _disconnect_a06_ai_events()->void:
    _a06_ai_receipt.clear()
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_a06_ai_action):
        _live_board.disconnect("tactical_action_committed",_record_a06_ai_action)

func _record_a06_ai_action(event:Dictionary)->void:
    _a06_ai_receipt.clear()
    if not _m07_detailed_ai_active():return
    var kind:Variant=event.get("kind")
    var result:Variant=event.get("result")
    var actor:Variant=event.get("unit_id")
    if kind not in ["move","attack"] or not result is Dictionary or not actor is String or actor.is_empty():return
    var order:Dictionary={"kind":kind,"unit_id":actor}
    if kind=="move":order["cell"]=result.get("destination")
    else:order["target_id"]=result.get("defender_id")
    var captured:Dictionary=TransportReceipts.capture(_scene,_state_snapshot,order,_viewing_side,Terrain.CELL,true)
    _a06_ai_receipt=TransportReceipts.seal(captured,event,_current_state())

func _play_a06_effects(effects:Dictionary)->void:
    var ids:Array[String]=[]
    for entry in effects.get("wrecks",[]):
        if entry.get("cell")==_selected_cell:ids.append(str(entry.get("id","")))
    TransportReceipts.play(effects,_scene,_current_state(),Terrain.CELL,_bind_a06_move_audio,_bind_a06_hit_audio,_bind_a06_wreck_audio)
    if is_instance_valid(_scene) and is_instance_valid(_cursor):
        for id in ids:
            if _scene.has_node("EfectoCaidaA06_"+id):
                _cursor.hide()
                break

func _record_m03_ai_action(event:Dictionary)->void:
    _m03_ai_receipt={}
    if not _m07_detailed_ai_active():
        return
    var kind:Variant=event.get("kind")
    var result:Variant=event.get("result")
    var actor:Variant=event.get("unit_id")
    if kind not in ["move","attack"] or not result is Dictionary or not actor is String or actor.is_empty():
        return
    var order:Dictionary={"kind":kind,"unit_id":actor}
    if kind=="move":
        order["cell"]=result.get("destination")
    else:
        order["target_id"]=result.get("defender_id")
    var captured:Dictionary=CorvetteReceipts.capture(_scene,_state_snapshot,order,_viewing_side,Terrain.CELL,true)
    _m03_ai_receipt=CorvetteReceipts.seal(captured,event,_current_state())

func _claim_action_audio(actions: Node, id: String, kind: String, role: String) -> void:
    if not is_instance_valid(actions) or not actions.has_method("bind_confirmed_sfx") or not is_instance_valid(_live_board) or not _live_board.has_method("claim_native_sfx"):
        return
    var audio: Node=_live_board.call("claim_native_sfx",self,id,kind,role) as Node
    if is_instance_valid(audio):
        actions.call("bind_confirmed_sfx",audio,self)

func _claim_target_audio(actions: Node, id: String, role: String) -> void:
    if not is_instance_valid(actions) or not actions.has_method("bind_confirmed_hit_sfx") or not is_instance_valid(_live_board) or not _live_board.has_method("claim_native_hit"):
        return
    var claim: Dictionary=_live_board.call("claim_native_hit",self,id,role)
    if not claim.is_empty():
        actions.call("bind_confirmed_hit_sfx",id,claim["audio"],self,claim["cue"])

func _claim_wreck_audio(actions: Node, model: Node3D, id: String, role: String) -> void:
    if not is_instance_valid(model) or not is_instance_valid(actions) or not actions.has_method("bind_confirmed_wreck_sfx") or not is_instance_valid(_live_board) or not _live_board.has_method("claim_native_wreck"):
        return
    var audio: Node=_live_board.call("claim_native_wreck",self,id,role) as Node
    if is_instance_valid(audio):
        actions.call("bind_confirmed_wreck_sfx",model,audio,self)

func _claim_m03_audio(actions: Node, id: String, kind: String, wreck: Node3D=null) -> void:
    if kind=="wreck":
        _claim_wreck_audio(actions,wreck,id,"corvette")
        return
    if kind=="hit":
        _claim_target_audio(actions,id,"corvette")
        return
    if not is_instance_valid(_live_board) or not _live_board.has_method("claim_native_sfx"):
        return
    var audio: Node=_live_board.call("claim_native_sfx",self,id,kind,"corvette") as Node
    if is_instance_valid(audio):
        actions.call("bind_confirmed_sfx",id,kind,audio,self)

func _claim_payload_audio(effect: Node3D, source: String) -> void:
    if not is_instance_valid(effect) or not is_instance_valid(_live_board) or not _live_board.has_method("claim_native_sfx"):
        return
    var audio: Node=_live_board.call("claim_native_sfx",self,source,"attack","bomber",true) as Node
    if is_instance_valid(audio):
        effect.call("bind_confirmed_sfx",audio,self)

func _play_m03_effects(effects:Dictionary)->void:
    var ids:Array[String]=[]
    for entry in effects.get("wrecks",[]):
        if entry.get("cell")==_selected_cell:
            ids.append(str(entry.get("id","")))
    CorvetteReceipts.play(effects,_scene,_current_state(),Terrain.CELL,_claim_m03_audio)
    if is_instance_valid(_scene) and is_instance_valid(_cursor):
        for id in ids:
            if _scene.has_node("EfectoHundimientoM03_"+id):
                _cursor.hide()
                break

func _disconnect_m02_ai_events() -> void:
    _m02_ai_receipt.clear()
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_m02_ai_action):
        _live_board.disconnect("tactical_action_committed",_record_m02_ai_action)

func _record_m02_ai_action(event: Dictionary) -> void:
    _m02_ai_receipt.clear()
    if not _m07_detailed_ai_active():
        return
    var result: Variant=event.get("result")
    if not result is Dictionary or result.get("valid")!=true or not result.get("state") is Dictionary:
        return
    var after: Dictionary=result["state"]
    var kind: String=str(event.get("kind",""))
    if kind not in ["move","attack"] or not is_same(after,_current_state()) or after.get("terrain")!=_state_snapshot.get("terrain") or after.get("faction")!=1 or result.get("action")!=kind:
        return
    var order: Dictionary={"kind":kind,"unit_id":event.get("unit_id","")}
    if kind=="move":
        order["cell"]=result.get("destination")
    else:
        order["target_id"]=result.get("defender_id","")
    var captured: Dictionary=M02Actions.capture(_scene,_state_snapshot,order,_viewing_side,true)
    _m02_ai_receipt=M02Actions.seal_ai(captured,event,after)

func _disconnect_m06_ai_events() -> void:
    _m06_ai_receipt.clear()
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_m06_ai_action):
        _live_board.disconnect("tactical_action_committed",_record_m06_ai_action)

func _record_m06_ai_action(event: Dictionary) -> void:
    _m06_ai_receipt.clear()
    if not _m07_detailed_ai_active():
        return
    var result: Variant=event.get("result")
    if not result is Dictionary or result.get("valid")!=true or not result.get("state") is Dictionary:
        return
    var after: Dictionary=result["state"]
    var kind: String=str(event.get("kind",""))
    if kind not in ["move","attack"] or not is_same(after,_current_state()) or after.get("terrain")!=_state_snapshot.get("terrain") or after.get("faction")!=1 or result.get("action")!=kind:
        return
    var order: Dictionary={"kind":kind,"unit_id":event.get("unit_id","")}
    if kind=="move":
        order["cell"]=result.get("destination")
    else:
        order["target_id"]=result.get("defender_id","")
    var captured: Dictionary=M06Actions.capture(_scene,_state_snapshot,order,_viewing_side,true)
    _m06_ai_receipt=M06Actions.seal_ai(captured,event,after)

func _disconnect_a04_ai_events() -> void:
    _a04_ai_receipt.clear()
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_a04_ai_action):
        _live_board.disconnect("tactical_action_committed",_record_a04_ai_action)

func _disconnect_a03_ai_events() -> void:
    _a03_ai_receipt.clear()
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_a03_ai_action):
        _live_board.disconnect("tactical_action_committed",_record_a03_ai_action)

func _record_a04_ai_action(event: Dictionary) -> void:
    _a04_ai_receipt.clear()
    if not _m07_detailed_ai_active():
        return
    var result: Variant=event.get("result")
    if not result is Dictionary or result.get("valid")!=true or not result.get("state") is Dictionary:
        return
    var after: Dictionary=result["state"]
    var kind: String=str(event.get("kind",""))
    if kind not in ["move","attack"] or not is_same(after,_current_state()) or after.get("terrain")!=_state_snapshot.get("terrain") or after.get("faction")!=1 or result.get("action")!=kind:
        return
    var order: Dictionary={"kind":kind,"unit_id":event.get("unit_id","")}
    if kind=="move":
        order["cell"]=result.get("destination")
    else:
        order["target_id"]=result.get("defender_id","")
    var captured: Dictionary=A04Actions.capture(_scene,_state_snapshot,order,_viewing_side,true)
    _a04_ai_receipt=A04Actions.seal_ai(captured,event,after)

func _record_a03_ai_action(event: Dictionary) -> void:
    _a03_ai_receipt.clear()
    if not _m07_detailed_ai_active():
        return
    var result: Variant=event.get("result")
    if not result is Dictionary or result.get("valid")!=true or not result.get("state") is Dictionary:
        return
    var after: Dictionary=result["state"]
    var kind: String=str(event.get("kind",""))
    if kind not in ["move","attack","attack_camp"] or not is_same(after,_current_state()) or after.get("terrain")!=_state_snapshot.get("terrain") or after.get("faction")!=1 or result.get("action")!=kind:
        return
    var order: Dictionary={"kind":kind,"unit_id":event.get("unit_id","")}
    if kind=="move":
        order["cell"]=result.get("destination")
    elif kind=="attack_camp":
        order["cell"]=result.get("camp_pos")
    else:
        order["target_id"]=result.get("defender_id","")
    var before:Dictionary=_state_snapshot
    if kind=="attack_camp":
        var camp_before:Variant=event.get("camp_visual_before")
        if not bool(_live_board.get("_ai_last_action_observable")) or not camp_before is Dictionary or camp_before.get("faction")!=1 or camp_before.get("terrain")!=_state_snapshot.get("terrain"):
            return
        before=camp_before
    var captured: Dictionary=A03Actions.capture(_scene,before,order,_viewing_side,true)
    _a03_ai_receipt=A03Actions.seal_ai(captured,event,after)

func _disconnect_m07_ai_events() -> void:
    _m07_ai_receipt={}
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_record_m07_ai_attack):
        _live_board.disconnect("tactical_action_committed",_record_m07_ai_attack)

func _m07_detailed_ai_active() -> bool:
    # Fast AI shares the authoritative action signal but has no visual replay.
    # Match A08's capture/consume lifecycle without changing battle rules.
    return visible and is_instance_valid(_live_board) and is_instance_valid(_scene) and _viewing_side==0 and bool(_live_board.get("ai_enabled")) and bool(_live_board.get("ai_detailed")) and bool(_live_board.get("_ai_running")) and bool(_live_board.get("_ai_last_action_observable"))

func _record_m07_ai_attack(facts: Dictionary) -> void:
    # Each new authoritative action supersedes any older unplayed receipt.
    _m07_ai_receipt={}
    if not _m07_detailed_ai_active():
        return
    var kind: String=str(facts.get("kind",""))
    if kind not in ["attack","move"]:
        return
    var result: Variant=facts.get("result")
    if not result is Dictionary or result.get("valid")!=true or not result.get("state") is Dictionary:
        return
    var after: Dictionary=result["state"]
    # The board may already have ended the human turn before Main has
    # refreshed this scene. Trust the exact committed enemy-turn receipt,
    # not the older presentation snapshot's active faction.
    if not is_same(after,_current_state()) or after.get("terrain")!=_state_snapshot.get("terrain") or int(after.get("faction",-1))!=1 or str(result.get("action",""))!=kind:
        return
    if kind=="move":
        _record_m07_observed_move(facts,result,after)
        return
    var attacker: String=str(result.get("attacker_id",""))
    var defender: String=str(result.get("defender_id",""))
    if attacker.is_empty() or defender.is_empty() or attacker==defender or str(facts.get("unit_id",""))!=attacker:
        return
    # Verify both authoritative participants belong to the opposing sides.
    # Their positions are not copied to any visual receipt.
    var attacker_matches: int=0
    var defender_matches: int=0
    for unit in after.get("units",[]):
        if not unit is Dictionary:
            continue
        if str(unit.get("id",""))==attacker:
            if int(unit.get("faction",-1))!=1:
                return
            attacker_matches+=1
        elif str(unit.get("id",""))==defender:
            if int(unit.get("faction",-1))!=0:
                return
            defender_matches+=1
    if attacker_matches!=1 or defender_matches!=1:
        return
    var captured: Dictionary=_capture_m07_order({"kind":"attack","unit_id":attacker,"target_id":defender},_state_snapshot)
    var participants: Dictionary=captured["participants"]
    # Limit evidence to public models and positive HP losses actually
    # supported by the committed exchange. No source position is retained.
    var supported: Dictionary={}
    for id in participants:
        var record: Dictionary=participants[id]
        var damage: Variant=result.get("damage" if id==defender else "counter_damage",0)
        if not damage is int or int(damage)<=0:
            continue
        var matching: Array=[]
        for unit in after.get("units",[]):
            if unit is Dictionary and str(unit.get("id",""))==id:
                matching.append(unit)
        if matching.size()!=1:
            continue
        var unit: Dictionary=matching[0]
        if str(unit.get("role",""))!="landing_ship" or unit.get("pos")!=record["cell"] or int(unit.get("faction",-1))!=int(record["faction"]) or not unit.get("hp") is int:
            continue
        var loss: int=int(record["hp"])-int(unit["hp"])
        if int(unit["hp"])>=0 and loss>0 and loss<=int(damage):
            record["after_hp"]=unit["hp"]
            supported[id]=record
    if not supported.is_empty():
        captured["participants"]=supported
        # Keep only an identity reference to the exact committed snapshot,
        # not a second private copy or a queue of hidden AI actions.
        _m07_ai_receipt={"after":after,"captured":captured}

# The prior public scene and the rebuilt public scene must agree on
# visibility of both endpoints. No long-route or contact-arrival replay.
func _record_m07_observed_move(facts: Dictionary, result: Dictionary, after: Dictionary) -> void:
    var id: String=str(result.get("unit_id",""))
    if id.is_empty() or str(facts.get("unit_id",""))!=id or not result.get("destination") is Vector2i:
        return
    var actions:=_scene.get_node_or_null("M07_AccionesBatalla") as Terrain.LandingActions
    if actions==null:
        return
    var model: Node3D=actions._model_for(id)
    if model==null or int(model.get_meta("faction",-1))!=1:
        return
    var origin: Vector2i=model.get_meta("cell")
    var target: Vector2i=result["destination"]
    if not Terrain.LandingActions.can_interpolate(_cells,origin,target):
        return
    var confirmed_hp: int=-1
    for snapshot in [_state_snapshot,after]:
        var matches: int=0
        for unit in snapshot.get("units",[]):
            if not unit is Dictionary or str(unit.get("id",""))!=id:
                continue
            matches+=1
            var expected: Vector2i=origin if is_same(snapshot,_state_snapshot) else target
            if str(unit.get("role",""))!="landing_ship" or int(unit.get("faction",-1))!=1 or not unit.get("hp") is int or unit["hp"]<=0 or unit.get("pos")!=expected:
                return
            if is_same(snapshot,after):
                confirmed_hp=unit["hp"]
        if matches!=1:
            return
    var world: Vector3=Terrain.world_at(origin)+Vector3(0,Terrain.height_at(_cells,origin)-0.04,0)
    _m07_ai_receipt={"after":after,"captured":{"participants":{},"move":{
        "id":id,"origin":origin,"target":target,"world":world,"faction":1,"observed_ai":true,"after_hp":confirmed_hp}}}

func _consume_m07_ai_attack(current: Dictionary) -> Dictionary:
    var receipt: Dictionary=_m07_ai_receipt
    _m07_ai_receipt={}
    if not _m07_detailed_ai_active() or receipt.is_empty() or not is_same(receipt.get("after"),current):
        return {}
    var captured: Dictionary=receipt.get("captured",{})
    # Dictionary identity alone cannot detect an in-place edit after the
    # signal. Retain only scalar facts for already-public M07 participants.
    # No full private snapshot, hidden unit coordinates or new gameplay rule.
    if current.get("faction")!=1 or not current.get("units") is Array:
        return {}
    var expected: Dictionary={}
    for id in captured.get("participants",{}):
        var record: Dictionary=captured["participants"][id]
        expected[id]={"cell":record["cell"],"faction":record["faction"],"hp":record["after_hp"]}
    var move: Dictionary=captured.get("move",{})
    if not move.is_empty():
        expected[move["id"]]={"cell":move["target"],"faction":move["faction"],"hp":move["after_hp"]}
    if expected.is_empty():
        return {}
    var seen: Dictionary={}
    for unit in current["units"]:
        if not unit is Dictionary:
            continue
        var id: String=str(unit.get("id",""))
        if not expected.has(id):
            continue
        var record: Dictionary=expected[id]
        if seen.has(id) or unit.get("role")!="landing_ship" or unit.get("pos")!=record["cell"] or unit.get("faction")!=record["faction"] or not unit.get("hp") is int or unit["hp"]!=record["hp"]:
            return {}
        seen[id]=true
    return captured if seen.size()==expected.size() else {}

func _disconnect_camp_ai() -> void:
    _camp_ai_receipt={}
    if is_instance_valid(_live_board) and _live_board.has_signal("tactical_action_committed") and _live_board.is_connected("tactical_action_committed",_on_camp_board_action):
        _live_board.disconnect("tactical_action_committed",_on_camp_board_action)

func _on_camp_board_action(event:Dictionary) -> void:
    # Every newer action supersedes any prior unplayed camp receipt.
    _camp_ai_receipt={}
    if not visible or not is_instance_valid(_live_board):
        return
    _camp_ai_receipt=CampPlayback.capture_ai(_live_board,_scene,_viewing_side,event)

var _hud_duty: Array = [] # Whose turn the controls last announced.

func sync_live_battle(sync_key: int) -> void:
    if not visible or not is_instance_valid(_live_board):
        return
    var ownership_changed:bool=_has_external_pending_order()!=_live_external_pending
    var retired_local:bool=not _order_quote.is_empty() and not Orders.owns_preview(_live_board,_order_quote)
    if retired_local:
        _drop_3d_quote() # Retire only the local obsolete reference.
    var refresh_controls:bool=ownership_changed or retired_local
    var wanted_quality: bool = _prefer_high_quality and not bool(_live_board.get("battery_saver"))
    # A profile switch can be deferred while a quote owns a pending order.
    # Even if the caller's summary key is unchanged on the next frame, the
    # first safe opportunity must apply it, without discarding that quote.
    var apply_quality: bool = wanted_quality != _high_quality_live and _order_quote.is_empty() and _live_board.get("pending_order").is_empty()
    if _live_sync_key == sync_key and not apply_quality:
        if refresh_controls:
            _update_order_ui()
        return
    _live_sync_key = sync_key
    var current: Dictionary = _current_state()
    if current == _state_snapshot and apply_quality:
        _refresh_from_board(true)
        return
    if current != _state_snapshot:
        var hidden_turn: bool = bool(_live_board.get("_ai_running")) and not bool(_live_board.get("_ai_last_action_observable")) and _live_board.get("told_turns") in [null,_told_turns]
        # Whose turn it is must be seen even when none of their orders is: a
        # person on another phone may take minutes. The board is drawn again
        # once, with what this player has just done.
        var on_duty: Array = [current.get("faction"),Commands.active(current.get("economy"))]
        var turn_passed: bool = on_duty != [_state_snapshot.get("faction"),Commands.active(_state_snapshot.get("economy"))]
        if hidden_turn and turn_passed and _live_board.get("remote") != null and Commands.at_the_controls(_state_snapshot,true):
            hidden_turn = false
        if hidden_turn:
            if on_duty != _hud_duty:
                _hud_duty = on_duty
                _sync_immersive_hud()
            _camp_ai_receipt={}
            _a08_ai_receipt.clear()
            _a08_move_receipt.clear()
            _m07_ai_receipt={}
            _m03_ai_receipt={}
            _m08_ai_receipt={}
            _m04_ai_receipt={}
            _a06_ai_receipt.clear()
            _m02_ai_receipt.clear()
            _m06_ai_receipt.clear()
            _a04_ai_receipt.clear()
            _a03_ai_receipt.clear()
            return
        if int(current.get("winner",-1)) != -1 and not _ends_in_sight():
            close_view()
            return
        _drop_3d_quote()
        # Transfer independent receipts across a single scene refresh.
        var camp_receipt:Dictionary=_camp_ai_receipt
        _camp_ai_receipt={}
        var a08_move:Dictionary=_consume_a08_ai_move(current)
        var a08_ai:Dictionary=_consume_a08_ai_attack(current)
        var a08_pre_hp:Dictionary={}
        for id in a08_ai:
            a08_pre_hp[id]=a08_ai[id]["hp"]
        var a08_wrecks:Array[Dictionary]=_take_a08_confirmed_wrecks(a08_ai,a08_pre_hp)
        var m03_effects:Dictionary=CorvetteReceipts.collect(_m03_ai_receipt,_scene,current,Terrain.CELL,_m07_detailed_ai_active())
        var m08_effects:Dictionary=SurfaceDroneReceipts.collect(_m08_ai_receipt,_scene,current,Terrain.CELL,_m07_detailed_ai_active())
        var m04_effects:Dictionary=FrigateReceipts.collect(_m04_ai_receipt,_scene,current,Terrain.CELL,_m07_detailed_ai_active())
        var a06_effects:Dictionary=TransportReceipts.collect(_a06_ai_receipt,_scene,current,Terrain.CELL,_m07_detailed_ai_active())
        var m02_effects:Dictionary=M02Actions.consume_ai(_m02_ai_receipt,current,_scene,_m07_detailed_ai_active())
        var m06_effects:Dictionary=M06Actions.consume_ai(_m06_ai_receipt,current,_scene,_m07_detailed_ai_active())
        var a04_effects:Dictionary=A04Actions.consume_ai(_a04_ai_receipt,current,_scene,_m07_detailed_ai_active())
        var a03_effects:Dictionary=A03Actions.consume_ai(_a03_ai_receipt,current,_scene,_m07_detailed_ai_active())
        var m07_ai: Dictionary=_consume_m07_ai_attack(current)
        var effects: Dictionary={"hits":[],"wrecks":[]}
        if not m07_ai.is_empty():
            effects=_collect_m07_results(m07_ai,_scene,current)
        _refresh_from_board(true)
        _adopt_a08_public_wrecks(a08_wrecks)
        _play_a08_ai_impacts(a08_ai)
        _play_a08_ai_move(a08_move)
        _adopt_m07_wrecks(effects["wrecks"])
        if not m07_ai.is_empty():
            _play_m07_results(m07_ai,effects)
        _play_m03_effects(m03_effects)
        _play_m08_effects(m08_effects)
        _play_m04_effects(m04_effects)
        _play_a06_effects(a06_effects)
        _play_m02_effects(m02_effects)
        _play_m06_effects(m06_effects)
        _play_a04_effects(a04_effects)
        _play_a03_effects(a03_effects)
        CampPlayback.play(_live_board,_scene,_viewing_side,camp_receipt)
        return
    _camp_ai_receipt={}
    _a08_ai_receipt.clear()
    _a08_move_receipt.clear()
    _m07_ai_receipt={}
    _m03_ai_receipt={}
    _m08_ai_receipt={}
    _m04_ai_receipt={}
    _m02_ai_receipt.clear()
    _a06_ai_receipt.clear()
    _m06_ai_receipt.clear()
    _a04_ai_receipt.clear()
    _a03_ai_receipt.clear()
    if refresh_controls:
        _update_order_ui()
    else:
        _sync_immersive_hud()
    if immersive_hud != null and immersive_hud.radar != null:
        immersive_hud.radar.queue_redraw()

# Where the centre of a tile is drawn, from the numbers of the camera: the
# board fills the screen, so a corner of it is always under some panel.
func tile_on_screen(cell: Vector2i) -> Vector2:
    var away: Vector3 = Terrain.world_at(cell)-Vector3(_look_at.x,0.0,_look_at.z)
    var across: float = away.x*cos(_yaw)-away.z*sin(_yaw)
    var depth: float = (away.x*sin(_yaw)+away.z*cos(_yaw))*sin(_elevation)
    return holder.position+holder.size*0.5+Vector2(across,depth)*(holder.size.y/_camera_size)

# With the army in a corner the card of the chosen unit hid that unit, its
# neighbours and where it could go. It is placed once per unit and position:
# it does not wander while the map is dragged.
func _seat_unit_card() -> void:
    if not _map_only or not immersive_hud.unit_panel.visible or _camera_size <= 0.0:
        return
    var state: Dictionary = _live_board.state
    var chosen: Dictionary = {}
    for unit in state.get("units",[]):
        if unit is Dictionary and str(unit.get("id","")) == str(_live_board.selected_id) and unit.get("pos") is Vector2i:
            chosen = unit
    if chosen.is_empty():
        return
    var key: Array = [chosen["id"],chosen["pos"]]
    if immersive_hud._card_seat.has_area() and key == _card_key:
        return
    _card_key = key
    # What each tile is worth uncovered: only what the player already sees.
    var worth: Dictionary = {}
    var reach: int = clampi(int(chosen.get("move_points",chosen.get("move",3))),1,6)
    for y in range(-reach,reach+1):
        for x in range(-reach+absi(y),reach-absi(y)+1):
            worth[chosen["pos"]+Vector2i(x,y)] = 1
    var economy: Variant = state.get("economy")
    for site in economy.get("sites",[]) if economy is Dictionary else []:
        if site.get("owner") == chosen.get("faction"):
            worth[site["pos"]] = worth.get(site["pos"],0)+2
    for unit in state["units"]:
        if int(unit.get("hp",0)) > 0 and (unit.get("faction") == chosen.get("faction") or bool(_cells.get(unit["pos"],{}).get("visible",false))):
            worth[unit["pos"]] = worth.get(unit["pos"],0)+4
    worth[chosen["pos"]] += 12
    var origin: Vector2 = immersive_hud.get_global_rect().position-get_global_rect().position
    var half := Vector2(1.0,sin(_elevation))*Terrain.CELL*0.3*(holder.size.y/_camera_size)
    var best := Rect2()
    var least := INF
    for seat: Rect2 in immersive_hud.unit_card_seats(full_screen_capsule.get_rect().end.y-origin.y+9.0):
        # The usual place wins unless it really is in the way.
        var hidden: float = 0.0 if least == INF else 3.0
        var there := Rect2(seat.position+origin-half,seat.size+half*2.0)
        for cell: Vector2i in worth:
            if cell.x >= 0 and cell.y >= 0 and cell.x < _dims.x and cell.y < _dims.y and there.has_point(tile_on_screen(cell)):
                hidden += worth[cell]
        if hidden < least:
            least = hidden
            best = seat
    immersive_hud.seat_unit_card(best)

func _has_external_pending_order() -> bool:    return is_instance_valid(_live_board) and not (_live_board.get("pending_order") as Dictionary).is_empty() and not Orders.owns_preview(_live_board,_order_quote)

func _sync_immersive_hud(current_choices: Variant = null) -> void:
    if immersive_hud == null or not _immersive_mode or _live_board == null:
        return
    immersive_hud.call("refresh_from_board")
    _seat_unit_card()
    if _map_only:
        full_screen_capsule.mirror(immersive_hud)
        _mark_units_in_need()
    var external_pending:bool=_has_external_pending_order()
    _live_external_pending=external_pending
    var cancel_button:Button=immersive_hud.get("order_cancel") as Button
    cancel_button.disabled=external_pending
    cancel_button.tooltip_text="Orden pendiente en otra pantalla." if external_pending else "Descartar orden sin perder la unidad seleccionada"
    if external_pending:
        # This view cannot cancel or replace another view's ticket. Do not
        # leave an affirmative shared-HUD instruction or an inert X.
        immersive_hud.order_panel.show()
        immersive_hud.order_title.text="ORDEN EN OTRA VISTA"
        immersive_hud.order_detail.text="Pendiente en otra pantalla."
        immersive_hud.order_detail.tooltip_text=""
    # Shared HUD sees the board's pending order, but this view may only
    # change or confirm its own exact quote. Never adopt an external order.
    var choices: Dictionary = current_choices if current_choices is Dictionary else Orders.attack_choices(_live_board,_order_quote)
    var choose_button:Button=immersive_hud.get("attack_target_button") as Button
    choose_button.visible=not choices.is_empty()
    choose_button.disabled=choices.is_empty()
    var confirm_button:Button=immersive_hud.get("camp_confirm_button") as Button
    if not Orders.owns_preview(_live_board,_order_quote):
        # The shared HUD can display an external 2D preview but must not
        # offer to confirm it through this 3D view.
        confirm_button.hide()
        confirm_button.disabled=true
    elif not choices.is_empty():
        confirm_button.visible=true
        confirm_button.disabled=false
        confirm_button.tooltip_text="Confirmar ataque al objetivo elegido."

func _zoom_from_hud(step: int) -> void:
    if step > 0:
        _zoom_in()
    elif step < 0:
        _zoom_out()

func _center_camera_on_own_units() -> void:
    if _scene == null:
        return
    var center: Vector2i = _focus_for_selected(
        _current_state(),str(_live_board.get("selected_id")) if _live_board != null else "")
    _auto_fit = false
    _look_at = Terrain.world_at(center)+Vector3.UP*GROUND_Y
    _refresh_camera()

func _open_3d_command_center() -> void:
    close_view()
    command_center_requested.emit()

func _open_3d_objectives() -> void:
    close_view()
    objectives_requested.emit()

func _end_turn_3d() -> void:
    if not Orders.can_control(_live_board) or not _order_quote.is_empty() or _has_external_pending_order():
        return
    end_turn_requested.emit()
    if _live_board == null:
        return
    if int(_current_state().get("winner",-1)) != -1:
        close_view()
    else:
        _refresh_from_board()

func _cargo_3d() -> void:
    if not Orders.can_control(_live_board) or not _order_quote.is_empty() or _has_external_pending_order():
        return
    if bool(_live_board.call("use_cargo_action")):
        _after_transport()

# The order may have changed the board, or only who steps out next.
func _after_transport() -> void:
    if _current_state() != _state_snapshot:
        _refresh_from_board()
    _selected_hint_unit_id = str(_live_board.get("selected_id"))
    _refresh_ranges()
    _update_order_ui()

func _undo_move_3d() -> void:
    if not Orders.can_control(_live_board) or not _order_quote.is_empty() or _has_external_pending_order():
        return
    if bool(_live_board.call("undo_move")):
        _refresh_from_board()

func _resupply_3d() -> void:
    if not Orders.can_control(_live_board) or not _order_quote.is_empty():
        return
    if not bool(_live_board.call("can_resupply_selected")):
        return
    resupply_requested.emit()
    _refresh_from_board()

# Pure sizing contract: normal quality uses the available pixels up to
# the existing GPU cap; the old 640x400 budget is only for battery saver.
static func tactical_render_shrink(target: Vector2, battery_saver: bool = false, high_quality: bool = false) -> int:
    if not NativeFramebuffer.valid_logical_extent(target):
        return 1
    var cap := Vector2(640,400) if battery_saver else (Vector2(2560,1440) if high_quality else Vector2(1600,900))
    return clampi(ceili(maxf(target.x/cap.x,target.y/cap.y)),1,8)

func _sync_viewport_size() -> void:
    # A non-stretched viewport has an explicitly managed pixel size.
    # Deferred layout callbacks must not override that owner's resolution.
    if preview == null or holder == null:
        return
    if holder.size!=_last_input_extent:
        _last_input_extent=holder.size
        _reset_gesture()
        if _map_only and is_instance_valid(_scene) and is_instance_valid(camera) and NativeFramebuffer.valid_logical_extent(holder.size):
            _frame_full_board()
        elif _auto_fit and is_instance_valid(_scene) and is_instance_valid(camera) and NativeFramebuffer.valid_logical_extent(holder.size):
            _camera_size = overview_size(_dims,holder.size)
            _refresh_camera()
    if not NativeFramebuffer.valid_logical_extent(holder.size):
        return
    if _native_framebuffer.active:
        _native_framebuffer.sync(holder,preview)
        return
    if not holder.stretch:
        return
    var saver: bool = is_instance_valid(_live_board) and bool(_live_board.get("battery_saver"))
    var shrink: int = tactical_render_shrink(holder.size,saver,_full_resolution_live())
    # With stretch enabled Godot owns the SubViewport size; a manual
    # assignment is rejected with a native warning. Keep a single owner.
    holder.stretch_shrink = shrink

# The original V40 water drifts on one battle-local texture at 10 Hz.
# Rebuilds keep their phase; battery saver and closing stop the drift.
func _apply_water_phase() -> void:
    if is_instance_valid(_scene) and _scene.has_meta("water_material_v40"):
        var material := _scene.get_meta("water_material_v40") as StandardMaterial3D
        material.uv1_offset = Vector3(_water_clock*0.01,_water_clock*0.02,0.0)

func _advance_water(delta: float) -> void:
    if not is_instance_valid(_scene) or not _scene.has_meta("water_material_v40"):
        return
    if is_instance_valid(_live_board) and bool(_live_board.get("battery_saver")):
        _water_tick = 0.0
        return
    _water_tick += maxf(delta,0.0)
    if _water_tick >= 0.1:
        _water_clock = fposmod(_water_clock+_water_tick,100.0)
        _water_tick = 0.0
        _apply_water_phase()

func _process(_delta: float) -> void:
    _advance_water(_delta)
    # SubViewportContainer may apply a new OS display-scale factor one frame
    # after resizing. Guard ACTUAL GPU texture dimensions, not just UI sizes.
    if not is_visible_in_tree() or preview == null or holder == null:
        if _engineer_index.pending() or not _engineer_index._session.is_empty():
            _engineer_index.close()
        if _paced:
            _paced = false
            Pace.begin()
        return
    _paced = true
    Pace.step(_calm())
    Terrain.Shelf.tick()
    if is_instance_valid(_live_board) and _live_board.has_method("_record_move_effect") and is_instance_valid(_scene) and _live_board.told_turns == _told_turns:
        hit_feedback.advance(_delta,_live_board,_viewing_side,_scene,_cells)
        _public_motion.step(_scene,_cells,_live_board,_viewing_side,hit_feedback)
        _leaving.part(_scene,_live_board,hit_feedback)
        _telling = _live_board.telling()
        _look = maxf(0.0,_look-maxf(_delta,0.0))
        if _look < LAST_LOOK-SHORTEST_LOOK and not (_ends_in_sight() or hit_feedback.telling()):
            _look = 0.0
    var projection_ok: bool = NativeFramebuffer.projection_ready(holder,preview,camera)
    if projection_ok!=_projection_was_ready:
        _projection_was_ready=projection_ok
        _sync_3d_radar_footprint()
    if not projection_ok:
        _reset_gesture()
    if _engineer_index_enabled:
        _engineer_index.step(_engineer_index_interaction_busy())
    if is_instance_valid(_climate):
        _climate.advance(_delta,_live_board != null and bool(_live_board.get("battery_saver")),
            GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))
    if _native_framebuffer.active:
        _native_framebuffer.sync(holder,preview)
        return
    var saver: bool = is_instance_valid(_live_board) and bool(_live_board.get("battery_saver"))
    var cap := Vector2i(640,400) if saver else (Vector2i(2560,1440) if _full_resolution_live() else Vector2i(1600,900))
    if preview.size.x > cap.x or preview.size.y > cap.y:
        holder.stretch_shrink = mini(8,holder.stretch_shrink+1)

# Nothing on the map is being told, moved or thought.
func _calm() -> bool:
    return not (_telling or _look > 0.0 or hit_feedback.busy() or _engineer_index_interaction_busy()
        or is_instance_valid(_live_board) and "motion_effects" in _live_board and not _live_board.motion_effects.is_empty())

# Graphics options (GraphicsPreferences) on top of the quality profile: the
# high-quality profile keeps its models; resolution and MSAA can be lowered.
func _full_resolution_live() -> bool:
    return _high_quality_live and GraphicsPrefs.enabled("native_resolution")

func _apply_render_options() -> void:
    if preview == null or holder == null:
        return
    if _full_resolution_live():
        _native_framebuffer.enable(holder,preview)
    else:
        _native_framebuffer.disable(holder,preview)
    preview.msaa_3d = Viewport.MSAA_2X if _high_quality_live and GraphicsPrefs.enabled("antialiasing") else Viewport.MSAA_DISABLED

# Called when a graphics option changes while this view exists. No rebuild:
# resolution, MSAA, shadows and particles all apply to the current scene.
func apply_graphics_preferences() -> void:
    _apply_render_options()
    _sync_viewport_size()
    if is_instance_valid(_climate):
        _climate.advance(0.0,is_instance_valid(_live_board) and bool(_live_board.get("battery_saver")),
            GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))

func _engineer_index_interaction_busy() -> bool:
    # Cosmetic background work has lower priority than touch/camera,
    # order confirmation and the real AI turn. No state is modified.
    return _mouse_down or not _touch_points.is_empty() or not _order_quote.is_empty() or (is_instance_valid(_live_board) and bool(_live_board.get("_ai_running")))

func set_engineer_index_enabled(enabled: bool) -> void:
    # Developer/QA escape hatch; disabling stops new work and releases the
    # cache. Already installed exact resources remain until the next rebuild.
    var next: bool=enabled and not OS.has_feature("web")
    if next==_engineer_index_enabled:
        return
    _engineer_index_enabled=next
    _engineer_index.close()
    if next and is_instance_valid(_scene) and is_visible_in_tree():
        _engineer_index.attach(_scene)

func engineer_index_receipt() -> Dictionary:
    return _engineer_index.receipt()

func _exit_tree() -> void:
    if _paced:
        Pace.begin()
    _restore_occluded_board()
    _release_live_sfx()
    _engineer_index.close()

func _bind_confirmed_move_audio(driver:Node,id:String,role:String)->void:
    if not is_instance_valid(driver) or not driver.has_method("bind_confirmed_move_sfx") or not is_instance_valid(_live_board) or not _live_board.has_method("claim_native_sfx"):return
    var audio:Node=_live_board.call("claim_native_sfx",self,id,"move",role) as Node
    if is_instance_valid(audio):driver.call("bind_confirmed_move_sfx",id,audio,self)

func _bind_m04_move_audio(driver:Node,id:String)->void:
    _bind_confirmed_move_audio(driver,id,"frigate")

func _bind_m04_hit_audio(driver:Node,id:String)->void:
    _claim_target_audio(driver,id,"frigate")

func _bind_m04_wreck_audio(driver:Node,model:Node3D,id:String)->void:
    _claim_wreck_audio(driver,model,id,"frigate")

func _bind_a06_move_audio(driver:Node,id:String)->void:
    _bind_confirmed_move_audio(driver,id,"transport_heli")

func _bind_a06_hit_audio(driver:Node,id:String)->void:
    _claim_target_audio(driver,id,"transport_heli")

func _bind_a06_wreck_audio(driver:Node,model:Node3D,id:String)->void:
    _claim_wreck_audio(driver,model,id,"transport_heli")

func _release_live_sfx() -> void:
    if is_instance_valid(_live_board) and _live_board.has_method("release_sfx_3d_owner"):
        _live_board.call("release_sfx_3d_owner",self)

# Orthographic size measures visible world height. Fit the *projected*
# rectangle with the same 8% breathing room as IsoProjection, using the
# logical holder so battery-saver resolution changes cannot move the map.
static func overview_size(dims: Vector2i, extent: Vector2) -> float:
    var aspect := extent.x/extent.y if NativeFramebuffer.valid_logical_extent(extent) else 16.0/9.0
    var span := float(dims.x+dims.y)*Terrain.CELL*cos(DEFAULT_YAW)
    return maxf(7.0,maxf(span/aspect,span*sin(ELEVATION))/0.92)

# The overview can put an entire deployment under the radar on large
# fogged boards. Fit the friendly formation in the unobstructed middle
# instead. Neither unseen terrain nor enemy deployments affect the camera.
static func deployment_frame(state: Dictionary, viewer: int, dims: Vector2i, extent: Vector2) -> Dictionary:
    if (viewer not in [0,1] or not PublicSight.enabled(state) or not state.has("opening")
            or dims.x <= 10 or dims.y <= 8 or not state.get("units") is Array):
        return {}
    var right := Vector3(cos(DEFAULT_YAW),0,-sin(DEFAULT_YAW))
    var forward := Vector3(sin(DEFAULT_YAW),0,cos(DEFAULT_YAW))
    var bounds := Rect2()
    var found := false
    for unit in state.units:
        if (not unit is Dictionary or unit.get("faction") != viewer or not unit.get("hp") is int
                or unit.hp <= 0 or not unit.get("pos") is Vector2i or not Rect2i(Vector2i.ZERO,dims).has_point(unit.pos)):
            continue
        var world := Terrain.world_at(unit.pos)
        var point := Vector2(world.dot(right),world.dot(forward))
        bounds = bounds.expand(point) if found else Rect2(point,Vector2.ZERO)
        found = true
    if not found:
        return {}
    var aspect := extent.x/extent.y if NativeFramebuffer.valid_logical_extent(extent) else 16.0/9.0
    var width := bounds.size.x+2.0*Terrain.CELL
    var depth := (bounds.size.y+2.0*Terrain.CELL)*sin(ELEVATION)
    var zoom := maxf(7.0*Terrain.CELL,maxf(width/(0.54*aspect),depth/0.46))
    if zoom >= overview_size(dims,extent):
        return {}
    var middle := bounds.get_center()
    var last := Terrain.world_at(dims-Vector2i.ONE)
    # Leave room towards the front, plus clearance for aircraft and HP bars.
    var offset := clampf(last.dot(right)*0.5-middle.x,-0.07*zoom*aspect,0.07*zoom*aspect)
    var focus := right*(middle.x+offset)+forward*(middle.y-0.05*zoom/sin(ELEVATION))
    return {"zoom":zoom,"focus":Vector3(clampf(focus.x,0,last.x),GROUND_Y,clampf(focus.z,0,last.z))}

func clear_camera_bookmark() -> void:
    _camera_bookmark.clear()
    # A replaced battle session starts from deployment headings again.
    _public_motion.clear_headings()

func _refresh_camera() -> void:
    if camera == null:
        return
    _elevation = ELEVATION
    if _map_only and holder != null and _dims.x > 0 and _dims.y > 0:
        _hold_full_board()
        _show_minimap()
    camera.size = _camera_size
    var horizontal := Vector3(sin(_yaw),0,cos(_yaw))
    var direction := horizontal*cos(_elevation)+Vector3.UP*sin(_elevation)
    camera.position = _look_at+direction*maxf(12.0,_camera_size*1.15)
    camera.look_at(_look_at,Vector3.UP)
    _sync_3d_radar_footprint()

# Project the actual viewport corners onto the public reference ground
# plane. The radar is informational; this does not query hidden terrain,
# recenter the 2D board, or alter an order. Cell centers are integer x/z
# in the 3D terrain; add half a cell to express tile-edge coordinates.
func _sync_3d_radar_footprint() -> void:
    if not _immersive_mode or immersive_hud == null:
        return
    var radar_view: Control = immersive_hud.get("radar") as Control
    if not is_instance_valid(radar_view):
        return
    if not NativeFramebuffer.projection_ready(holder,preview,camera):
        # Do not display a stale camera footprint while the surface is lost.
        radar_view.call("set_projected_viewport",PackedVector2Array())
        return
    var grid := PackedVector2Array()
    var extent := Vector2(preview.size)
    if extent.x > 0.0 and extent.y > 0.0:
        for corner in [Vector2.ZERO,Vector2(extent.x,0),extent,Vector2(0,extent.y)]:
            var origin: Vector3 = camera.project_ray_origin(corner)
            var ray: Vector3 = camera.project_ray_normal(corner)
            if not origin.is_finite() or not ray.is_finite() or absf(ray.y) <= 0.000001:
                grid.clear()
                break
            var depth: float = (GROUND_Y-origin.y)/ray.y
            if not is_finite(depth) or depth < 0.0:
                grid.clear()
                break
            var ground: Vector3 = origin+ray*depth
            if not ground.is_finite():
                grid.clear()
                break
            grid.append(Vector2(ground.x,ground.z)/Terrain.CELL+Vector2(0.5,0.5))
    radar_view.call("set_projected_viewport",grid)

func _zoom_in() -> void:
    _zoom_anchored(1.0/1.28,holder.size*0.5)

func _zoom_out() -> void:
    _zoom_anchored(1.28,holder.size*0.5)

func _rotate_camera() -> void:
    # The button visits the four diagonal views; two-finger twist remains free.
    _yaw = fposmod(_yaw+PI*0.5,TAU)
    _refresh_camera()

static func _friendly_selection(state: Dictionary, selected_id: String, viewer: int) -> String:
    if selected_id.is_empty() or viewer not in [0,1]:
        return ""
    for unit in state.get("units",[]):
        if unit is Dictionary and str(unit.get("id","")) == selected_id and int(unit.get("faction",-1)) == viewer and int(unit.get("hp",0)) > 0:
            return selected_id
    return ""

func _focus_for_selected(state: Dictionary, selected_id: String) -> Vector2i:
    var friendly_id: String = _friendly_selection(state,selected_id,_viewing_side)
    if not friendly_id.is_empty():
        for unit in state.get("units",[]):
            if unit is Dictionary and str(unit.get("id","")) == friendly_id:
                return unit["pos"]
    for unit in state.get("units",[]):
        if unit is Dictionary and int(unit.get("faction",-1)) == _viewing_side and int(unit.get("hp",0)) > 0 and Commands.same(state.get("economy"),unit,Commands.in_hand(state.get("economy"),_viewing_side)):
            return unit["pos"]
    return Vector2i(_dims.x/2,_dims.y/2)

func open_from_state(state: Dictionary, selected_id: String = "", viewer: int = 0,
        show_ranges: bool = true, high_quality: bool = false, live_layout: bool = false, preserve_sfx_owner: bool = false) -> bool:
    # Reject invalid maps before modifying any displayed scene or pending order.
    var terrain: Variant = state.get("terrain",[])
    if not terrain is Array or not Rules.valid_terrain(terrain) or not state.get("units",[]) is Array:
        return false
    # A valid detached preview must not orphan a live pending order either.
    if is_instance_valid(_live_board):
        var pending: Variant = _live_board.get("pending_order")
        if pending is Dictionary and not pending.is_empty():
            return false
    var weather_mode: String = WeatherRules.from_state(state)
    var initial := Vector2(1.0 if weather_mode==WeatherRules.RAIN else 0.0,
        1.0 if weather_mode==WeatherRules.SNOW else 0.0)
    var initial_motion:=Vector2.ZERO
    # Only preserve the same live board; detached/new battle previews start
    # with their authoritative current weather and a fresh animation clock.
    if is_instance_valid(_climate) and is_instance_valid(_live_board) and preserve_sfx_owner:
        initial = _climate.weights()
        initial_motion=_climate.motion_state()
    var drawn: Dictionary = state
    if is_instance_valid(_live_board) and preserve_sfx_owner and _viewing_side == viewer:
        drawn = _with_leavers(state)
        hit_feedback.adopt_casualties(_scene,_live_board,viewer)
    else:
        hit_feedback.reset()
        _leaving.clear()
        _telling = false
        _look = 0.0
    var transfer: Terrain.UnitTransfer = Terrain.UnitTransfer.new() if _opening_live else null
    var reuse_live := reuse_unit_models and transfer != null and preserve_sfx_owner and _viewing_side == viewer and _high_quality_live == high_quality
    _viewing_side = viewer if viewer in [0,1] else 0
    var public_selection: String = _friendly_selection(state,selected_id,_viewing_side)
    # Preserve the full live rectangle during a turn refresh. Avoid
    # reallocating the large GPU framebuffer for a transient legacy layout.
    # Detached viewers remain read-only.
    if not preserve_sfx_owner:
        _release_live_sfx()
    _set_immersive_mode(live_layout)
    _disconnect_a08_ai_events()
    _disconnect_m07_ai_events()
    _disconnect_m03_ai_events()
    _disconnect_m08_ai_events()
    _disconnect_m04_ai_events()
    _disconnect_a06_ai_events()
    _disconnect_m02_ai_events()
    _disconnect_m06_ai_events()
    _disconnect_a04_ai_events()
    _disconnect_a03_ai_events()
    _disconnect_camp_ai()
    _live_board = null
    _live_sync_key = null
    _live_external_pending = false
    _order_quote.clear()
    # All four handles belong to the old scene. Preserve only public visual weights and phase.
    _climate = null
    _cursor = null
    _ranges_node = null
    _recent_ranges.clear()
    _engineer_index.detach_for_rebuild()
    # Same live battle, same viewer, same quality: hand over the unit models
    # nothing has animated. Never across battles, sides or detached previews.
    if reuse_live and is_instance_valid(_scene):
        transfer.collect(_scene,_public_motion._active)
    _public_motion.reset()
    if is_instance_valid(_scene):
        _scene.free()
    _scene = null
    _high_quality_live = high_quality
    _apply_render_options()
    var model: Node3D = Terrain.build(drawn,public_selection,_viewing_side,false,false,false,false,false,high_quality,{},transfer)
    if transfer != null:
        transfer.discard_remaining()
    if model == null:
        _selected_cell = Vector2i(-1,-1)
        _dims = Vector2i.ZERO
        close_view()
        return false
    _scene = model
    _apply_relief()
    _apply_water_phase()
    var visual_biome: String = Biomes.from_state(state)
    var background: Color = Color("#394d5b")
    match visual_biome:
        Biomes.WINTER:
            background = Color("#9fb6c2")
        Biomes.CANYON:
            background = Color("#8d8377")
        Biomes.COASTAL:
            background = Color("#4d7d89")
        Biomes.DESERT:
            background = Color("#aa967a")
        Biomes.URBAN:
            background = Color("#687782")
        Biomes.TROPICAL:
            background = Color("#3d7469")
        Biomes.WETLAND:
            background = Color("#5d7164")
        Biomes.ARCHIPELAGO:
            background = Color("#4e8999")
    for child in preview.get_children():
        if child is WorldEnvironment and child.environment != null:
            child.environment.background_color = background
    _state_snapshot = state.duplicate(true)
    _selected_hint_unit_id = public_selection
    _ranges_visible = show_ranges and ViewMode.ranges()
    _reset_gesture()
    preview.add_child(_scene)
    city_perf_probe.attach_battle(_scene)
    city_perf_probe.set_recording(ViewMode.fps())
    _cells = model.get_meta("public_cells")
    _dims = model.get_meta("board_size")
    # R2: keep each unit's last presented heading across the rebuild.
    _public_motion.apply_headings(_scene,_dims,_viewing_side)
    status_overlay.show_enemy_health = str(state.get("enemy_intel","full")) != "basic"
    status_overlay.refresh(_scene,drawn,_viewing_side)
    hit_feedback.set_wounded(status_overlay.wounded())
    if enemy_card != null and enemy_card.visible:
        enemy_card.hide()
    var atmosphere: Environment
    var sunlight: DirectionalLight3D
    for child in preview.get_children():
        if child is WorldEnvironment:
            atmosphere = child.environment
        elif child is DirectionalLight3D:
            sunlight = child
    _climate = Climate.new()
    _climate.name = "ClimaTactico3D"
    _climate.void_color = FULL_BOARD_VOID if _map_only else Color.TRANSPARENT
    _scene.add_child(_climate)
    var no_origins: Array[Vector3] = []
    var climate_data: Dictionary = {"origins":no_origins,"surface":null}
    if weather_mode!=WeatherRules.CLEAR or state.has("weather_cycle") or initial.length_squared()>0.0:
        climate_data = Terrain.weather_geometry(_cells,visual_biome,_scene.has_meta(Terrain.Sight.FOG))
    _climate.configure(climate_data["origins"],climate_data["surface"],
        atmosphere,sunlight,background,weather_mode,initial,false,initial_motion)
    # Open on the *whole* tactical environment, not zoomed into the first
    # soldier in a corner. The user can still focus the selected unit later.
    _look_at = Terrain.world_at(_dims-Vector2i.ONE)*0.5+Vector3.UP*GROUND_Y
    _auto_fit = true
    _camera_size = overview_size(_dims,holder.size)
    _yaw = DEFAULT_YAW
    # Set the REAL camera before the first rendered frame. Otherwise
    # Camera3D starts at its tiny default size, needlessly building LOD0
    # cities and cutting off the tactical battlefield on open.
    _refresh_camera()
    _selected_cell = Vector2i(-1,-1)
    inspect_cell(_focus_for_selected(state,public_selection),false,not _opening_live)
    _refresh_ranges()
    if not _opening_live:
        _update_order_ui()
    var statistics: Dictionary = model.get_meta("render_stats")
    var units: Dictionary = statistics["units"]
    stats_label.text = ("%d × %d · %d sectores · %d unidades visibles (%d modelos 3D)"
        % [_dims.x,_dims.y,int(statistics["chunks"]),
            int(units["visible"]),int(units.get("native_models",0))])
    if int(units.get("fallback_markers",0))>0:
        stats_label.text += " · %d modelos de unidad no disponibles" % int(units["fallback_markers"])
    if int(statistics.get("missing_site_models",0))>0:
        stats_label.text += " · %d edificios sin modelo" % int(statistics["missing_site_models"])
    stats_label.text += " · bioma %s · %d laderas, %d bosques · %d mallas extra" % [
        Biomes.label_for(visual_biome),
        int(statistics.get("mountain_ridges",0)),
        int(statistics.get("trees",0)),
        int(statistics.get("biome_extra_batches",0))]
    show()
    move_to_front()
    preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    if _engineer_index_enabled:
        _engineer_index.attach(_scene)
    # So that no new kind of unit or camp makes anyone wait when it turns up.
    Terrain.Shelf.ask(Terrain.Shelf.KINDS+Terrain.Shelf.CAMPS.filter(func(camp): return camp.ends_with("_0")))
    return true

func open_from_board(board: Control, show_ranges: bool = true, refresh_controls: bool = true) -> bool:
    if not is_instance_valid(board):
        return false
    # Resolve 2D orders in their originating view; they have no 3D quote.
    var pending: Variant = board.get("pending_order")
    if pending is Dictionary and not pending.is_empty():
        return false
    var state: Variant = board.get("state")
    if not state is Dictionary:
        return false
    var viewer: int = 0 if bool(board.get("ai_enabled")) else int(state.get("faction",0))
    var high_quality: bool = _prefer_high_quality and not bool(board.get("battery_saver"))
    if _headings_board != board.get_instance_id():
        _headings_board = board.get_instance_id()
        _public_motion.clear_headings()
    var fresh_view := _live_board != board
    _opening_live = true
    var opened: bool = open_from_state(state,str(board.get("selected_id")),viewer,show_ranges,high_quality,true,_live_board==board)
    _opening_live = false
    if not opened:
        return false
    _live_board = board
    if board.get("told_turns") != null:
        _told_turns = board.told_turns
    if not fresh_view and int(state.get("winner",-1)) != -1 and _ends_in_sight():
        _look = LAST_LOOK
    _sync_board_occlusion()
    if _camera_bookmark.get("board_id") == board.get_instance_id() and _camera_bookmark.get("dims") == _dims:
        _look_at = _camera_bookmark.focus
        _yaw = _camera_bookmark.yaw
        _auto_fit = _camera_bookmark.fit
        if not _auto_fit:
            _camera_size = _camera_bookmark.zoom
        _refresh_camera()
    elif fresh_view:
        var frame := deployment_frame(state,viewer,_dims,holder.size)
        if not frame.is_empty():
            _auto_fit = false
            _look_at = frame.focus
            _camera_size = frame.zoom
            _refresh_camera()
    # The bookmark is used once. The headings are NOT: this runs on every
    # rebuild, and clearing them here turned all units back to their
    # deployment facing from the second order on (Edwin, 20/21-dic).
    _camera_bookmark.clear()
    if board.has_method("set_sfx_3d_owner"):
        board.call("set_sfx_3d_owner",self)
    CorvetteReceipts.ensure(_scene,Terrain.CELL)
    FrigateReceipts.ensure(_scene,Terrain.CELL)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_a08_ai_attack):
        board.connect("tactical_action_committed",_record_a08_ai_attack)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_m07_ai_attack):
        board.connect("tactical_action_committed",_record_m07_ai_attack)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_m03_ai_action):
        board.connect("tactical_action_committed",_record_m03_ai_action)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_m08_ai_action):
        board.connect("tactical_action_committed",_record_m08_ai_action)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_m04_ai_action):
        board.connect("tactical_action_committed",_record_m04_ai_action)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_a06_ai_action):
        board.connect("tactical_action_committed",_record_a06_ai_action)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_m02_ai_action):
        board.connect("tactical_action_committed",_record_m02_ai_action)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_m06_ai_action):
        board.connect("tactical_action_committed",_record_m06_ai_action)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_a04_ai_action):
        board.connect("tactical_action_committed",_record_a04_ai_action)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_record_a03_ai_action):
        board.connect("tactical_action_committed",_record_a03_ai_action)
    if board.has_signal("tactical_action_committed") and not board.is_connected("tactical_action_committed",_on_camp_board_action):
        board.connect("tactical_action_committed",_on_camp_board_action)
    _live_sync_key = null
    # Fullscreen map-first mode is exclusive to a live game, never to a
    # detached 3D studio preview (where execution must remain impossible).
    _set_immersive_mode(true)
    _sync_viewport_size()
    immersive_hud.call("attach_board",board)
    var radar_frame: PanelContainer = immersive_hud.get("radar_panel") as PanelContainer
    var radar_view: Control = immersive_hud.get("radar") as Control
    radar_frame.mouse_filter = Control.MOUSE_FILTER_STOP
    radar_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
    radar_frame.tooltip_text = (
        "Radar táctico 3D con niebla protegida; arrastra en el mapa para mover cámara.")
    _sync_3d_radar_footprint()
    if is_instance_valid(_climate):
        _climate.advance(0.0,bool(board.get("battery_saver")),
            GraphicsPrefs.enabled("shadows"),GraphicsPrefs.enabled("weather_effects"))
    # A rebuild will restore the inspection and camera before refreshing
    # order controls against the replacement snapshot.
    if refresh_controls:
        _update_order_ui()
    if ViewMode.full_screen() != _map_only:
        set_map_only(ViewMode.full_screen())
    return true

func _current_state() -> Dictionary:
    if _live_board != null:
        var live: Variant = _live_board.get("state")
        if live is Dictionary:
            return live
    return _state_snapshot

func _update_order_ui() -> void:
    if _order_note == null:
        return
    var external_pending: bool = _has_external_pending_order()
    var active: bool = Orders.can_control(_live_board) and not external_pending
    var pending: bool = active and Orders.owns_preview(_live_board,_order_quote)
    if (pending or external_pending) and building_info_panel != null:
        building_info_panel.hide() # Any pending order takes priority.
    if (pending or external_pending) and unit_detail_panel != null:
        unit_detail_panel.hide()
    _cancel_order_button.visible = pending
    _confirm_order_button.visible = pending
    _move_here_button.hide()
    _choose_unit_button.hide()
    var choices:Dictionary=Orders.attack_choices(_live_board,_order_quote) if pending else {}
    _choose_enemy_button.visible=not choices.is_empty()
    _choose_enemy_button.disabled=choices.is_empty()
    _sync_immersive_hud(choices)
    var camp_button: Button=immersive_hud.get("camp_action_button") as Button
    if camp_button!=null:
        camp_button.hide()
        if active and _selected_cell.x>=0 and str(_order_quote.get("order",{}).get("kind","")) not in ["deploy_camp","attack_camp"]:
            var camp_intent: Dictionary=CampHints.camp_intent(_current_state(),str(_live_board.get("selected_id")),_selected_cell)
            if not camp_intent.is_empty():
                camp_button.text="CAMPAMENTO\n%d créditos" % int(camp_intent["details"]["cost"]) if camp_intent["kind"]=="deploy_camp" else "ATQ. CAMP."
                camp_button.tooltip_text="Construir campamento "+str(camp_intent["target_id"]) if camp_intent["kind"]=="deploy_camp" else "Atacar la estructura, no a su ocupante"
                camp_button.show()
    if not active:
        _order_note.text = "Orden pendiente en otra pantalla." if external_pending else "Solo inspección: no es tu turno o la partida ha terminado."
        return
    if _legacy_footer.visible and _selected_cell.x >= 0:
        _choose_unit_button.visible = not Orders.visible_friends(
            _current_state(),_selected_cell).is_empty()
    if pending:
        _order_note.text = str(_order_quote.get("message","Orden pendiente de confirmación."))
        var kind: String = str(_order_quote.get("order",{}).get("kind",""))
        _confirm_order_button.text = "CONFIRMAR CAMPAMENTO" if kind in ["deploy_camp","attack_camp"] else ("CONFIRMAR ATAQUE" if kind=="attack" else "CONFIRMAR MOVIMIENTO")
        return
    _order_note.text = "Selecciona aliada → destino azul o enemigo rojo. Solo CONFIRMAR ejecuta."
    if _legacy_footer.visible and _selected_cell.x >= 0:
        var current: String = str(_live_board.get("selected_id"))
        var possible: Dictionary = Orders.legal_intent(_current_state(),current,_selected_cell)
        _move_here_button.visible = possible.get("kind","") == "move"

func _drop_3d_quote() -> void:
    if _live_board != null and not _order_quote.is_empty():
        Orders.cancel_preview(_live_board,_order_quote)
    _order_quote.clear()
    _tint_prepared_cursor()

func _tint_prepared_cursor() -> void:
    if _cursor == null or not is_instance_valid(_cursor):
        return
    var kind: String = str(_order_quote.get("order",{}).get("kind",""))
    var color: Color = Color("#E9C96B")
    if kind == "move":
        color = Color("#5BD8FF")
    elif kind in ["attack","attack_camp"]:
        color = Color("#F76A60")
    elif kind=="deploy_camp":
        color=Color("#83D5A0")
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _cursor.material_override = material

# Consume native Back only for this visible live view's exact order ticket.
# Navigation must not close the 3D view or release its SFX lease on cancel.
func cancel_owned_order_for_system_back() -> bool:
    if not is_visible_in_tree() or not Orders.owns_preview(_live_board,_order_quote):
        return false
    _cancel_3d_order()
    return true

func _cancel_3d_order() -> void:
    _drop_3d_quote()
    _update_order_ui()

func _select_3d_unit(unit_id: String) -> bool:
    if _has_external_pending_order():
        return false
    _drop_3d_quote()
    if not Orders.select(_live_board,unit_id):
        return false
    _selected_hint_unit_id = unit_id
    _refresh_ranges()
    _update_order_ui()
    return true

func _preview_3d_intent(intent: Dictionary) -> bool:
    if _live_board == null or intent.is_empty() or _has_external_pending_order():
        return false
    _drop_3d_quote()
    _order_quote = Orders.request_preview(_live_board,intent)
    _tint_prepared_cursor()
    _update_order_ui()
    return not _order_quote.is_empty()

func _request_camp_3d() -> void:
    if not Orders.can_control(_live_board) or _selected_cell.x<0:
        return
    var intent: Dictionary=CampHints.camp_intent(_current_state(),str(_live_board.get("selected_id")),_selected_cell)
    if not intent.is_empty():
        _preview_3d_intent(intent)

# A button press changes only a preview. The map/camera/scene and
# authority stay untouched until a separate confirm or deliberate tap.
func _cycle_3d_attack_target()->void:
    var next:Dictionary=Orders.cycle_attack_preview(_live_board,_order_quote)
    if not next.is_empty():
        _order_quote=next
        _tint_prepared_cursor()
    _update_order_ui()

func _choose_unit_here() -> void:
    if not Orders.can_control(_live_board) or _selected_cell.x < 0:
        return
    var chosen: String = Orders.next_friendly(_current_state(),
        _selected_cell,str(_live_board.get("selected_id")))
    if not chosen.is_empty():
        _select_3d_unit(chosen)

func _request_move_here() -> void:
    if not Orders.can_control(_live_board) or _selected_cell.x < 0:
        return
    var current: String = str(_live_board.get("selected_id"))
    var intent: Dictionary = Orders.legal_intent(_current_state(),current,_selected_cell)
    if intent.get("kind","") == "move":
        _preview_3d_intent(intent)

func tap_battle_cell(cell: Vector2i) -> bool:
    # Inspections are safe in detached mode. Live taps can ONLY preview.
    if not _cells.has(cell):
        return false
    if _live_board == null:
        return inspect_cell(cell)
    if _has_external_pending_order():
        # Retire only our obsolete local quote. Preserve the exact external
        # dictionary/ticket and refuse even a different selection or target.
        if not _order_quote.is_empty():
            _drop_3d_quote()
        _update_order_ui()
        return false
    if _skip_told() or bool(_live_board.get("_ai_running")):
        return false
    if _current_state() != _state_snapshot:
        _drop_3d_quote()
        _refresh_from_board()
        return false
    if _live_board.has_method("land_at") and Orders.can_control(_live_board) and bool(_live_board.call("land_at",cell)):
        _after_transport()
        return true
    var selected_before: String = str(_live_board.get("selected_id"))
    var intent: Dictionary = Orders.legal_intent(_current_state(),selected_before,cell)
    var friends: Array[Dictionary] = Orders.visible_friends(_current_state(),cell)
    # Repeated tap on the SAME still-legal target explicitly authorizes the
    # existing confirmation pipeline. First tap remains a read-only preview.
    # A different cell only prepares a NEW preview, never auto-commits.
    var queued: Dictionary = _order_quote.get("order",{})
    # Matching values do not authorize a replacement preview. Reject
    # the repeated tap without adopting it or rebuilding the visual scene.
    if queued.get("kind") in ["attack","move"] and queued.get("cell")==cell and queued.get("unit_id")==selected_before and not Orders.owns_preview(_live_board,_order_quote):
        _drop_3d_quote()
        _update_order_ui()
        return false
    # A chosen alternative may differ from the legacy cell default.
    # Confirm only that staged ID, or reject it if the preview is stale.
    if queued.get("kind")=="attack" and queued.get("cell")==cell and queued.get("unit_id")==selected_before:
        if _live_board.get("pending_order")!=queued or _current_state()!=_order_quote.get("state"):
            _drop_3d_quote()
            _update_order_ui()
            return false
        var exact:Dictionary=Orders.legal_intent(_current_state(),selected_before,cell,str(queued.get("target_id","")))
        if exact.is_empty():
            _drop_3d_quote()
            _update_order_ui()
            return false
        _confirm_3d_order()
        return true
    if not queued.is_empty() and not intent.is_empty() and \
            queued.get("cell") == cell and \
            str(queued.get("unit_id","")) == selected_before and \
            str(queued.get("kind","")) == str(intent.get("kind","")) and \
            str(queued.get("target_id","")) == str(intent.get("target_id","")):
        _confirm_3d_order()
        return true
    # Do not recenter the camera for a live touch. Moving the target under
    # the finger after the first preview makes the second on-map touch land
    # on a DIFFERENT tile; panning/centering remains an explicit gesture.
    # A tap on a visible enemy that is not a legal target shows its card.
    var enemy_id: String = _visible_enemy_at(cell) if friends.is_empty() and intent.is_empty() else ""
    _site_card_tap = friends.is_empty() and intent.is_empty() and enemy_id.is_empty()
    inspect_cell(cell,false)
    _site_card_tap = false
    _show_enemy_card(enemy_id)
    if not Orders.can_control(_live_board):
        _update_order_ui()
        return true
    # A legal target may share a coordinate with a friendly from another
    # layer; use the exact engine target ID, not the first sprite in a cell.
    if intent.get("kind","") == "attack":
        _selected_hint_unit_id = selected_before
        _refresh_ranges()
        var staged: bool = _preview_3d_intent(intent)
        if staged:
            _show_enemy_card(str(intent.get("target_id","")),true)
        return staged
    if intent.get("kind","") == "move":
        _selected_hint_unit_id = selected_before
        _refresh_ranges()
        return _preview_3d_intent(intent)
    if not friends.is_empty():
        var chosen: String = friends[0]["id"] if friends.size() == 1 else Orders.next_friendly(_current_state(),cell,selected_before)
        return _select_3d_unit(chosen)
    _drop_3d_quote()
    _update_order_ui()
    return true

# Preserve only real, already-visible models of the two participants
# explicitly defeated by a confirmed attack. The old scene will be freed.
# Reparenting preserves geometry and faction finish; no battle state is edited.
func _take_defeated_patrols(order: Dictionary, before: Node3D, after: Dictionary) -> Array[Node3D]:
    var wrecks: Array[Node3D]=[]
    if not is_instance_valid(before) or str(order.get("kind",""))!="attack":
        return wrecks
    for id in [str(order.get("unit_id","")),str(order.get("target_id",""))]:
        if id.is_empty():
            continue
        var old: Node3D=before.find_child("Unidad3D_"+id,false,false) as Node3D
        if old==null or not old.has_meta("patrol_art_revision"):
            continue
        for unit in after.get("units",[]):
            if not unit is Dictionary or str(unit.get("id",""))!=id:
                continue
            if str(unit.get("role",""))=="patrol" and int(unit.get("hp",1))<=0 and unit.get("pos") == old.get_meta("cell",null):
                var prior_actions: Node=before.get_node_or_null("M01_AccionesBatalla")
                if prior_actions!=null:
                    prior_actions.call("stop")
                before.remove_child(old)
                wrecks.append(old)
            break
    return wrecks

func _show_defeated_patrols(wrecks: Array[Node3D]) -> void:
    if wrecks.is_empty():
        return
    var actions: Node=null
    if is_instance_valid(_scene) and _live_board!=null:
        actions=_scene.get_node_or_null("M01_AccionesBatalla")
        if actions==null:
            # If the last visible patrol was defeated, retain only this
            # bounded visual controller (not a living unit).
            actions=PatrolActions.new()
            actions.name="M01_AccionesBatalla"
            _scene.add_child(actions)
    for wreck in wrecks:
        if not is_instance_valid(wreck):
            continue
        var id: String=str(wreck.name).trim_prefix("Unidad3D_")
        if actions==null or not bool(actions.call("play_wreck",wreck)):
            wreck.free()
        else:
            _claim_wreck_audio(actions,wreck,id,"patrol")

func _resume_patrol_wrecks(carried: Array[Dictionary]) -> void:
    if carried.is_empty():
        return
    var actions: Node=null
    if is_instance_valid(_scene) and _live_board!=null:
        actions=_scene.get_node_or_null("M01_AccionesBatalla")
        if actions==null:
            actions=PatrolActions.new()
            actions.name="M01_AccionesBatalla"
            _scene.add_child(actions)
    for entry in carried:
        var reference: Variant=entry.get("model")
        if not is_instance_valid(reference):
            if entry.has("sfx_wreck"):
                entry["sfx_wreck"].cancel()
            continue
        var wreck: Node3D=reference as Node3D
        if wreck!=null and (actions==null or not bool(actions.call("resume_wreck",entry))):
            if entry.has("sfx_wreck"):
                entry["sfx_wreck"].cancel()
            wreck.free()

# Extract only participant losses from the authoritative before/after
# snapshots, intersected with models already visible before confirmation.
func _confirmed_patrol_hits(order: Dictionary, before: Node3D, prior: Dictionary, after: Dictionary) -> Array[Dictionary]:
    var hits: Array[Dictionary]=[]
    if not is_instance_valid(before) or str(order.get("kind",""))!="attack":
        return hits
    for id in [str(order.get("unit_id","")),str(order.get("target_id",""))]:
        if id.is_empty():
            continue
        var old: Node3D=before.find_child("Unidad3D_"+id,false,false) as Node3D
        if old==null or not old.has_meta("patrol_art_revision"):
            continue
        var hp_before: int=-1
        for unit in prior.get("units",[]):
            if unit is Dictionary and str(unit.get("id",""))==id:
                hp_before=int(unit.get("hp",-1))
                break
        for unit in after.get("units",[]):
            if not unit is Dictionary or str(unit.get("id",""))!=id:
                continue
            var hp_after: int=int(unit.get("hp",-1))
            if hp_after>0 and hp_after<hp_before and str(unit.get("role",""))=="patrol":
                # A surviving defender reacts after the initial shot.
                # The acting unit's counter-hit waits behind its own pose.
                hits.append({"id":id,"delay":0.0 if id==str(order.get("unit_id","")) else 0.16})
            break
    return hits

# M07 effects are a read-only projection of confirmed orders. Capture only
# models already visible in the old scene; never synthesize private actors.
func _capture_m07_order(order: Dictionary, prior: Dictionary) -> Dictionary:
    var captured: Dictionary={"move":{},"participants":{}}
    if not is_instance_valid(_scene):
        return captured
    var actions:=_scene.get_node_or_null("M07_AccionesBatalla") as Terrain.LandingActions
    if actions==null:
        return captured
    var kind: String=str(order.get("kind",""))
    if kind not in ["move","attack"]:
        return captured
    var actor: String=str(order.get("unit_id",""))
    var target: String=str(order.get("target_id",""))
    for unit in prior.get("units",[]):
        if not unit is Dictionary or str(unit.get("role",""))!="landing_ship" or int(unit.get("hp",0))<=0:
            continue
        var id: String=str(unit.get("id",""))
        if id.is_empty() or (kind=="move" and id!=actor) or (kind=="attack" and id not in [actor,target]):
            continue
        var model: Node3D=actions._model_for(id)
        if model==null or unit.get("pos")!=model.get_meta("cell",null) or int(unit.get("faction",-1))!=int(model.get_meta("faction",-2)):
            continue
        var cell: Vector2i=unit["pos"]
        var faction: int=int(unit["faction"])
        if kind=="move":
            if faction!=_viewing_side or not order.get("cell") is Vector2i:
                continue
            var origin: Vector3=Terrain.world_at(cell)+Vector3(0,Terrain.height_at(_cells,cell)-0.04,0)
            captured["move"]={"id":id,"origin":cell,"target":order["cell"],"world":origin,"faction":faction}
        else:
            captured["participants"][id]={"hp":int(unit["hp"]),"cell":cell,"faction":faction}
    return captured

# Run only after Orders.confirm succeeds and before the old scene is freed.
func _collect_m07_results(captured: Dictionary, before: Node3D, after: Dictionary) -> Dictionary:
    var effects: Dictionary={"hits":[],"wrecks":[]}
    if not is_instance_valid(before):
        return effects
    var actions:=before.get_node_or_null("M07_AccionesBatalla") as Terrain.LandingActions
    if actions==null:
        return effects
    var participants: Dictionary=captured.get("participants",{})
    for unit in after.get("units",[]):
        if not unit is Dictionary or str(unit.get("role",""))!="landing_ship":
            continue
        var id: String=str(unit.get("id",""))
        if not participants.has(id):
            continue
        var record: Dictionary=participants[id]
        if unit.get("pos")!=record["cell"] or int(unit.get("faction",-1))!=int(record["faction"]):
            continue
        var hp: int=int(unit.get("hp",-1))
        var loss: int=int(record["hp"])-hp
        if hp==0 and loss>0:
            var wreck: Dictionary=actions.take_defeated(id,after)
            if not wreck.is_empty():
                effects["wrecks"].append(wreck)
        elif hp>0 and loss>0:
            # Cosmetic intensity only; not a new weapon classification.
            effects["hits"].append({"id":id,"kind":"explosive" if loss>=4 else "bullet"})
    # New confirmed defeats take priority over carried effects at the cap.
    effects["wrecks"].append_array(actions.take_wrecks_for_refresh())
    return effects

func _adopt_m07_wrecks(entries: Array) -> void:
    if entries.is_empty():
        return
    var actions: Terrain.LandingActions
    if is_instance_valid(_scene) and _live_board!=null:
        actions=Terrain.ensure_landing_actions(_scene)
    for entry in entries:
        var reference: Variant=entry.get("model")
        if not is_instance_valid(reference) or not reference is Node3D:
            continue
        var wreck: Node3D=reference as Node3D
        var adopted: bool=actions!=null and actions.adopt_wreck(entry)
        if not adopted:
            if wreck.get_parent()==null:
                wreck.free()
            continue
        if float(entry.get("elapsed",0.0))==0.0:
            _claim_wreck_audio(actions,wreck,str(entry.get("unit_id","")),"landing_ship")
        # The yellow ring is a cell-inspection cursor, not part of the ship.
        # Avoid suggesting a selectable actor at a newly defeated position.
        # An explicit subsequent inspect_cell() restores normal inspection.
        if entry.get("cell")==_selected_cell and is_instance_valid(_cursor):
            _cursor.hide()

func _play_m07_results(captured: Dictionary, effects: Dictionary) -> void:
    if not is_instance_valid(_scene) or _live_board==null:
        return
    var actions:=_scene.get_node_or_null("M07_AccionesBatalla") as Terrain.LandingActions
    if actions==null:
        return
    var move: Dictionary=captured.get("move",{})
    if not move.is_empty():
        for unit in _current_state().get("units",[]):
            if not unit is Dictionary or str(unit.get("id",""))!=str(move["id"]):
                continue
            if str(unit.get("role",""))=="landing_ship" and int(unit.get("hp",0))>0 and int(unit.get("faction",-1))==int(move["faction"]) and unit.get("pos")==move["target"]:
                var accepted: bool=false
                if bool(move.get("observed_ai",false)):
                    accepted=actions.play_observed_move(str(move["id"]),move["origin"],move["world"])
                else:
                    accepted=actions.play_move(str(move["id"]),move["origin"],move["world"])
                if accepted:
                    _claim_action_audio(actions,str(move["id"]),"move","landing_ship")
            break
    for hit in effects.get("hits",[]):
        if actions.play_hit(str(hit["id"]),str(hit["kind"])):
            _claim_target_audio(actions,str(hit["id"]),"landing_ship")

# Only confirmed public M02 participants are handed to this visual controller.
func _play_m02_effects(effects: Dictionary) -> void:
    var actions: Node=null
    # A refresh may have closed or switched the live board.
    if is_instance_valid(_scene) and is_instance_valid(_live_board) and is_same(effects.get("after"),_current_state()):
        actions=_scene.get_node_or_null("M02_AccionesBatalla")
        if actions==null and not effects.get("wrecks",[]).is_empty():
            actions=M02Actions.new()
            actions.name="M02_AccionesBatalla"
            _scene.add_child(actions)
    if actions!=null:
        for action in effects.get("actions",[]):
            if not bool(actions.call("play",action)):
                continue
            var id: String=str(action.get("id",""))
            var kind: String=str(action.get("kind",""))
            if kind=="impact":
                _claim_target_audio(actions,id,"missile_boat")
            elif bool(action.get("counter",false)):
                if _live_board.has_method("claim_native_counter_sfx"):
                    var counter_audio: Node=_live_board.call("claim_native_counter_sfx",self,id,"missile_boat") as Node
                    if is_instance_valid(counter_audio):
                        actions.call("bind_confirmed_sfx",id,kind,counter_audio,self)
            elif _live_board.has_method("claim_native_sfx"):
                var audio: Node=_live_board.call("claim_native_sfx",self,id,kind,"missile_boat") as Node
                if is_instance_valid(audio):
                    actions.call("bind_confirmed_sfx",id,kind,audio,self)
    for entry in effects.get("wrecks",[]):
        var actor: Variant=entry.get("actor")
        if not is_instance_valid(actor):
            continue
        if actions!=null and bool(actions.call("play_wreck",entry)):
            _claim_wreck_audio(actions,actor,str(entry.get("unit_id","")),"missile_boat")
        else:
            actor.free()

# Only confirmed public M06 participants are handed to this visual controller.
func _play_m06_effects(effects: Dictionary) -> void:
    var actions: Node=null
    # A refresh may have closed or switched the live board.
    if is_instance_valid(_scene) and is_instance_valid(_live_board) and is_same(effects.get("after"),_current_state()):
        actions=_scene.get_node_or_null("M06_AccionesBatalla")
        if actions==null and not effects.get("wrecks",[]).is_empty():
            actions=M06Actions.new()
            actions.name="M06_AccionesBatalla"
            _scene.add_child(actions)
    if actions!=null:
        for action in effects.get("actions",[]):
            if not bool(actions.call("play",action)):
                continue
            var id: String=str(action.get("id",""))
            var kind: String=str(action.get("kind",""))
            if kind=="impact":
                _claim_target_audio(actions,id,"submarine")
            elif bool(action.get("counter",false)):
                if _live_board.has_method("claim_native_counter_sfx"):
                    var counter_audio: Node=_live_board.call("claim_native_counter_sfx",self,id,"submarine") as Node
                    if is_instance_valid(counter_audio):
                        actions.call("bind_confirmed_sfx",id,kind,counter_audio,self)
            elif _live_board.has_method("claim_native_sfx"):
                var audio: Node=_live_board.call("claim_native_sfx",self,id,kind,"submarine") as Node
                if is_instance_valid(audio):
                    actions.call("bind_confirmed_sfx",id,kind,audio,self)
    for entry in effects.get("wrecks",[]):
        var actor: Variant=entry.get("actor")
        if not is_instance_valid(actor):
            continue
        if actions!=null and bool(actions.call("play_wreck",entry)):
            _claim_wreck_audio(actions,actor,str(entry.get("unit_id","")),"submarine")
        else:
            actor.free()

# Only confirmed public A04 participants are handed to this visual controller.
func _play_a04_effects(effects: Dictionary) -> void:
    var actions: Node=null
    # A refresh may have closed or switched the live board.
    if is_instance_valid(_scene) and is_instance_valid(_live_board) and is_same(effects.get("after"),_current_state()):
        actions=_scene.get_node_or_null("A04_AccionesBatalla")
        if actions==null and not effects.get("wrecks",[]).is_empty():
            actions=A04Actions.new()
            actions.name="A04_AccionesBatalla"
            _scene.add_child(actions)
    if actions!=null:
        for action in effects.get("actions",[]):
            if not bool(actions.call("play",action)):
                continue
            var id: String=str(action.get("id",""))
            var kind: String=str(action.get("kind",""))
            if kind=="impact":
                _claim_target_audio(actions,id,"ucav")
            elif bool(action.get("counter",false)):
                if _live_board.has_method("claim_native_counter_sfx"):
                    var counter_audio: Node=_live_board.call("claim_native_counter_sfx",self,id,"ucav") as Node
                    if is_instance_valid(counter_audio):
                        actions.call("bind_confirmed_sfx",id,kind,counter_audio,self)
            elif _live_board.has_method("claim_native_sfx"):
                var audio: Node=_live_board.call("claim_native_sfx",self,id,kind,"ucav") as Node
                if is_instance_valid(audio):
                    actions.call("bind_confirmed_sfx",id,kind,audio,self)
    for entry in effects.get("wrecks",[]):
        var actor: Variant=entry.get("actor")
        if not is_instance_valid(actor):
            continue
        if actions!=null and bool(actions.call("play_wreck",entry)):
            _claim_wreck_audio(actions,actor,str(entry.get("id","")),"ucav")
        else:
            actor.free()

func _play_a03_effects(effects: Dictionary) -> void:
    var actions: Node=null
    # A refresh may have closed or switched the live board.
    if is_instance_valid(_scene) and is_instance_valid(_live_board) and is_same(effects.get("after"),_current_state()):
        actions=_scene.get_node_or_null("A03_AccionesBatalla")
        if actions==null and not effects.get("wrecks",[]).is_empty():
            actions=A03Actions.new()
            actions.name="A03_AccionesBatalla"
            _scene.add_child(actions)
    if actions!=null:
        for action in effects.get("actions",[]):
            if not bool(actions.call("play",action)):
                continue
            var id:String=str(action.get("id",""))
            var kind:String=str(action.get("kind",""))
            if kind=="impact":
                _claim_target_audio(actions,id,"loitering")
            elif kind=="move" and _live_board.has_method("claim_native_sfx"):
                var audio:Node=_live_board.call("claim_native_sfx",self,id,kind,"loitering") as Node
                if is_instance_valid(audio):
                    actions.call("bind_confirmed_sfx",id,kind,audio,self)
    for entry in effects.get("wrecks",[]):
        var actor:Variant=entry.get("actor")
        if not is_instance_valid(actor):
            continue
        if actions!=null and bool(actions.call("play_wreck",entry)):
            _claim_wreck_audio(actions,actor,str(entry.get("id","")),"loitering")
        else:
            actor.free()

func _confirm_3d_order() -> void:
    if _live_board == null or _order_quote.is_empty():
        return
    # Reject an obsolete ticket before capturing visual receipts or
    # rebuilding the map. The other view's pending order stays untouched.
    if not Orders.owns_preview(_live_board,_order_quote):
        _drop_3d_quote()
        _update_order_ui()
        return
    # Capture a read-only VISUAL hint from the previously rendered state.
    # All legal checks, damage, fuel and the real turn happen in Orders.confirm.
    var visual: Dictionary={}
    var order: Dictionary=_order_quote.get("order",{})
    var command_id: String=str(order.get("unit_id",""))
    var m02_captured: Dictionary=M02Actions.capture(_scene,_order_quote.get("state",{}),order,_viewing_side)
    var m06_captured: Dictionary=M06Actions.capture(_scene,_order_quote.get("state",{}),order,_viewing_side)
    var a04_captured: Dictionary=A04Actions.capture(_scene,_order_quote.get("state",{}),order,_viewing_side)
    var a03_captured: Dictionary=A03Actions.capture(_scene,_order_quote.get("state",{}),order,_viewing_side)
    var m02_effects: Dictionary={"actions":[],"wrecks":[]}
    var m06_effects: Dictionary={"actions":[],"wrecks":[]}
    var a04_effects: Dictionary={"actions":[],"wrecks":[]}
    var a03_effects: Dictionary={"actions":[],"wrecks":[]}
    var m07_captured: Dictionary=_capture_m07_order(order,_order_quote.get("state",{}))
    var m03_captured:Dictionary=CorvetteReceipts.capture(_scene,_order_quote.get("state",{}),order,_viewing_side,Terrain.CELL)
    var m08_captured:Dictionary=SurfaceDroneReceipts.capture(_scene,_order_quote.get("state",{}),order,_viewing_side,Terrain.CELL)
    var m04_captured:Dictionary=FrigateReceipts.capture(_scene,_order_quote.get("state",{}),order,_viewing_side,Terrain.CELL)
    var a06_captured:Dictionary=TransportReceipts.capture(_scene,_order_quote.get("state",{}),order,_viewing_side,Terrain.CELL)
    var a07_pre_hp: Dictionary={}
    var a07_public_models: Dictionary={}
    var a08_pre_hp: Dictionary={}
    var a08_public_models: Dictionary={}
    if str(order.get("kind",""))=="attack" and _scene!=null:
        for unit in _state_snapshot.get("units",[]):
            if not unit is Dictionary or str(unit.get("role",""))!="bomber":
                continue
            var id: String=str(unit.get("id",""))
            if id.is_empty() or id not in [command_id,str(order.get("target_id",""))]:
                continue
            var public_model:=_scene.find_child("Unidad3D_"+id,false,false) as Node3D
            if public_model!=null and public_model.has_meta("a08_revision"):
                a08_pre_hp[id]=int(unit.get("hp",0))
                a08_public_models[id]={"model":public_model,"cell":unit.get("pos",Vector2i(-1,-1)),
                    "faction":unit.get("faction",-1)}
    if str(order.get("kind",""))=="attack" and _scene!=null:
        var target_id: String=str(order.get("target_id",""))
        for unit in _state_snapshot.get("units",[]):
            if not unit is Dictionary or str(unit.get("role",""))!="fighter":
                continue
            var id: String=str(unit.get("id",""))
            if id.is_empty() or not id in [command_id,target_id]:
                continue
            # Both snapshots must expose a real public aircraft. Never
            # reveal hidden damage, resurrect defeated actors or inspect
            # unrelated units from a private state snapshot.
            var public_model:=_scene.find_child("Unidad3D_"+id,false,false) as Node3D
            if public_model!=null and public_model.has_meta("fighter_art_revision"):
                a07_pre_hp[id]=int(unit.get("hp",0))
                a07_public_models[id]={"model":public_model,"cell":unit.get("pos",Vector2i(-1,-1))}
    var order_kind: String=str(order.get("kind",""))
    # The drivers of the launcher and of the anti-aircraft tank know nothing of
    # roads nor mountains: only the public route carries them (BattlePublicMotion3D).
    var driven: Array=["fighter","patrol","bomber"] if order_kind=="move" else ["mlrs","mobile_aa","fighter","patrol","bomber"]
    if order_kind in ["move","attack","attack_camp"]:
        for item in _state_snapshot.get("units",[]):
            if item is Dictionary and str(item.get("id",""))==command_id and (
                    str(item.get("role","")) in driven) and (
                    order_kind!="attack_camp" or str(item.get("role",""))=="bomber") and (
                    int(item.get("faction",-1))==_viewing_side) and (
                    int(item.get("hp",0))>0):
                var is_patrol: bool=str(item.get("role",""))=="patrol"
                var before_cell: Vector2i=item["pos"]
                var target_cell: Vector2i=order.get("cell",Vector2i.ZERO)
                var actor: Node3D=_scene.find_child("Unidad3D_"+command_id,false,false) as Node3D if _scene!=null else null
                if str(item.get("role","")) in ["fighter","bomber"]:
                    var marker: String="a08_revision" if str(item.get("role",""))=="bomber" else "fighter_art_revision"
                    if actor==null or not actor.has_meta(marker):
                        break
                # Its authoritative old cell and altitude, not a transient pose.
                var origin_world: Vector3=Terrain.spot(_cells,item["pos"],str(item["role"]))
                if actor!=null:
                    origin_world.y+=float(actor.get_meta("altitude",0.0))
                visual={
                    "patrol_translate":is_patrol and PatrolActions.can_interpolate(_cells,before_cell,target_cell),
                    "unit_id":command_id,
                    "role":str(item.get("role","")),
                    "kind":"attack" if order_kind=="attack_camp" else order_kind,
                    "before":item.get("pos",Vector2i.ZERO),
                    "from_world":origin_world,
                    "target":order.get("cell",Vector2i.ZERO),
                    "faction":_viewing_side}
                break
    var before_scene: Node3D=_scene
    # Listen only for this one confirmed player bomber attack. No duplicate
    # Session call and no change to the camp confirmation bridge.
    var payload_events:Array[Dictionary]=[]
    var payload_state_refs:Array=[]
    var payload_listener:Callable=func(event:Dictionary):
        payload_events.append(event.duplicate(true))
        var result:Variant=event.get("result")
        payload_state_refs.append(result.get("state") if result is Dictionary else null)
    var wants_payload:bool=order_kind=="attack" and visual.get("role")=="bomber" and _live_board.has_signal("tactical_action_committed")
    var payload_listening:bool=false
    if wants_payload:
        payload_listening=_live_board.connect("tactical_action_committed",payload_listener)==OK
    var m02_receipts:Array[Dictionary]=[]
    var m02_listener:Callable=func(event:Dictionary):
        m02_receipts.append(M02Actions.seal(m02_captured,event,_current_state()))
    var m02_listening:bool=false
    if not m02_captured.is_empty() and _live_board.has_signal("tactical_action_committed"):
        m02_listening=_live_board.connect("tactical_action_committed",m02_listener)==OK
    var m06_receipts:Array[Dictionary]=[]
    var m06_listener:Callable=func(event:Dictionary):
        m06_receipts.append(M06Actions.seal(m06_captured,event,_current_state()))
    var m06_listening:bool=false
    if not m06_captured.is_empty() and _live_board.has_signal("tactical_action_committed"):
        m06_listening=_live_board.connect("tactical_action_committed",m06_listener)==OK
    var a04_receipts:Array[Dictionary]=[]
    var a04_listener:Callable=func(event:Dictionary):
        a04_receipts.append(A04Actions.seal(a04_captured,event,_current_state()))
    var a04_listening:bool=false
    if not a04_captured.is_empty() and _live_board.has_signal("tactical_action_committed"):
        a04_listening=_live_board.connect("tactical_action_committed",a04_listener)==OK
    var a03_receipts:Array[Dictionary]=[]
    var a03_listener:Callable=func(event:Dictionary):
        a03_receipts.append(A03Actions.seal(a03_captured,event,_current_state()))
    var a03_listening:bool=false
    if not a03_captured.is_empty() and _live_board.has_signal("tactical_action_committed"):
        a03_listening=_live_board.connect("tactical_action_committed",a03_listener)==OK
    var m03_receipts:Array[Dictionary]=[]
    var m03_listener:Callable=func(event:Dictionary):
        m03_receipts.append(CorvetteReceipts.seal(m03_captured,event,_current_state()))
    var m03_listening:bool=false
    if not m03_captured.is_empty() and _live_board.has_signal("tactical_action_committed"):
        m03_listening=_live_board.connect("tactical_action_committed",m03_listener)==OK
    var m08_receipts:Array[Dictionary]=[]
    var m08_listener:Callable=func(event:Dictionary):
        m08_receipts.append(SurfaceDroneReceipts.seal(m08_captured,event,_current_state()))
    var m08_listening:bool=false
    if not m08_captured.is_empty() and _live_board.has_signal("tactical_action_committed"):
        m08_listening=_live_board.connect("tactical_action_committed",m08_listener)==OK
    var m04_receipts:Array[Dictionary]=[]
    var m04_listener:Callable=func(event:Dictionary):
        m04_receipts.append(FrigateReceipts.seal(m04_captured,event,_current_state()))
    var m04_listening:bool=false
    if not m04_captured.is_empty() and _live_board.has_signal("tactical_action_committed"):
        m04_listening=_live_board.connect("tactical_action_committed",m04_listener)==OK
    var a06_receipts:Array[Dictionary]=[]
    var a06_listener:Callable=func(event:Dictionary):
        a06_receipts.append(TransportReceipts.seal(a06_captured,event,_current_state()))
    var a06_listening:bool=false
    if not a06_captured.is_empty() and _live_board.has_signal("tactical_action_committed"):
        a06_listening=_live_board.connect("tactical_action_committed",a06_listener)==OK
    # Confirm exactly once; the camp bridge only captures public visual data.
    var confirmation:Dictionary=CampPlayback.confirm(_live_board,_order_quote,before_scene,_viewing_side)
    if a06_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",a06_listener):
        _live_board.disconnect("tactical_action_committed",a06_listener)
    if m02_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",m02_listener):
        _live_board.disconnect("tactical_action_committed",m02_listener)
    if m06_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",m06_listener):
        _live_board.disconnect("tactical_action_committed",m06_listener)
    if a04_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",a04_listener):
        _live_board.disconnect("tactical_action_committed",a04_listener)
    if a03_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",a03_listener):
        _live_board.disconnect("tactical_action_committed",a03_listener)
    if m03_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",m03_listener):
        _live_board.disconnect("tactical_action_committed",m03_listener)
    if m08_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",m08_listener):
        _live_board.disconnect("tactical_action_committed",m08_listener)
    if m04_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",m04_listener):
        _live_board.disconnect("tactical_action_committed",m04_listener)
    if payload_listening and is_instance_valid(_live_board) and _live_board.is_connected("tactical_action_committed",payload_listener):
        _live_board.disconnect("tactical_action_committed",payload_listener)
    var committed:bool=confirmation["committed"]
    var player_payload:Dictionary={}
    if committed and payload_listening and payload_state_refs.size()==1 and is_same(payload_state_refs[0],_current_state()):
        player_payload=A08Payload.capture_player(payload_events,order,_order_quote.get("state",{}),_current_state(),before_scene,_viewing_side)
    if not committed:
        # A rejected confirmation cannot leak a queued order into the 2D HUD.
        Orders.cancel_preview(_live_board,_order_quote)
    var wrecks: Array[Dictionary]=[]
    var patrol_wrecks: Array[Node3D]=[]
    var patrol_hits: Array[Dictionary]=[]
    var carried_patrol_wrecks: Array[Dictionary]=[]
    var a08_wrecks: Array[Dictionary]=[]
    var m07_effects: Dictionary={"hits":[],"wrecks":[]}
    var m03_effects:Dictionary={}
    var m08_effects:Dictionary={}
    var m04_effects:Dictionary={}
    var a06_effects:Dictionary={}
    # Existing A08 wrecks are transferred exactly once by the ordinary
    # refresh bridge; only newly confirmed defeats are appended here.
    if committed:
        a08_wrecks.append_array(_take_a08_confirmed_wrecks(a08_public_models,a08_pre_hp))
        wrecks=_take_a07_confirmed_wrecks(a07_public_models,a07_pre_hp)
        var after: Dictionary=_current_state()
        if m02_listening and m02_receipts.size()==1:
            m02_effects=M02Actions.consume(m02_receipts[0],after,before_scene)
        if m06_listening and m06_receipts.size()==1:
            m06_effects=M06Actions.consume(m06_receipts[0],after,before_scene)
        if a04_listening and a04_receipts.size()==1:
            a04_effects=A04Actions.consume(a04_receipts[0],after,before_scene)
        if a03_listening and a03_receipts.size()==1:
            a03_effects=A03Actions.consume(a03_receipts[0],after,before_scene)
        m07_effects=_collect_m07_results(m07_captured,before_scene,after)
        if m03_listening and m03_receipts.size()==1:
            m03_effects=CorvetteReceipts.collect(m03_receipts[0],before_scene,after,Terrain.CELL)
        if m08_listening and m08_receipts.size()==1:
            m08_effects=SurfaceDroneReceipts.collect(m08_receipts[0],before_scene,after,Terrain.CELL)
        if m04_listening and m04_receipts.size()==1:
            m04_effects=FrigateReceipts.collect(m04_receipts[0],before_scene,after,Terrain.CELL)
        if a06_listening and a06_receipts.size()==1:
            a06_effects=TransportReceipts.collect(a06_receipts[0],before_scene,after,Terrain.CELL)
        patrol_hits=_confirmed_patrol_hits(order,before_scene,_order_quote.get("state",{}),after)
        patrol_wrecks=_take_defeated_patrols(order,before_scene,after)
        if is_instance_valid(before_scene):
            var prior_patrol: PatrolActions=before_scene.get_node_or_null("M01_AccionesBatalla") as PatrolActions
            if prior_patrol!=null:
                carried_patrol_wrecks=prior_patrol.take_wrecks_for_refresh()
    _order_quote.clear()
    _refresh_from_board()
    # The number over the unit comes with the hit (BattleHitFeedback3D). Whoever
    # fell leaves no ring around an empty tile.
    if committed and order.get("kind") == "attack" and is_instance_valid(_cursor):
        var still_there := func(unit): return unit.get("pos") == _selected_cell and int(unit.get("hp",0)) > 0
        if not _current_state().get("units",[]).any(still_there):
            _cursor.hide()
    _adopt_a07_public_wrecks(wrecks)
    _adopt_a08_public_wrecks(a08_wrecks)
    _show_defeated_patrols(patrol_wrecks)
    _resume_patrol_wrecks(carried_patrol_wrecks)
    _adopt_m07_wrecks(m07_effects["wrecks"])
    _play_m03_effects(m03_effects)
    _play_m08_effects(m08_effects)
    _play_m04_effects(m04_effects)
    _play_a06_effects(a06_effects)
    _play_m02_effects(m02_effects)
    _play_m06_effects(m06_effects)
    _play_a04_effects(a04_effects)
    _play_a03_effects(a03_effects)
    if _live_board == null:
        return
    if committed:
        _order_note.text = str(_live_board.get("message"))
        _play_m07_results(m07_captured,m07_effects)
        CampPlayback.play(_live_board,_scene,_viewing_side,confirmation["playback"])
        # Playback is AFTER the authoritative engine commit and scene rebuild.
        # Failed orders and hidden units never animate; defeated aircraft
        # are no longer units, only the isolated, short-lived crash effect.
        if not visual.is_empty() and _scene!=null:
            var follow: Dictionary=_current_state()
            for item in follow.get("units",[]):
                if not item is Dictionary or str(item.get("id",""))!=str(
                        visual["unit_id"]) or int(item.get("hp",0))<=0:
                    continue
                if int(item.get("faction",-1))!=int(visual["faction"]):
                    break
                if str(visual["kind"])=="move" and (
                        item.get("pos")!=visual["target"]):
                    break
                var action_name: String = (
                    "G13V70_AccionesBatalla" if str(visual["role"])=="mobile_aa"
                    else "G11V29_AccionesBatalla")
                if str(visual["role"])=="fighter":
                    action_name="A07_AccionesBatalla"
                elif str(visual["role"])=="patrol":
                    action_name="M01_AccionesBatalla"
                elif str(visual["role"])=="bomber":
                    action_name="A08_AccionesBatalla"
                var actions: Node = _scene.find_child(action_name,true,false)
                if actions!=null:
                    var origin: Vector2i=visual["before"]
                    var target: Vector2i=visual["target"]
                    var start_at: Vector3=visual["from_world"]
                    if str(visual["role"])=="patrol":
                        var accepted: bool=bool(actions.call("play",str(visual["unit_id"]),
                            str(visual["kind"]),start_at,target-origin,bool(visual["patrol_translate"])))
                        if accepted:
                            _claim_action_audio(actions,str(visual["unit_id"]),str(visual["kind"]),"patrol")
                    elif str(visual["role"])=="bomber":
                        var played:bool=bool(actions.call("play",str(visual["unit_id"]),
                            str(visual["kind"]),start_at,target-origin))
                        if played and str(visual["kind"])=="move":
                            _claim_action_audio(actions,str(visual["unit_id"]),"move","bomber")
                        if played and not player_payload.is_empty():
                            var pulse: Node3D=A08Payload.start(_scene,player_payload["source"],player_payload["origin"],player_payload["target"],player_payload["domain"],1.10,player_payload["target_anchor"],_viewing_side,_viewing_side)
                            _claim_payload_audio(pulse,str(player_payload["source"]))
                    else:
                        var accepted: bool=bool(actions.call("play",str(visual["unit_id"]),
                            str(visual["kind"]),start_at,target-origin))
                        if accepted:
                            _claim_action_audio(actions,str(visual["unit_id"]),str(visual["kind"]),str(visual["role"]))
                break
        if _scene!=null and not patrol_hits.is_empty():
            var patrol_controller: Node=_scene.get_node_or_null("M01_AccionesBatalla")
            if patrol_controller!=null:
                for hit in patrol_hits:
                    if bool(patrol_controller.call("play_hit",str(hit["id"]),float(hit["delay"]))):
                        _claim_target_audio(patrol_controller,str(hit["id"]),"patrol")
        if not a08_pre_hp.is_empty() and _scene!=null:
            var bomber_actions: Node=_scene.get_node_or_null("A08_AccionesBatalla")
            if bomber_actions!=null:
                for unit in _current_state().get("units",[]):
                    if not unit is Dictionary:
                        continue
                    var id: String=str(unit.get("id",""))
                    var hp: int=int(unit.get("hp",0))
                    if a08_pre_hp.has(id) and hp>0 and hp<int(a08_pre_hp[id]):
                        if bool(bomber_actions.call("queue_impact",id,0.22)):
                            _claim_target_audio(bomber_actions,id,"bomber")
        if not a07_pre_hp.is_empty() and _scene!=null:
            var fighter_actions: Node=_scene.get_node_or_null("A07_AccionesBatalla")
            if fighter_actions!=null:
                for unit in _current_state().get("units",[]):
                    if not unit is Dictionary:
                        continue
                    var id: String=str(unit.get("id",""))
                    if not a07_pre_hp.has(id):
                        continue
                    var hp: int=int(unit.get("hp",0))
                    var loss: int=int(a07_pre_hp[id])-hp
                    if hp>0 and loss>0:
                        # The controller checks the rebuilt public model.
                        # A severity threshold controls visual intensity ONLY.
                        if bool(fighter_actions.call("queue_impact",id,loss>=4,0.25)):
                            _claim_target_audio(fighter_actions,id,"fighter")
    else:
        _order_note.text = "Orden no ejecutada: el estado cambió o dejó de ser válida."

# Detach the actual old public model only AFTER the engine confirms HP=0.
# A stale, rejected or non-public actor is never moved or manufactured.
func _take_a07_confirmed_wrecks(public_models: Dictionary,pre_hp: Dictionary) -> Array[Dictionary]:
    var wrecks: Array[Dictionary]=[]
    if _scene==null:
        return wrecks
    for unit in _current_state().get("units",[]):
        if not unit is Dictionary:
            continue
        var id: String=str(unit.get("id",""))
        if not public_models.has(id) or int(pre_hp.get(id,0))<=0 or int(unit.get("hp",0))>0:
            continue
        var record: Dictionary=public_models[id]
        var aircraft: Node3D=record["model"]
        var cell: Vector2i=record["cell"]
        if not is_instance_valid(aircraft) or aircraft.get_parent()!=_scene or not _cells.has(cell):
            continue
        # A rebuild is synchronous. The old action driver is about to be
        # freed, but its exact already-public aircraft becomes the FX mesh.
        var origin: Vector3=Terrain.spot(_cells,cell,"fighter")+Vector3.UP*2.45
        _scene.remove_child(aircraft)
        wrecks.append({"model":aircraft,"cell":cell,"origin":origin,"unit_id":id})
    return wrecks

func _adopt_a07_public_wrecks(wrecks: Array[Dictionary]) -> void:
    var driver: Node3D=null
    for record in wrecks:
        var aircraft: Node3D=record["model"]
        if not is_instance_valid(aircraft):
            continue
        var cell: Vector2i=record["cell"]
        # The new public snapshot must also show the cell; no crash leaks
        # information through fog or a failed scene rebuild.
        if _scene==null or _live_board==null or not _cells.has(cell) or not bool(_cells[cell].get("visible",false)):
            aircraft.free()
            continue
        if driver==null:
            driver=Terrain.FighterWrecks.new()
            driver.name="A07_CrashEffects"
            _scene.add_child(driver)
        var ground_y: float=Terrain.model_surface_y(_cells,cell)+0.23
        if not bool(driver.call("adopt",aircraft,record["origin"],ground_y,0.25)):
            aircraft.free()
        else:
            _claim_wreck_audio(driver,aircraft,str(record.get("unit_id","")),"fighter")
    if driver!=null and int(driver.call("count"))==0:
        driver.queue_free()

# A08 uses the same strict public-before/public-after rule as A07. A wreck
# never replaces or recreates an authoritative unit, even across refreshes.
func _take_a08_confirmed_wrecks(public_models: Dictionary,pre_hp: Dictionary) -> Array[Dictionary]:
    var wrecks: Array[Dictionary]=[]
    if _scene==null:
        return wrecks
    for unit in _current_state().get("units",[]):
        if not unit is Dictionary:
            continue
        var id: String=str(unit.get("id",""))
        if not public_models.has(id) or int(pre_hp.get(id,0))<=0 or int(unit.get("hp",0))>0:
            continue
        var record: Dictionary=public_models[id]
        var aircraft: Node3D=record["model"]
        var cell: Vector2i=record["cell"]
        if not is_instance_valid(aircraft) or aircraft.get_parent()!=_scene or not _cells.has(cell):
            continue
        var origin: Vector3=Terrain.spot(_cells,cell,"bomber")+Vector3.UP*2.45
        _scene.remove_child(aircraft)
        wrecks.append({"model":aircraft,"cell":cell,"origin":origin,"elapsed":0.0,
            "unit_id":id,"faction":record.get("faction",-1),"viewer":_viewing_side})
    return wrecks

func _carry_a08_refresh_wrecks(current:Dictionary) -> Array[Dictionary]:
    var carried:Array[Dictionary]=[]
    if not is_instance_valid(_scene) or not is_instance_valid(_live_board):
        return carried
    var driver:=_scene.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
    if driver==null:
        return carried
    var viewer:int=0 if bool(_live_board.get("ai_enabled")) else int(current.get("faction",-1))
    for record in driver.take_for_refresh():
        if A08Continuity.can_carry(record,_state_snapshot,current,_viewing_side,viewer):
            carried.append(record)
        else:
            if record.has("sfx_wreck"):
                record["sfx_wreck"].cancel()
            var actor:=record.get("model") as Node3D
            if is_instance_valid(actor) and actor.get_parent()==null:
                actor.free()
    return carried

func _adopt_a08_public_wrecks(wrecks: Array[Dictionary]) -> void:
    if wrecks.is_empty():
        return
    # A normal refresh may already have restored an earlier effect before
    # a newly confirmed defeat is appended. Reuse the one controller.
    var driver:Terrain.BomberWrecks
    if is_instance_valid(_scene):
        driver=_scene.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
    for record in wrecks:
        var aircraft:=record.get("model") as Node3D
        if not is_instance_valid(aircraft) or aircraft.get_parent()!=null:
            if record.has("sfx_wreck"):
                record["sfx_wreck"].cancel()
            continue
        var cell:Vector2i=record.get("cell",Vector2i(-1,-1))
        var first_adoption:bool=not bool(record.get("a08_adopted_once",false))
        # Validate the public, authoritative defeated record even for the
        # first adoption. This marker is only in the detached visual receipt.
        record["a08_adopted_once"]=true
        if not is_instance_valid(_scene) or not is_instance_valid(_live_board) or not _cells.has(cell) or not bool(_cells[cell].get("visible",false)) or not A08Continuity.can_carry(record,_state_snapshot,_current_state(),_viewing_side,_viewing_side):
            if record.has("sfx_wreck"):
                record["sfx_wreck"].cancel()
            aircraft.free()
            continue
        if driver==null:
            driver=Terrain.BomberWrecks.new()
            driver.name="A08_CrashEffects"
            _scene.add_child(driver)
        if not driver.adopt(record,Terrain.model_surface_y(_cells,cell)+0.23):
            if record.has("sfx_wreck"):
                record["sfx_wreck"].cancel()
            aircraft.free()
            continue
        if first_adoption:
            _claim_wreck_audio(driver,aircraft,str(record.get("unit_id","")),"bomber")
        if first_adoption and cell==_selected_cell and is_instance_valid(_cursor):
            _cursor.hide()
    if driver!=null and driver.count()==0:
        driver.queue_free()

# A normal same-board rebuild (including a stale order or automatic
# presentation refresh) must not cut off an already confirmed public sink.
# Require a retained defeated record in BOTH snapshots; a revived actor,
# moved record or changed viewer cannot inherit the visual. Explicit new
# match openings use open_from_board(), not this same-board refresh path.
func _carry_m07_refresh_wrecks(current: Dictionary) -> Array[Dictionary]:
    var carried: Array[Dictionary]=[]
    if not is_instance_valid(_scene):
        return carried
    var actions:=_scene.get_node_or_null("M07_AccionesBatalla") as Terrain.LandingActions
    if actions==null or actions.wreck_count()==0:
        return carried
    var same_map: bool=current.get("terrain")==_state_snapshot.get("terrain")
    for entry in actions.take_wrecks_for_refresh():
        var id: String=str(entry.get("unit_id",""))
        var cell: Variant=entry.get("cell")
        var sides: Array[int]=[]
        if same_map:
            for snapshot in [_state_snapshot,current]:
                var matches: int=0
                var side: int=-1
                for unit in snapshot.get("units",[]):
                    if not unit is Dictionary or str(unit.get("id",""))!=id:
                        continue
                    matches+=1
                    if str(unit.get("role",""))=="landing_ship" and unit.get("hp") is int and unit["hp"]==0 and unit.get("pos")==cell:
                        side=int(unit.get("faction",-1))
                if matches==1 and side in [0,1]:
                    sides.append(side)
        if sides.size()==2 and sides[0]==sides[1]:
            carried.append(entry)
        else:
            var wreck: Node3D=entry.get("model") as Node3D
            if is_instance_valid(wreck) and wreck.get_parent()==null:
                wreck.free()
    return carried

func _resume_m02_wrecks(entries: Array[Dictionary]) -> void:
    if entries.is_empty():
        return
    var actions: Node=null
    if is_instance_valid(_scene) and is_instance_valid(_live_board):
        actions=_scene.get_node_or_null("M02_AccionesBatalla")
        if actions==null:
            actions=M02Actions.new()
            actions.name="M02_AccionesBatalla"
            _scene.add_child(actions)
    for entry in entries:
        var actor: Variant=entry.get("actor")
        if not is_instance_valid(actor) or actions==null or not bool(actions.call("resume_wreck",entry)):
            if entry.has("sfx"):
                entry["sfx"].cancel()
            if is_instance_valid(actor):
                actor.free()

func _resume_m06_wrecks(entries: Array[Dictionary]) -> void:
    if entries.is_empty():
        return
    var actions: Node=null
    if is_instance_valid(_scene) and is_instance_valid(_live_board):
        actions=_scene.get_node_or_null("M06_AccionesBatalla")
        if actions==null:
            actions=M06Actions.new()
            actions.name="M06_AccionesBatalla"
            _scene.add_child(actions)
    for entry in entries:
        var actor: Variant=entry.get("actor")
        if not is_instance_valid(actor) or actions==null or not bool(actions.call("resume_wreck",entry)):
            if entry.has("sfx"):
                entry["sfx"].cancel()
            if is_instance_valid(actor):
                actor.free()

func _resume_a04_wrecks(entries: Array[Dictionary]) -> void:
    if entries.is_empty():
        return
    var actions: Node=null
    if is_instance_valid(_scene) and is_instance_valid(_live_board):
        actions=_scene.get_node_or_null("A04_AccionesBatalla")
        if actions==null:
            actions=A04Actions.new()
            actions.name="A04_AccionesBatalla"
            _scene.add_child(actions)
    for entry in entries:
        var actor: Variant=entry.get("actor")
        if not is_instance_valid(actor) or actions==null or not bool(actions.call("resume_wreck",entry)):
            if entry.has("sfx"):
                entry["sfx"].cancel()
            if is_instance_valid(actor):
                actor.free()

func _resume_a03_wrecks(entries: Array[Dictionary]) -> void:
    if entries.is_empty():
        return
    var actions: Node=null
    if is_instance_valid(_scene) and is_instance_valid(_live_board):
        actions=_scene.get_node_or_null("A03_AccionesBatalla")
        if actions==null:
            actions=A03Actions.new()
            actions.name="A03_AccionesBatalla"
            _scene.add_child(actions)
    for entry in entries:
        var actor: Variant=entry.get("actor")
        if not is_instance_valid(actor) or actions==null or not bool(actions.call("resume_wreck",entry)):
            if entry.has("sfx"):
                entry["sfx"].cancel()
            if is_instance_valid(actor):
                actor.free()

# Something of the order or of the turn that ends the battle is still to be
# seen. Boards of the tests keep their old ways: they are closed at once.
func _ends_in_sight() -> bool:
    return is_instance_valid(_live_board) and _live_board.get("quick_show") == true and not (_live_board.motion_effects.is_empty() and _live_board.combat_effects.is_empty())

func last_look() -> bool:
    return _look > 0.0

# The battle that is about to be drawn, with those that are still to leave it.
func _with_leavers(state: Dictionary) -> Dictionary:
    if not _live_board.has_method("telling"):
        return state
    _public_motion.conclude(_live_board,_viewing_side,true)
    var over: bool = _telling and not _live_board.telling()
    _telling = _live_board.telling()
    if over:
        hit_feedback.settle(_scene) # An order was given before the end.
    if not _telling:
        _leaving.clear()
        return state
    var drawn: Dictionary = state.duplicate()
    drawn["units"] = _leaving.stage(_live_board,hit_feedback,_viewing_side,_state_snapshot.get("units",[]),state["units"])
    return drawn

# A touch while a turn is told: the player has seen enough of it.
func _skip_told() -> bool:
    if not is_instance_valid(_live_board) or not _live_board.has_method("telling") or not (_live_board.telling() or last_look()):
        return false
    _live_board._skip_waiting()
    if _live_board.told_turns == _told_turns:
        _public_motion.conclude(_live_board,_viewing_side,true)
        hit_feedback.settle(_scene)
    _telling = false
    _look = 0.0
    _sync_immersive_hud()
    return true

func _refresh_from_board(preserve_camera_gesture: bool = false) -> void:
    if _live_board == null:
        return
    var perf_started: int = Time.get_ticks_usec()
    var board: Control = _live_board
    var carried_m02: Array[Dictionary]=[]
    if is_instance_valid(_scene):
        var m02_controller:=_scene.get_node_or_null("M02_AccionesBatalla") as M02Actions
        if m02_controller!=null:
            carried_m02=m02_controller.take_wrecks(_state_snapshot,_current_state())
    var carried_m06: Array[Dictionary]=[]
    if is_instance_valid(_scene):
        var m06_controller:=_scene.get_node_or_null("M06_AccionesBatalla") as M06Actions
        if m06_controller!=null:
            carried_m06=m06_controller.take_wrecks(_state_snapshot,_current_state())
    var carried_a04:Array[Dictionary]=[]
    if is_instance_valid(_scene):
        var a04_controller:=_scene.get_node_or_null(A04Actions.DRIVER) as A04Actions
        if a04_controller!=null:
            carried_a04=a04_controller.take_wrecks(_state_snapshot,_current_state())
    var carried_a03:Array[Dictionary]=[]
    if is_instance_valid(_scene):
        var a03_controller:=_scene.get_node_or_null(A03Actions.DRIVER) as A03Actions
        if a03_controller!=null:
            carried_a03=a03_controller.take_wrecks(_state_snapshot,_current_state())
    var carried_m07: Array[Dictionary]=_carry_m07_refresh_wrecks(_current_state())
    var carried_m03:Array[Dictionary]=CorvetteReceipts.carry(_scene,_state_snapshot,_current_state())
    var carried_m08:Array[Dictionary]=SurfaceDroneReceipts.carry(_scene,_state_snapshot,_current_state())
    var carried_m04:Array[Dictionary]=FrigateReceipts.carry(_scene,_state_snapshot,_current_state())
    var carried_a06:Array[Dictionary]=TransportReceipts.carry(_scene,_state_snapshot,_current_state())
    var carried_a08: Array[Dictionary]=_carry_a08_refresh_wrecks(_current_state())
    var focus: Vector3 = _look_at
    var fit := _auto_fit
    var azimuth: float = _yaw
    var zoom: float = _camera_size
    var selected_cell: Vector2i = _selected_cell
    var ringed: bool = is_instance_valid(_cursor) and _cursor.visible
    # A scene rebuild normally resets all input. During an automatic enemy
    # update keep only the physical camera gesture, never a pending tap.
    var held_points: Dictionary = _touch_points.duplicate() if preserve_camera_gesture else {}
    var held_mouse: bool = preserve_camera_gesture and _mouse_down
    var held_mouse_pos: Vector2 = _mouse_last
    # Preserve the user's tactical-overlay choice on automatic and manual
    # scene refresh; a completely new opening still uses the default.
    if not open_from_board(board, _ranges_visible, false):
        close_view()
        _resume_m02_wrecks(carried_m02)
        _resume_m06_wrecks(carried_m06)
        _resume_a04_wrecks(carried_a04)
        _resume_a03_wrecks(carried_a03)
        _adopt_m07_wrecks(carried_m07)
        CorvetteReceipts.adopt(null,carried_m03,Terrain.CELL)
        SurfaceDroneReceipts.adopt_carried(null,carried_m08,Terrain.CELL)
        FrigateReceipts.adopt_carried(null,carried_m04,Terrain.CELL)
        TransportReceipts.adopt(null,carried_a06,Terrain.CELL)
        _adopt_a08_public_wrecks(carried_a08)
        return
    _look_at = focus
    _auto_fit = fit
    _yaw = azimuth
    _camera_size = zoom
    _refresh_camera()
    if preserve_camera_gesture:
        _touch_points = held_points
        _touch_suppressed = not held_points.is_empty()
        if held_points.size() >= 2:
            _begin_pinch()
        elif held_points.size() == 1:
            _touch_origin = held_points.values()[0]
        _mouse_down = held_mouse
        _mouse_dragged = held_mouse
        _mouse_start = held_mouse_pos
        _mouse_last = held_mouse_pos
    if _cells.has(selected_cell):
        inspect_cell(selected_cell,false,false)
        # A tile the player asked about keeps its ring.
        _cursor.visible = ringed
    _resume_m02_wrecks(carried_m02)
    _resume_m06_wrecks(carried_m06)
    _resume_a04_wrecks(carried_a04)
    _resume_a03_wrecks(carried_a03)
    _adopt_m07_wrecks(carried_m07)
    CorvetteReceipts.adopt(_scene,carried_m03,Terrain.CELL)
    SurfaceDroneReceipts.adopt_carried(_scene,carried_m08,Terrain.CELL)
    FrigateReceipts.adopt_carried(_scene,carried_m04,Terrain.CELL)
    TransportReceipts.adopt(_scene,carried_a06,Terrain.CELL)
    _adopt_a08_public_wrecks(carried_a08)
    _update_order_ui()
    if _perf_overlay != null:
        var units: int = (_state_snapshot.get("units",[]) as Array).size()
        _perf_overlay.note_rebuild(Time.get_ticks_usec()-perf_started,
            "Mapa %dx%d · %d unidades" % [_dims.x,_dims.y,units])

# Toggles the read-only measurement panel (three-finger touch on the map).
func toggle_performance_overlay() -> bool:
    if _perf_overlay == null:
        _perf_overlay = PerfOverlay.new()
        _perf_overlay.visible = false
        add_child(_perf_overlay)
    return _perf_overlay.toggle()

# Blue tiles promise a move: a battle that opens or is drawn again (reach
# false) shows them only for the unit that is really chosen.
func inspect_cell(cell: Vector2i, recenter: bool = true, reach: bool = true) -> bool:
    if not _cells.has(cell):
        return false
    _selected_cell = cell
    _show_enemy_card("")
    _inspect_3d_site(cell)
    var selected_friendly: String = _friendly_unit_at(cell)
    if not reach:
        _refresh_ranges()
    elif not selected_friendly.is_empty():
        _selected_hint_unit_id = selected_friendly
        _refresh_ranges()
    var tile: Dictionary = _cells[cell]
    var kind: String = str(tile.get("kind","unknown"))
    var label_text: String = "No explorada" if kind=="unknown" else kind.capitalize()
    var visibility: String = " · Con niebla" if bool(tile.get("seen",false)) and not bool(tile.get("visible",false)) else ""
    inspection.text = "Casilla (%d, %d) · %s%s · %s" % [
        cell.x+1,cell.y+1,label_text,visibility,
        "Órdenes con confirmación" if _live_board != null else "Inspección únicamente"]
    if not is_instance_valid(_cursor):
        var ring := TorusMesh.new()
        ring.inner_radius = 0.66
        ring.outer_radius = 0.78
        ring.rings = 12
        ring.ring_segments = 24
        var material := StandardMaterial3D.new()
        material.albedo_color = Color("#e9c96b")
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        ring.material = material
        _cursor = MeshInstance3D.new()
        _cursor.name = "CursorInspeccionSinOrden"
        _cursor.mesh = ring
        _scene.add_child(_cursor)
    _cursor.material_override = null
    _cursor.visible = reach or not _selected_hint_unit_id.is_empty()
    _cursor.position = Terrain.world_at(cell)+Vector3(0,
        Terrain.model_surface_y(_cells,cell)+0.065,0)
    if recenter:
        _auto_fit = false
        _look_at = Terrain.world_at(cell)+Vector3.UP*GROUND_Y
        _refresh_camera()
    return true

# Asked for from a list ("Ubicar"): the same card as a tap on the place, and a
# ring that closes in on it a few times, drawn over trees and buildings.
func point_out(cell: Vector2i) -> void:
    _site_card_tap = true
    var found: bool = inspect_cell(cell)
    _site_card_tap = false
    if not found:
        return
    var ring := TorusMesh.new()
    ring.inner_radius = 0.62
    ring.outer_radius = 0.80
    ring.rings = 24
    ring.ring_segments = 6
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#FFE27A")
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.no_depth_test = true
    material.render_priority = 20
    ring.material = material
    var beacon := MeshInstance3D.new()
    beacon.name = "SenalDeUbicacion"
    beacon.mesh = ring
    beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # Outside the scene of the map: an order rebuilds that one.
    preview.add_child(beacon)
    beacon.position = Terrain.world_at(cell)+Vector3(0,Terrain.model_surface_y(_cells,cell)+0.4,0)
    var closing := beacon.create_tween()
    for turn in range(4):
        closing.tween_property(beacon,"scale",Vector3.ONE,0.55).from(Vector3.ONE*3.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
        closing.tween_interval(0.2)
    closing.tween_callback(beacon.queue_free)

func _friendly_unit_at(cell: Vector2i) -> String:
    if not _cells.has(cell) or not bool(_cells[cell].get("visible",false)):
        return ""
    for unit in _state_snapshot.get("units",[]):
        if unit is Dictionary and int(unit.get("faction",-1)) == _viewing_side and \
                int(unit.get("hp",0)) > 0 and unit.get("pos",Vector2i(-1,-1)) == cell:
            return str(unit.get("id",""))
    return ""

func _refresh_ranges() -> void:
    # Meshes and their fog projection belong exclusively to this immutable
    # scene snapshot. Keep the most recent ones for switching between units.
    var landing: Dictionary = {}
    if is_instance_valid(_live_board) and _live_board.has_method("landing_cells") and _selected_hint_unit_id == str(_live_board.get("selected_id")) and not _live_board.landing_passenger().is_empty():
        landing = _live_board.landing_cells()
    var shown_key: String = _selected_hint_unit_id if landing.is_empty() else "desembarco:"+_selected_hint_unit_id
    if _ranges_visible and is_instance_valid(_ranges_node) and _ranges_node.get_meta("shown_key","") == shown_key:
        return
    if is_instance_valid(_ranges_node):
        _ranges_node.hide()
        _ranges_node = null
    if _scene == null:
        return
    if not _ranges_visible:
        _range_text.text = "Alcances ocultos · Toca «Alcances» para verlos."
        return
    _ranges_node = _recent_ranges.get(shown_key)
    if is_instance_valid(_ranges_node):
        _recent_ranges.erase(shown_key)
        _ranges_node.show()
    else:
        _ranges_node = Ranges.build(_scene, _state_snapshot, _selected_hint_unit_id, _cells, landing)
        _ranges_node.set_meta("shown_key",shown_key)
    _recent_ranges[shown_key] = _ranges_node
    if _recent_ranges.size() > RECENT_RANGE_LIMIT:
        var oldest: String = _recent_ranges.keys()[0]
        _recent_ranges[oldest].queue_free()
        _recent_ranges.erase(oldest)
    var counts: Dictionary = _ranges_node.get_meta("counts")
    if _selected_hint_unit_id.is_empty():
        _range_text.text = "Toca una unidad aliada para ver sus alcances."
    else:
        _range_text.text = ("Azul, destinos: %d · Naranja, cobertura: %d · Rojo, ataques posibles ahora: %d"
            % [int(counts["moves"]),
                int(counts["coverage"]),int(counts["attacks"])])

func _toggle_ranges() -> void:
    _ranges_visible = not _ranges_visible
    _refresh_ranges()

func _preview_point(at: Vector2) -> Vector2:
    if not at.is_finite() or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return Vector2.INF
    return at*(Vector2(preview.size)/holder.size)

func _plane_point(at: Vector2, elevation: float = GROUND_Y) -> Vector3:
    var point: Vector2 = _preview_point(at)
    if not point.is_finite() or not is_finite(elevation):
        return Vector3.INF
    var start: Vector3 = camera.project_ray_origin(point)
    var direction: Vector3 = camera.project_ray_normal(point)
    if not start.is_finite() or not direction.is_finite() or absf(direction.y)<0.000001:
        return Vector3.INF
    var t: float = (elevation-start.y)/direction.y
    if not is_finite(t):
        return Vector3.INF
    return start+direction*maxf(0.0,t)

func _pan_between(before: Vector2, after: Vector2) -> void:
    if not before.is_finite() or not after.is_finite() or before.distance_squared_to(after)<0.001:
        return
    var previous: Vector3 = _plane_point(before)
    var current: Vector3 = _plane_point(after)
    var candidate: Vector3 = _look_at+previous-current
    if not candidate.is_finite():
        return
    _pan_to(candidate)

func _pan_to(candidate: Vector3) -> void:
    if not candidate.is_finite() or _dims.x <= 0 or _dims.y <= 0:
        return
    # A drag may bring any border cell to the centre, never lose the board.
    var last := Terrain.world_at(_dims-Vector2i.ONE)
    _auto_fit = false
    _look_at = Vector3(clampf(candidate.x,0.0,last.x),_look_at.y,clampf(candidate.z,0.0,last.z))
    _refresh_camera()

func _zoom_anchored(factor: float, anchor: Vector2) -> void:
    if not is_finite(factor) or factor<=0.0 or not anchor.is_finite() or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return
    var old_point: Vector3 = _plane_point(anchor)
    if not old_point.is_finite():
        return
    var old_size: float = _camera_size
    var next_size: float = clampf(old_size*factor,7.0,maxf(112.0,overview_size(_dims,holder.size)))
    if next_size==old_size:
        return
    _camera_size = next_size
    _refresh_camera()
    var new_point: Vector3 = _plane_point(anchor)
    var candidate: Vector3 = _look_at+old_point-new_point
    if not candidate.is_finite():
        _camera_size = old_size
        _refresh_camera()
        return
    _pan_to(candidate)

func _notification(what: int) -> void:
    # Android can lose focus before delivering the release of a captured
    # gesture. Retire input only; the pending tactical quote stays owned.
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT or (what==NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
        _reset_gesture()
    if what==NOTIFICATION_VISIBILITY_CHANGED:
        _sync_board_occlusion()

# R1 (#1857): the 2D board behind this opaque full-screen view was still
# drawn every frame: at 40x30 it was ~71 % of all draw calls (3,667 of
# 5,157) and ~8,300 canvas objects. Hide it ONLY while fully covered; its
# _process, AI pacing, rules and audio keep running (weather/SFX already
# follow the live 3D owner). Restored before this view hides or leaves.
func _sync_board_occlusion() -> void:
    var cover: bool = is_visible_in_tree() and is_instance_valid(_live_board) and \
        get_global_rect().encloses(_live_board.get_global_rect())
    if cover and _occluded_board != _live_board:
        _restore_occluded_board()
        if _live_board.visible:
            _live_board.visible = false
            _occluded_board = _live_board
    elif not cover:
        _restore_occluded_board()

func _restore_occluded_board() -> void:
    if is_instance_valid(_occluded_board):
        _occluded_board.visible = true
    _occluded_board = null

func _reset_gesture() -> void:
    _touch_points.clear()
    _touch_suppressed = false
    _pinch_previous_distance = 0.0
    _mouse_down = false
    _mouse_dragged = false

func _touch_pair() -> Array[Vector2]:
    var indices: Array = _touch_points.keys()
    indices.sort()
    if indices.size() < 2:
        return []
    return [_touch_points[indices[0]],_touch_points[indices[1]]]

func _begin_pinch() -> void:
    var pair: Array[Vector2] = _touch_pair()
    if pair.size() < 2:
        return
    _touch_suppressed = true # Never turn the final release into an inspection.
    _pinch_previous_distance = pair[0].distance_to(pair[1])
    _pinch_previous_midpoint = (pair[0]+pair[1])*0.5
    var axis: Vector2 = pair[1]-pair[0]
    _pinch_previous_angle = atan2(axis.y,axis.x)

func _update_pinch() -> void:
    var pair: Array[Vector2] = _touch_pair()
    if pair.size() < 2:
        return
    var distance: float = pair[0].distance_to(pair[1])
    if not is_finite(distance) or distance<7.0:
        _pinch_previous_distance=0.0
        return
    var midpoint: Vector2 = (pair[0]+pair[1])*0.5
    var axis: Vector2 = pair[1]-pair[0]
    var angle: float = atan2(axis.y,axis.x)
    if not midpoint.is_finite() or not is_finite(angle):
        _pinch_previous_distance=0.0
        return
    if is_finite(_pinch_previous_distance) and _pinch_previous_distance>7.0:
        # One gesture can zoom, rotate and pan at the same time.
        _pan_between(_pinch_previous_midpoint,midpoint)
        _zoom_anchored(_pinch_previous_distance/distance,midpoint)
        var anchored := _plane_point(midpoint)
        _yaw = fposmod(_yaw+wrapf(angle-_pinch_previous_angle,-PI,PI),TAU)
        _refresh_camera()
        _pan_to(_look_at+anchored-_plane_point(midpoint))
    _pinch_previous_distance = distance
    _pinch_previous_midpoint = midpoint
    _pinch_previous_angle = angle

func pick_hit_from_preview(point: Vector2) -> Dictionary:
    if not is_instance_valid(_scene) or not NativeFramebuffer.projection_ready(holder,preview,camera):
        return {}
    # GUI touch capture can deliver a release outside the holder. Never
    # extrapolate a tactical ray beyond the actually displayed rectangle.
    if not point.is_finite() or not Rect2(Vector2.ZERO,holder.size).has_point(point):
        return {}
    var at: Vector2 = _preview_point(point)
    if not at.is_finite():
        return {}
    var origin: Vector3 = camera.project_ray_origin(at)
    var direction: Vector3 = camera.project_ray_normal(at)
    if not origin.is_finite() or not direction.is_finite():
        return {}
    # The picker knows real heights: undo the full-screen relief on the ray.
    origin.y = GROUND_Y+(origin.y-GROUND_Y)/relief()
    direction = Vector3(direction.x,direction.y/relief(),direction.z).normalized()
    return Picker.cast(_cells,origin,direction)

func pick_from_preview(point: Vector2) -> Vector2i:
    var hit: Dictionary = pick_hit_from_preview(point)
    return hit.get("cell",Vector2i(-1,-1))

func _on_viewport_input(event: InputEvent) -> void:
    if not visible:
        return
    if not NativeFramebuffer.projection_ready(holder,preview,camera):
        _reset_gesture()
        return
    if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
        if not event.position.is_finite():
            _reset_gesture()
            return
    if event is InputEventScreenTouch:
        # A system-canceled touch retires its finger without authorizing a
        # tactical order, even if its last position matches the press.
        if event.pressed and not event.canceled:
            # Real touch takes ownership from any interrupted mouse press.
            _mouse_down = false
            _mouse_dragged = false
            if _touch_points.has(event.index):
                # A repeated press must not reset the origin or undo a drag.
                _touch_suppressed = true
                accept_event()
                return
            if _touch_points.is_empty() and not Rect2(Vector2.ZERO,holder.size).has_point(event.position):
                accept_event()
                return
            _touch_points[event.index] = event.position
            if _touch_points.size() == 1:
                _touch_origin = event.position
                _touch_suppressed = false
            elif _touch_points.size() >= 2:
                _begin_pinch()
                # A third finger already only restarts the pinch and never
                # taps; it also toggles the measurement panel (#1857 R1).
                if _touch_points.size() == 3:
                    toggle_performance_overlay()
        elif _touch_points.has(event.index):
            var final_finger: bool = _touch_points.size() == 1
            var short_tap: bool = not event.canceled and final_finger and not _touch_suppressed and \
                _touch_origin.distance_to(event.position) <= GESTURE_DRAG_LIMIT
            _touch_points.erase(event.index)
            if _touch_points.is_empty():
                if short_tap:
                    var picked: Vector2i = pick_from_preview(event.position)
                    if picked.x >= 0:
                        tap_battle_cell(picked)
                _pinch_previous_distance = 0.0
                _touch_suppressed = false
            elif _touch_points.size() == 1:
                # The last finger may pan, but its release is NEVER a tap.
                _touch_suppressed = true
                _pinch_previous_distance = 0.0
            else:
                _begin_pinch()
        accept_event()
    elif event is InputEventScreenDrag:
        if not _touch_points.has(event.index):
            return
        var previous: Vector2 = _touch_points[event.index]
        _touch_points[event.index] = event.position
        if _touch_points.size() >= 2:
            _update_pinch()
        elif _touch_points.size() == 1:
            if event.position.distance_to(_touch_origin) > GESTURE_DRAG_LIMIT:
                _touch_suppressed = true
            if _touch_suppressed:
                _pan_between(previous,event.position)
        accept_event()
    elif event is InputEventMouseButton:
        if event.device == InputEvent.DEVICE_ID_EMULATION or not _touch_points.is_empty():
            accept_event()
            return
        if event.button_index == MOUSE_BUTTON_LEFT:
            if event.pressed and not event.canceled:
                if _mouse_down:
                    _mouse_dragged = true
                    accept_event()
                    return
                if not Rect2(Vector2.ZERO,holder.size).has_point(event.position):
                    accept_event()
                    return
                _mouse_down = true
                _mouse_start = event.position
                _mouse_last = event.position
                _mouse_dragged = false
            elif _mouse_down:
                if not event.canceled and not _mouse_dragged and \
                        _mouse_start.distance_to(event.position) <= GESTURE_DRAG_LIMIT:
                    var picked: Vector2i = pick_from_preview(event.position)
                    if picked.x >= 0:
                        tap_battle_cell(picked)
                _mouse_down = false
            accept_event()
        elif event.pressed and not event.canceled and event.button_index == MOUSE_BUTTON_WHEEL_UP:
            _zoom_anchored(1.0/1.16,event.position)
            accept_event()
        elif event.pressed and not event.canceled and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            _zoom_anchored(1.16,event.position)
            accept_event()
    elif event is InputEventMouseMotion and _mouse_down:
        if event.device == InputEvent.DEVICE_ID_EMULATION:
            accept_event()
            return
        if event.position.distance_to(_mouse_start) > GESTURE_DRAG_LIMIT:
            _mouse_dragged = true
        if _mouse_dragged:
            _pan_between(_mouse_last,event.position)
        _mouse_last = event.position
        accept_event()

func close_view(restore_map_focus: bool = true) -> void:
    if _telling and is_instance_valid(_live_board):
        _live_board._skip_waiting() # Nobody looks at it any more.
    _telling = false
    _look = 0.0
    _leaving.clear()
    _water_clock = 0.0
    _water_tick = 0.0
    _public_motion.reset()
    hit_feedback.reset()
    # Remember the normal camera, not the full-screen one.
    if _map_only:
        set_map_only(false)
    if restore_map_focus and is_instance_valid(_live_board):
        _camera_bookmark = {"board_id":_live_board.get_instance_id(),"dims":_dims,
            "focus":_look_at,"yaw":_yaw,"zoom":_camera_size,"fit":_auto_fit}
    elif not restore_map_focus:
        clear_camera_bookmark()
    _release_live_sfx()
    _engineer_index.close()
    Terrain.Shelf.forget_the_rest()
    _disconnect_a08_ai_events()
    _disconnect_m07_ai_events()
    _disconnect_m03_ai_events()
    _disconnect_m08_ai_events()
    _disconnect_m04_ai_events()
    _disconnect_a06_ai_events()
    _disconnect_m02_ai_events()
    _disconnect_m06_ai_events()
    _disconnect_a04_ai_events()
    _disconnect_a03_ai_events()
    _disconnect_camp_ai()
    _drop_3d_quote()
    if unit_detail_panel != null:
        unit_detail_panel.hide()
    if building_info_panel != null:
        building_info_panel.hide()
    if status_overlay != null:
        status_overlay.clear()
    if enemy_card != null:
        enemy_card.hide()
    _dismissed_site_cell = Vector2i(-1,-1)
    _set_immersive_mode(false)
    _restore_occluded_board()
    hide()
    preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
    _native_framebuffer.disable(holder,preview)
    _high_quality_live = false
    _projection_was_ready = false
    city_perf_probe.set_recording(false)
    city_perf_probe.attach_battle(null)
    if _scene != null:
        _scene.queue_free()
        _scene = null
    _climate = null
    _cursor = null
    _ranges_node = null
    _recent_ranges.clear()
    _cells = {}
    _state_snapshot = {}
    _selected_hint_unit_id = ""
    _reset_gesture()
    if restore_map_focus and _selected_cell.x >= 0:
        focus_requested.emit(_selected_cell)
    _selected_cell = Vector2i(-1,-1)
    _live_board = null
    _live_sync_key = null
    _live_external_pending = false
    _order_quote.clear()
    _update_order_ui()
