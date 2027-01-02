extends Control
class_name TarvokaImmersiveBattleHud
const Language = preload("res://scripts/lang/Language.gd")

# Actual Godot battlefield overlay, not a mockup or rendered image.
# Every statistic comes from the existing match; all orders are still handled
# by TouchBoard. Non-control surfaces let drag, pinch and taps reach the map.
signal menu_requested
signal expand_requested
signal objectives_requested
signal battle_3d_requested
signal cancel_order_requested
signal camp_action_requested
signal attack_target_requested
signal camp_confirm_requested
signal end_turn_requested
signal zoom_requested(step: int)
signal center_requested
signal resupply_requested
signal undo_requested
signal cargo_requested
signal unit_details_requested(unit_id: String)
signal safe_layout_changed

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const Factions = preload("res://scripts/ui/VisualStyle.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const TurnReadout = preload("res://scripts/ui/BattleTurnReadout.gd")
const Report = preload("res://scripts/ui/BattleReport.gd")
const TacticalHints = preload("res://scripts/core/TacticalHints.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const MiniMap = preload("res://scripts/ui/BattleMinimap.gd")
const ArtIcon = preload("res://scripts/ui/UnitArtIcon.gd")
const MoveRisk = preload("res://scripts/ui/MoveRiskComparison.gd")
const CombatQuote = preload("res://scripts/ui/CombatPreviewData.gd")
const MobileSafeRect = preload("res://scripts/ui/MobileSafeRect.gd")

var board: Control
var top_bar: PanelContainer
var faction_crest: TextureRect
var turn_label: Label
var turn_status: VBoxContainer
var signal_label: Label
var autosave_notice: Label
var _last_autosave_warning := ""
var game_label: Label
var credits_label: Label
var weather_label: Label
var menu_button: Button
var expand_button: Button
var objective_button: Button
var battle_3d_button: Button
var radar_panel: PanelContainer
var radar: Control
var camera_buttons: BoxContainer
var map_tools_layer: Control
var map_tools_button: Button
var _fold_map_tools := OS.has_feature("mobile")
var _map_tools_open := false
var unit_panel: PanelContainer
var unit_icon: Control
var unit_name: Label
var unit_stats: Label
var idle_label: Label
# The usual place of the card, from the bottom edge, and where it is now.
var _card_home := Rect2(9.0,-102.0,321.0,93.0)
var _card_seat := Rect2()
var order_panel: PanelContainer
var order_title: Label
var order_detail: Label
var order_advisory: Label
var _advisory_state_ref: Dictionary = {}
var _advisory_order_ref: Dictionary = {}
var _advisory_order_snapshot: Dictionary = {}
var order_cancel: Button
var end_turn_button: Button
var supply_button: Button
var undo_button: Button
var cargo_button: Button
var camp_action_button: Button
var camp_confirm_button: Button
var attack_target_button: Button
var compact_phone := false
var last_viewer := 0
# Shared authorization projection; legacy panels must not display a
# forecast or enable confirmation when this public quote is unavailable.
var pending_order_available := false
# Explicit safe rectangle supplied by a verified platform adapter. Legacy
# desktop/mobile layouts remain unchanged until the adapter opts in.
var _safe_hud_layout := false
var _safe_requested_viewport := Rect2()
var _safe_requested_canvas := Rect2()
var _safe_parent_reflow_queued := false
var _platform_safe_plugin: Object
var _safe_poll_remaining := 0.0
var _last_safe_signature := ""
var _last_safe_geometry_receipt := ""

func _ready() -> void:
    name = "HUDDeBatallaSinMenus"
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _build()
    var safe_parent := get_parent_control()
    if safe_parent != null:
        safe_parent.item_rect_changed.connect(_on_safe_parent_rect_changed)
    get_viewport().size_changed.connect(_on_safe_parent_rect_changed)
    visibility_changed.connect(_sync_autosave_processing)
    visibility_changed.connect(func():
        if not is_visible_in_tree():
            set_map_tools_open(false))
    hide()
    _sync_autosave_processing()

func _label(parent: Node, message: String, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = message
    label.add_theme_font_size_override("font_size",font_size)
    label.add_theme_color_override("font_color",color)
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(label)
    return label

func _corner(panel: Control, preset: int, left: float, top: float,
        right: float, bottom: float) -> void:
    panel.set_anchors_and_offsets_preset(preset)
    panel.offset_left = left
    panel.offset_top = top
    panel.offset_right = right
    panel.offset_bottom = bottom

func _build() -> void:
    top_bar = PanelContainer.new()
    top_bar.name = "BarraSuperiorCompacta"
    top_bar.mouse_filter = Control.MOUSE_FILTER_PASS
    top_bar.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#091C2DEB"),Chrome.GOLD,6,5))
    add_child(top_bar)
    _corner(top_bar,Control.PRESET_TOP_WIDE,8,6,-8,58)
    var top_content := HBoxContainer.new()
    top_content.add_theme_constant_override("separation",8)
    top_bar.add_child(top_content)
    faction_crest = TextureRect.new()
    faction_crest.custom_minimum_size = Vector2(37,37)
    faction_crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    faction_crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    faction_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top_content.add_child(faction_crest)
    # The save warning shares the turn slot: no extra horizontal button
    # or interactive overlay on the battlefield.
    turn_status = VBoxContainer.new()
    turn_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
    turn_status.alignment = BoxContainer.ALIGNMENT_CENTER
    turn_status.add_theme_constant_override("separation",0)
    top_content.add_child(turn_status)
    turn_label = _label(turn_status,"TURNO",15,Chrome.TEXT)
    turn_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    turn_label.clip_text = true
    turn_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    signal_label = _label(turn_status,"",13,Chrome.GOLD)
    signal_label.name = "MarcadorDeSenal"
    signal_label.clip_text = true
    signal_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    signal_label.hide()
    autosave_notice = _label(turn_status,"SIN GUARDAR",13,Color("#FFC078"))
    autosave_notice.name = "AvisoAutoguardadoMovil"
    autosave_notice.clip_text = true
    autosave_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    autosave_notice.hide()
    game_label = _label(top_content,"TARVOKA",23,Chrome.GOLD)
    game_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    game_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    game_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    credits_label = _label(top_content,"",14,Chrome.GOLD)
    credits_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    weather_label = _label(top_content,"",14,Chrome.TEXT)
    weather_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    objective_button = Button.new()
    objective_button.text = "⚑"
    objective_button.tooltip_text = "Misión y objetivos"
    objective_button.custom_minimum_size = Vector2(45,44)
    objective_button.pressed.connect(func(): objectives_requested.emit())
    top_content.add_child(objective_button)
    # The old compact shortcut row is intentionally hidden on mobile.
    # Keep the playable 3D map reachable in the ACTIVE immersive HUD.
    battle_3d_button = Button.new()
    battle_3d_button.name = "AbrirBatalla3DMovil"
    battle_3d_button.text = "3D"
    battle_3d_button.tooltip_text = "Abrir mapa de batalla 3D"
    battle_3d_button.custom_minimum_size = Vector2(45,44)
    battle_3d_button.pressed.connect(func(): battle_3d_requested.emit())
    top_content.add_child(battle_3d_button)
    menu_button = Button.new()
    menu_button.text = "☰"
    menu_button.tooltip_text = "Centro de mando y ajustes"
    menu_button.custom_minimum_size = Vector2(45,44)
    menu_button.pressed.connect(func(): menu_requested.emit())
    top_content.add_child(menu_button)
    Chrome.emphasize(menu_button,"secondary")
    expand_button = Button.new()
    expand_button.text = "▤"
    expand_button.name = "VolverAlPanelDeEscritorio"
    expand_button.tooltip_text = "Restaurar panel lateral del escritorio"
    expand_button.custom_minimum_size = Vector2(45,44)
    expand_button.pressed.connect(func(): expand_requested.emit())
    expand_button.visible = not OS.has_feature("mobile")
    top_content.add_child(expand_button)

    map_tools_button = Button.new()
    map_tools_button.name = "ControlesDelMapaMovil"
    map_tools_button.custom_minimum_size = Vector2(48,44)
    map_tools_button.pressed.connect(func(): set_map_tools_open(not _map_tools_open))
    top_content.add_child(map_tools_button)
    Chrome.emphasize(map_tools_button,"secondary")
    map_tools_layer = Control.new()
    map_tools_layer.name = "PanelDeHerramientasDelMapa"
    map_tools_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(map_tools_layer)
    map_tools_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    set_map_tools_open(false)

    radar_panel = PanelContainer.new()
    radar_panel.name = "MinimapaReal"
    radar_panel.mouse_filter = Control.MOUSE_FILTER_PASS
    radar_panel.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#081521E8"),Chrome.GOLD,6,3))
    map_tools_layer.add_child(radar_panel)
    _corner(radar_panel,Control.PRESET_TOP_LEFT,10,64,175,169)
    radar = MiniMap.new()
    radar.name = "MiniMapaConNiebla"
    radar_panel.add_child(radar)
    radar.custom_minimum_size = Vector2.ZERO

    camera_buttons = BoxContainer.new()
    camera_buttons.vertical = true
    camera_buttons.name = "ControlesDeCamara"
    camera_buttons.add_theme_constant_override("separation",5)
    map_tools_layer.add_child(camera_buttons)
    _corner(camera_buttons,Control.PRESET_TOP_LEFT,10,179,55,323)
    var zoom_in := Button.new()
    zoom_in.name = "AcercarMapa"
    zoom_in.text = "+"
    zoom_in.tooltip_text = "Acercar mapa"
    zoom_in.custom_minimum_size = Vector2(44,44)
    zoom_in.pressed.connect(func(): zoom_requested.emit(1))
    camera_buttons.add_child(zoom_in)
    var zoom_out := Button.new()
    zoom_out.name = "AlejarMapa"
    zoom_out.text = "−"
    zoom_out.tooltip_text = "Alejar mapa"
    zoom_out.custom_minimum_size = Vector2(44,44)
    zoom_out.pressed.connect(func(): zoom_requested.emit(-1))
    camera_buttons.add_child(zoom_out)
    var center := Button.new()
    center.name = "CentrarMapa"
    center.text = "⌖"
    center.tooltip_text = "Centrar fuerzas propias"
    center.custom_minimum_size = Vector2(44,44)
    center.pressed.connect(func(): center_requested.emit())
    camera_buttons.add_child(center)
    # These are three icon-only controls. Keep their chrome and touch area
    # consistent in standalone, 2D and 3D HUDs instead of inheriting a
    # potentially taller button theme from the owning screen.
    for button in camera_buttons.get_children():
        button.add_theme_font_size_override("font_size",16)
        button.add_theme_color_override("font_color",Chrome.TEXT)
        button.add_theme_color_override("font_hover_color",Color.WHITE)
        button.add_theme_color_override("font_pressed_color",Chrome.GOLD)
        button.add_theme_stylebox_override("normal",
            Chrome.box_style(Chrome.SURFACE_RAISED,Chrome.EDGE,7,4))
        button.add_theme_stylebox_override("hover",
            Chrome.box_style(Chrome.BLUE_HOVER,Chrome.EDGE_BRIGHT,7,4))
        button.add_theme_stylebox_override("pressed",
            Chrome.box_style(Color("#163B56"),Chrome.BLUE,7,4))
        button.add_theme_stylebox_override("disabled",
            Chrome.box_style(Color("#111D28"),Color("#253949"),7,4))
        var focus_style: StyleBoxFlat = Chrome.box_style(Color.TRANSPARENT,Chrome.GOLD,7,4)
        button.add_theme_stylebox_override("focus",focus_style)

    idle_label = _label(self,"Selecciona una unidad para actuar",15,Color.WHITE)
    _corner(idle_label,Control.PRESET_BOTTOM_LEFT,12,-42,325,-11)
    idle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    idle_label.add_theme_constant_override("outline_size",7)
    idle_label.add_theme_color_override("font_outline_color",Color("#09131C"))

    unit_panel = PanelContainer.new()
    unit_panel.name = "FichaContextualDeUnidad"
    # It stands on the bottom edge: what does not fit goes up, not out.
    unit_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
    unit_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    unit_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    unit_panel.tooltip_text = "Toca para abrir todas las características de esta unidad"
    unit_panel.gui_input.connect(_on_unit_card_input)
    unit_panel.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#091B2DEB"),Chrome.GOLD,7,7))
    add_child(unit_panel)
    _corner(unit_panel,Control.PRESET_BOTTOM_LEFT,9,-96,312,-11)
    var unit_row := HBoxContainer.new()
    unit_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    unit_row.add_theme_constant_override("separation",6)
    unit_panel.add_child(unit_row)
    unit_icon = ArtIcon.new()
    unit_icon.custom_minimum_size = Vector2(65,65)
    unit_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
    unit_row.add_child(unit_icon)
    var unit_words := VBoxContainer.new()
    unit_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
    unit_words.add_theme_constant_override("separation",3)
    unit_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    unit_row.add_child(unit_words)
    unit_name = _label(unit_words,"",15,Chrome.TEXT)
    unit_name.clip_text = true
    unit_stats = _label(unit_words,"",14,Chrome.GOLD)
    unit_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    camp_action_button=Button.new()
    camp_action_button.name="OrdenCampamentoContextual"
    camp_action_button.custom_minimum_size=Vector2(82,44)
    camp_action_button.add_theme_font_size_override("font_size",13)
    camp_action_button.pressed.connect(func(): camp_action_requested.emit())
    unit_row.add_child(camp_action_button)
    camp_action_button.hide()

    order_panel = PanelContainer.new()
    order_panel.name = "AvisoContextualTocarDosVeces"
    order_panel.mouse_filter = Control.MOUSE_FILTER_PASS
    order_panel.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#0A2339F5"),Chrome.GOLD,8,7))
    add_child(order_panel)
    _corner(order_panel,Control.PRESET_CENTER_TOP,-193,73,193,127)
    var order_row := HBoxContainer.new()
    order_row.add_theme_constant_override("separation",7)
    order_panel.add_child(order_row)
    var order_words := VBoxContainer.new()
    order_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    order_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
    order_row.add_child(order_words)
    order_title = _label(order_words,"",14,Chrome.GOLD)
    order_detail = _label(order_words,"",13,Chrome.TEXT)
    order_advisory = _label(order_words,"",13,Chrome.GOLD)
    for line in [order_title,order_detail,order_advisory]:
        line.clip_text = true
        line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    order_advisory.hide()
    order_cancel = Button.new()
    order_cancel.name = "CancelarOrdenSobreMapa"
    order_cancel.text = "×"
    order_cancel.tooltip_text = "Descartar orden sin perder la unidad seleccionada"
    order_cancel.custom_minimum_size = Vector2(44,44)
    order_cancel.pressed.connect(func(): cancel_order_requested.emit())
    Chrome.emphasize(order_cancel,"secondary")
    order_row.add_child(order_cancel)
    attack_target_button=Button.new()
    attack_target_button.name="ElegirObjetivoSobreMapa"
    attack_target_button.text="Otro"
    attack_target_button.tooltip_text="Cambiar de objetivo sin atacar."
    attack_target_button.custom_minimum_size=Vector2(48,44)
    attack_target_button.pressed.connect(func(): attack_target_requested.emit())
    Chrome.emphasize(attack_target_button,"secondary")
    order_row.add_child(attack_target_button)
    attack_target_button.hide()
    camp_confirm_button=Button.new()
    camp_confirm_button.name="ConfirmarOrdenCampamento"
    camp_confirm_button.text="OK"
    camp_confirm_button.tooltip_text="Confirmar orden de campamento"
    camp_confirm_button.custom_minimum_size=Vector2(44,44)
    camp_confirm_button.pressed.connect(func(): camp_confirm_requested.emit())
    Chrome.emphasize(camp_confirm_button,"primary")
    order_row.add_child(camp_confirm_button)
    camp_confirm_button.hide()

    end_turn_button = Button.new()
    end_turn_button.name = "FinalizarTurnoSobreMapa"
    end_turn_button.text = "FIN DE TURNO »"
    end_turn_button.tooltip_text = "Finalizar tu turno"
    end_turn_button.custom_minimum_size = Vector2(176,52)
    end_turn_button.pressed.connect(func(): end_turn_requested.emit())
    Chrome.emphasize(end_turn_button,"primary")
    add_child(end_turn_button)
    _corner(end_turn_button,Control.PRESET_BOTTOM_RIGHT,-192,-68,-9,-11)

    supply_button = Button.new()
    supply_button.name = "ReabastecimientoContextual"
    supply_button.text = "SUMINISTRAR"
    supply_button.tooltip_text = "Reabastecer esta unidad conforme a las reglas existentes"
    supply_button.custom_minimum_size = Vector2(132,44)
    supply_button.pressed.connect(func(): resupply_requested.emit())
    add_child(supply_button)
    _corner(supply_button,Control.PRESET_BOTTOM_RIGHT,-337,-65,-202,-19)
    cargo_button = Button.new()
    cargo_button.name = "TransporteContextual"
    cargo_button.custom_minimum_size = Vector2(132,44)
    cargo_button.clip_text = true
    cargo_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    cargo_button.add_theme_font_size_override("font_size",14)
    cargo_button.pressed.connect(func(): cargo_requested.emit())
    Chrome.emphasize(cargo_button,"primary")
    add_child(cargo_button)
    _corner(cargo_button,Control.PRESET_BOTTOM_RIGHT,-425,-122,-202,-70)
    undo_button = Button.new()
    undo_button.name = "DeshacerMovimiento"
    undo_button.text = "↶ DESHACER"
    undo_button.tooltip_text = "Devuelve la unidad a la casilla de la que salió"
    undo_button.custom_minimum_size = Vector2(132,44)
    undo_button.pressed.connect(func(): undo_requested.emit())
    add_child(undo_button)
    _corner(undo_button,Control.PRESET_BOTTOM_RIGHT,-192,-122,-9,-78)
    unit_panel.hide()
    order_panel.hide()
    supply_button.hide()
    undo_button.hide()
    cargo_button.hide()

func _on_unit_card_input(event: InputEvent) -> void:
    # Android may deliver a direct screen touch instead of an emulated
    # mouse button. Support both without recognizing drags or releases.
    if event is InputEventScreenTouch:
        if not event.pressed:
            return
    elif event is InputEventMouseButton:
        if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
            return
    else:
        return
    if board == null or str(board.selected_id).is_empty():
        return
    var state: Dictionary = board.state
    if not _valid_view_authority(state):
        return
    var viewer: int = 0 if bool(board.ai_enabled) else state["faction"]
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id") is String and unit["id"] == str(board.selected_id) and (
                unit.get("faction") is int and unit["faction"] == viewer) and unit.get("hp") is int and unit["hp"] > 0:
            unit_details_requested.emit(str(board.selected_id))
            accept_event()
            return

func attach_board(next_board: Control) -> void:
    board = next_board
    pending_order_available=false
    if radar != null:
        radar.call("set_board",board)
        radar.custom_minimum_size = Vector2.ZERO
    _refresh_autosave_notice()

func _sync_autosave_processing() -> void:
    # Only a visible HUD polls this single presentation string. The battle
    # summary hash deliberately does not include a disk failure.
    set_process(is_visible_in_tree())
    _last_safe_geometry_receipt = ""
    if is_visible_in_tree():
        _refresh_autosave_notice()
        _safe_poll_remaining = 0.0

func _process(delta: float) -> void:
    _refresh_autosave_notice()
    # Android lab plugin only. No JNI access on desktop, Web or ordinary
    # exports without the explicitly packaged adapter. At most 4 reads/s
    # while this HUD is visible; never block on the Android UI thread.
    if not OS.has_feature("android"):
        return
    _safe_poll_remaining -= delta
    if _safe_poll_remaining <= 0.0:
        _safe_poll_remaining = 0.25
        _poll_platform_safe_rect()

func _poll_platform_safe_rect() -> void:
    if not is_instance_valid(_platform_safe_plugin):
        if not Engine.has_singleton("TarvokaSafeInsets"):
            return
        _platform_safe_plugin = Engine.get_singleton("TarvokaSafeInsets")
    var parent_control := get_parent_control()
    if parent_control == null:
        return
    var raw: String = str(_platform_safe_plugin.call("requestSnapshot"))
    var logical: Rect2 = get_viewport_rect()
    var decoded: Dictionary = MobileSafeRect.decode_canvas_snapshot(raw,logical)
    if decoded.is_empty():
        return # Retain last valid geometry through a transient missing sample.
    var signature: String = raw+"|"+str(logical)+"|"+str(parent_control.get_global_rect())
    var safe: Rect2 = decoded["logical_safe"]
    if signature != _last_safe_signature or not _safe_hud_layout:
        if not apply_safe_viewport_rect(safe):
            return
        _last_safe_signature = signature
    # Visibility and allocated rectangles can change without any inset change.
    # Sample at the existing 4 Hz rate and emit only a changed actual receipt.
    call_deferred("_emit_platform_safe_geometry",raw,logical,safe,signature)

func _rect_array(rect: Rect2) -> Array:
    return [rect.position.x,rect.position.y,rect.size.x,rect.size.y]

func _emit_platform_safe_geometry(raw: String, logical: Rect2, safe: Rect2, signature: String) -> void:
    if not is_visible_in_tree() or signature != _last_safe_signature or logical != get_viewport_rect():
        return
    var encoded: String = JSON.stringify(_safe_geometry_payload(raw,logical,safe))
    if encoded != _last_safe_geometry_receipt:
        _last_safe_geometry_receipt = encoded
        print("TARVOKA_SAFE_HUD "+encoded)

func _safe_geometry_payload(raw: String, logical: Rect2, safe: Rect2) -> Dictionary:
    # Actual visible Controls; the receipt is read-only, no gameplay authority.
    var controls := {}
    for key in ["end_turn_button","menu_button","objective_button","battle_3d_button","supply_button","order_cancel"]:
        var button: Control = get(key)
        if is_instance_valid(button) and button.is_visible_in_tree():
            controls[key] = _rect_array(button.get_global_rect())
    for index in range(camera_buttons.get_child_count()):
        var camera_button: Control = camera_buttons.get_child(index)
        if camera_button.is_visible_in_tree():
            controls["camera_"+str(index)] = _rect_array(camera_button.get_global_rect())
    return {"snapshot":raw,"viewport":_rect_array(logical),"safe":_rect_array(safe),"hud":_rect_array(get_global_rect()),"controls":controls}

func _refresh_autosave_notice() -> void:
    if autosave_notice == null:
        return
    var warning := ""
    if is_instance_valid(board) and "autosave_warning" in board:
        warning = str(board.get("autosave_warning"))
    if warning == _last_autosave_warning:
        return
    _last_autosave_warning = warning
    autosave_notice.visible = not warning.is_empty()
    signal_label.visible = warning.is_empty() and not signal_label.text.is_empty()
    autosave_notice.tooltip_text = warning
    _layout_turn_status()

func _layout_turn_status() -> void:
    if turn_status == null or autosave_notice == null:
        return
    turn_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact_phone else Control.SIZE_FILL
    var width: float = 0.0 if compact_phone else 180.0
    if autosave_notice.visible:
        var font := autosave_notice.get_theme_font("font")
        var font_size := autosave_notice.get_theme_font_size("font_size")
        width = maxf(width,ceilf(font.get_string_size(Language.say(autosave_notice.text),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)+2.0)
    turn_status.custom_minimum_size.x = width

# An untrusted or incomplete snapshot must not select a viewer or
# manufacture a live turn by coercing strings/bools into faction IDs.
func _valid_view_authority(state: Dictionary) -> bool:
    return state.get("faction") is int and state["faction"] in [0,1] and state.get("winner") is int and state["winner"] in [-1,0,1] and state.get("units") is Array

func _clear_unavailable_projection() -> void:
    last_viewer = -1
    _refresh_signal({})
    faction_crest.texture = null
    turn_label.text = "ESTADO NO DISPONIBLE"
    turn_label.tooltip_text = "La partida no tiene una autoridad de turno válida."
    credits_label.text = ""
    weather_label.text = ""
    weather_label.tooltip_text = ""
    unit_panel.hide()
    unit_name.text = ""
    unit_stats.text = ""
    unit_panel.tooltip_text = ""
    idle_label.show()
    idle_label.text = "Acciones no disponibles"
    idle_label.tooltip_text = ""
    camp_action_button.hide()
    camp_action_button.disabled = true
    attack_target_button.hide()
    attack_target_button.disabled = true
    camp_confirm_button.hide()
    camp_confirm_button.disabled = true
    supply_button.hide()
    supply_button.disabled = true
    undo_button.hide()
    cargo_button.hide()
    end_turn_button.disabled = true
    end_turn_button.tooltip_text = "Estado de turno no válido"
    # Cancellation remains available; never silently discard a prepared order.
    order_panel.visible = not board.pending_order.is_empty()
    order_title.text = "ORDEN NO DISPONIBLE"
    order_detail.text = "Cancela la orden pendiente"
    order_detail.tooltip_text = ""

func _clear_order_advisory() -> void:
    if order_advisory != null:
        order_advisory.text = ""
        order_advisory.tooltip_text = ""
        order_advisory.hide()
        order_panel.tooltip_text = ""

# Only the exact pending order from the immediately refreshed public
# context may reuse the two already-computed presentation quotes.
func bind_order_advisory(order: Dictionary, move: Dictionary, attack: Dictionary) -> void:
    _clear_order_advisory()
    if board == null or not pending_order_available or order.is_empty() or not is_same(order,_advisory_order_ref) or not is_same(order,board.pending_order) or not is_same(board.state,_advisory_state_ref) or order!=_advisory_order_snapshot:
        return
    if not _valid_view_authority(board.state) or board.state["winner"]!=-1 or board.state["faction"]!=last_viewer or board.campaign_locked or board._ai_running or board.compare_mode or order.get("unit_id")!=board.selected_id:
        return
    var tint: Color = Chrome.GOLD
    if order.get("kind")=="move":
        if MoveRisk.valid_public_quote(move) and move.get("unit_id")==order["unit_id"] and move["to"]==order.get("cell"):
            order_advisory.text = "Riesgo teór. %d→%d · Cob +%d→+%d" % [move["threat_before"],move["threat_after"],move["cover_before"],move["cover_after"]]
            order_advisory.tooltip_text = move["headline"]+" · "+move["caveat"]
            if move["tier"] in ["higher","cover_down"]:
                tint = Color("#FF8981")
            elif move["tier"] in ["lower","cover_up"]:
                tint = Color("#81D8A6")
        else:
            order_advisory.text = "Riesgo sin estimación visible"
            order_advisory.tooltip_text = "No se dispone de una comparación pública válida. No garantiza seguridad."
    elif order.get("kind")=="attack" and CombatQuote.valid_public_quote(attack) and attack["attacker_id"]==order["unit_id"] and attack["defender_id"]==order.get("target_id"):
        order_advisory.text = "PV rival %d→%d · %s" % [attack["defender_hp"],attack["defender_after"],"Un solo uso" if attack["consumed"] else "Aliado ≥%d" % attack["attacker_after_min"]]
        order_advisory.tooltip_text = attack["explanation"]+" · "+attack["counter_note"]
    else:
        return
    order_advisory.add_theme_color_override("font_color",tint)
    order_panel.tooltip_text = order_advisory.tooltip_text
    order_advisory.show()

# Share the existing second line with the save warning. No extra map
# surface or touch targets, even when scores change during an AI phase.
func _refresh_signal(state: Dictionary) -> void:
    var facts: Dictionary = TurnReadout.strategic_header(state,bool(board.ai_enabled)) if state.has("control") else {}
    var summary := ""
    if facts.get("relay_visible",false):
        var own: int = 0 if bool(board.ai_enabled) else int(state["faction"])
        summary = "Tú %d · Rival %d · Meta %d" % [facts["signal"][own],facts["signal"][1-own],facts.signal_target]
    signal_label.text = summary
    signal_label.visible = not summary.is_empty() and not autosave_notice.visible
    objective_button.tooltip_text = facts.get("relay_text","Misión y objetivos") if not summary.is_empty() else "Misión y objetivos"

func refresh_from_board() -> void:
    _refresh_autosave_notice()
    pending_order_available=false
    _advisory_state_ref={}
    _advisory_order_ref={}
    _advisory_order_snapshot={}
    _clear_order_advisory()
    if board == null or faction_crest == null:
        return
    # While a turn is told, the battle as it was when it began: whose turn it
    # is, and the funds and the score that go with it.
    var told: bool = board.has_method("telling") and board.telling()
    var state: Dictionary = board.acting() if told else board.state
    if not _valid_view_authority(state):
        _clear_unavailable_projection()
        return
    _refresh_signal(state)
    var side: int = state["faction"]
    var viewer: int = 0 if bool(board.ai_enabled) else side
    var winner: int = state["winner"]
    var campaign_locked: bool = bool(board.get("campaign_locked"))
    var ai_running: bool = bool(board.get("_ai_running"))
    var control_locked: bool = campaign_locked or ai_running
    last_viewer = viewer
    faction_crest.texture = Factions.emblem_texture(
        # With several commands, the arms of the one on duty.
        Identity.index_for(Identity.key_for(state,side if Identity.Commands.present(state.get("economy")) else viewer)))
    var reading: Dictionary = TurnReadout.snapshot(
        state,str(board.selected_id),board.pending_order,bool(board.ai_enabled))
    turn_label.text = str(reading.get("title","TURNO"))
    turn_label.tooltip_text = str(reading.get("title","TURNO")) + " · " + str(reading.get("detail",""))
    var economy: Dictionary = state["economy"] if state.get("economy") is Dictionary else {}
    var credits: Array = economy["credits"] if economy.get("credits") is Array else []
    credits_label.text = (
        "%d CR." % credits[viewer]
        if credits.size() == 2 and credits[viewer] is int and credits[viewer] >= 0 else "")
    weather_label.text = Weather.label(Weather.from_state(state))
    weather_label.tooltip_text = "Clima actual de la batalla"

    var selected: Dictionary = {}
    for candidate in state.get("units",[]):
        if candidate is Dictionary and not str(board.selected_id).is_empty() and candidate.get("id") is String and candidate["id"] == str(board.selected_id) and candidate.get("faction") is int and candidate["faction"] == viewer and candidate.get("hp") is int and candidate["hp"] > 0:
            selected = candidate
            break
    var has_unit: bool = not selected.is_empty()
    unit_panel.visible = has_unit
    idle_label.visible = not has_unit
    match str(reading.get("state","")):
        "enemy":
            idle_label.text = "Turno rival · toca para adelantar" if told else "Turno rival · espera"
        "ally":
            idle_label.text = "Turno aliado · toca para adelantar" if told else "Turno aliado · espera"
        "finished":
            idle_label.text = "Batalla finalizada"
        "opening_finished":
            idle_label.text = "Apertura completada"
        "inactive":
            idle_label.text = "Acciones no disponibles"
        _:
            idle_label.text = "Selecciona una unidad para actuar"
    # The classic HUD already owns the board inspection cell. The 3D
    # map owns a separate cursor; never display an old 2D inspection there.
    idle_label.tooltip_text=""
    if not has_unit and str(reading.get("state",""))=="active" and not get_parent().has_method("tap_battle_cell"):
        var inspection:Dictionary=Report.camp_inspection(state,viewer,board.inspected_cell)
        if not inspection.is_empty():
            idle_label.text=Report.camp_inspection_label(inspection,viewer)
            idle_label.tooltip_text="Campamento · "+Identity.name_for(state,inspection["owner"])+" · "+idle_label.text
    if has_unit:
        var role: String = str(selected.get("role","line"))
        unit_name.text = Roles.label(role)
        var seat: int = Identity.seat_of(state,selected,viewer)
        if not Identity.Commands.same(state.get("economy"),selected,Identity.Commands.in_hand(state.get("economy"),viewer)):
            unit_name.text += " · ALIADO"
        var tint: Color = Identity.color_for(state,seat)
        if unit_icon.get("role") != role or unit_icon.get("faction_tint") != tint:
            unit_icon.call("configure",role,tint)
        var max_hp: int = maxi(int(selected["hp"]),int(Roles.PROFILES.get(role,Arsenal.profile(role)).get("hp",0)))
        unit_stats.text = "PV %d/%d  ·  ATQ %d  ·  DEF %d" % [
            int(selected.get("hp",0)),max_hp,int(selected.get("attack",0)),
            int(selected.get("defense",0))]
        unit_panel.tooltip_text = "VER FICHA COMPLETA: "+unit_name.text
        # U1: public role profile only; never private supplies or flags.
        var tactics: Dictionary = Tactics.for_unit(selected,bool(economy.get("modern",false)))
        for line in ["attack_text","range_text","moves_text"]:
            unit_panel.tooltip_text += "\n"+str(tactics.get(line,""))
        var service_text:String=TacticalHints.camp_service_summary(state,str(selected["id"]),viewer)
        if not service_text.is_empty():
            unit_stats.text += "\n"+service_text
            unit_panel.tooltip_text += "\n"+service_text
        var local_camp:Dictionary=Report.camp_inspection(state,viewer,selected["pos"])
        if not local_camp.is_empty():
            var camp_text:String=Report.camp_inspection_label(local_camp,viewer)
            unit_panel.tooltip_text+="\nCampamento de la casilla: "+camp_text
            # Do not grow the compact mobile card beyond its existing
            # service line. A service forecast retains visual priority.
            if service_text.is_empty():
                unit_stats.text+="\n"+camp_text
        # What a transport of one's own carries comes before anything else.
        var aboard: Array = selected["cargo"] if selected.get("cargo") is Array else []
        if not aboard.is_empty():
            service_text = "Lleva: "+", ".join(aboard.map(func(rider): return Roles.label(rider["role"])))
            unit_stats.text = unit_stats.text.get_slice("\n",0)+"\n"+service_text
            unit_panel.tooltip_text += "\n"+service_text
        if service_text.is_empty() and TacticalHints.BattleActions.Electronic.jammed(selected,state["units"]):
            service_text = "INTERFERIDO · no puede atacar"
            unit_stats.text = unit_stats.text.get_slice("\n",0)+"\n"+service_text
            unit_panel.tooltip_text += "\n"+TacticalHints.BattleActions.Electronic.NOTICE
        # The second line falls back to what this unit can hit and from how
        # far. Service and camp lines keep priority on the compact card.
        if service_text.is_empty() and local_camp.is_empty():
            unit_stats.text+="\n"+str(tactics.get("compact_text",""))
    var order: Dictionary = board.pending_order
    var kind: String = str(order.get("kind",""))
    var is_camp_order: bool=kind in ["deploy_camp","attack_camp"]
    # A nonempty unrecognized order must also be cancellable. Default to
    # an unavailable projection until its current public quote is valid.
    attack_target_button.hide()
    attack_target_button.disabled=true
    camp_confirm_button.visible=is_camp_order
    camp_confirm_button.disabled=true
    camp_confirm_button.tooltip_text="Orden no disponible. Cancela la selección."
    order_panel.visible = not order.is_empty()
    order_detail.tooltip_text=""
    if order_panel.visible:
        order_title.text = "ORDEN NO DISPONIBLE"
        order_detail.text = "Orden ya no disponible"
        var cell_value: Variant = order.get("cell")
        var unit_id: String = str(order.get("unit_id",""))
        # Pending data can outlive its actor, a handoff or a modal lock.
        # Keep cancellation available, but never project another actor's
        # forecast or coerce an untyped cell into a Vector2i.
        var own_context: bool = kind in ["move","attack","deploy_camp","attack_camp"] and winner == -1 and side == viewer and not control_locked and not bool(board.get("compare_mode")) and has_unit and unit_id == str(selected.get("id","")) and cell_value is Vector2i and state.get("terrain") is Array
        if own_context:
            own_context = Rules.inside(cell_value,state["terrain"])
        if own_context:
            var cell: Vector2i = cell_value
            # Publish an affirmative instruction only after the same
            # current public quote used by the board's order authority.
            if is_camp_order:
                var camp: Dictionary=TacticalHints.camp_intent(state,unit_id,cell)
                if not camp.is_empty() and camp.get("kind")==kind and camp.get("target_id")==order.get("target_id"):
                    pending_order_available=true
                    order_title.text="CONFIRMAR CONSTRUCCIÓN" if kind=="deploy_camp" else "CONFIRMAR ATQ. CAMP."
                    var detail: Dictionary=camp["details"]
                    order_detail.text="%s · %d cr." % [TacticalHints.Camps.EFFECTS[camp["target_id"]],int(detail["cost"])] if kind=="deploy_camp" else Report.camp_attack_readout(camp)
                    order_detail.tooltip_text=order_detail.text if kind=="deploy_camp" else "%s · -%d PV previstos" % [order_detail.text,int(detail["damage"])]
                    camp_confirm_button.disabled=false
                    camp_confirm_button.tooltip_text="Confirmar orden de campamento"
            elif kind=="attack":
                var uid:String=str(order.get("target_id",""))
                var attack_choices:Dictionary=board.attack_target_choices()
                var forecast:Dictionary=attack_choices.get(uid,{}) if not attack_choices.is_empty() else TacticalHints.attack_options(state,unit_id,cell).get(uid,{})
                if not forecast.is_empty():
                    pending_order_available=true
                    order_title.text="TOCA OTRA VEZ PARA ATACAR"
                    if not attack_choices.is_empty():
                        attack_target_button.show()
                        attack_target_button.disabled=false
                        order_title.text="ELIGE Y CONFIRMA"
                        var target_label:String=uid
                        for enemy in state["units"]:
                            if enemy.get("id")==uid:
                                target_label=Roles.label(str(enemy.get("role","")))
                                break
                        order_detail.text="%s · -%d PV" % [target_label,int(forecast["damage"])]
                        order_detail.tooltip_text="%s · Respuesta hasta %d PV · Toca la casilla otra vez para atacar." % [order_detail.text,int(forecast["counter_damage"])]
                    else:
                        order_detail.text="Daño %d PV · Respuesta hasta %d PV" % [int(forecast["damage"]),int(forecast["counter_damage"])]
            elif kind=="move":
                var hints:Dictionary=TacticalHints.for_unit(state,unit_id)
                if hints.get("moves",{}).has(cell):
                    pending_order_available=true
                    order_title.text="TOCA OTRA VEZ PARA MOVER"
                    order_detail.text="Casilla (%d,%d) · Coste %d" % [cell.x+1,cell.y+1,int(hints["moves"][cell])]
    if pending_order_available:
        _advisory_state_ref=state
        _advisory_order_ref=board.pending_order
        _advisory_order_snapshot=board.pending_order.duplicate(true)
    end_turn_button.disabled = (
        winner != -1 or control_locked or not order.is_empty() or
        not Identity.Commands.at_the_controls(state,bool(board.ai_enabled)))
    if winner != -1:
        end_turn_button.tooltip_text = "La batalla ha finalizado"
    elif campaign_locked:
        end_turn_button.tooltip_text = "Completa el paso de campaña antes de terminar el turno"
    elif ai_running:
        end_turn_button.tooltip_text = "Espera a que termine el turno rival"
    elif not order.is_empty():
        end_turn_button.tooltip_text = "Confirma o cancela la orden pendiente"
    elif not Identity.Commands.at_the_controls(state,bool(board.ai_enabled)):
        end_turn_button.tooltip_text = "Espera a que termine el turno rival"
    else:
        end_turn_button.tooltip_text = "Finalizar tu turno"
    supply_button.visible = has_unit and winner == -1 and not control_locked and bool(board.can_resupply_selected())
    supply_button.disabled = not supply_button.visible
    undo_button.visible = board.has_method("can_undo_move") and bool(board.can_undo_move())
    var cargo: Dictionary = board.cargo_action() if has_unit and not control_locked and board.has_method("cargo_action") else {}
    cargo_button.visible = not cargo.is_empty()
    cargo_button.text = cargo.get("text","")
    cargo_button.tooltip_text = cargo.get("tooltip","")

func set_map_tools_open(open: bool) -> void:
    _map_tools_open = open
    if map_tools_layer == null or map_tools_button == null:
        return
    map_tools_layer.visible = not _fold_map_tools or open
    map_tools_button.visible = _fold_map_tools
    map_tools_button.text = "MAPA ▴" if open else "MAPA ▾"
    map_tools_button.tooltip_text = "Ocultar minimapa y zoom" if open else "Mostrar minimapa y zoom"

func apply_safe_viewport_rect(safe_viewport: Rect2) -> bool:
    # Coordinates are in logical viewport space, not physical Android pixels.
    # The board stays full-size: only the floating HUD is inset.
    var parent_control := get_parent_control()
    if parent_control == null or not safe_viewport.position.is_finite() or not safe_viewport.size.is_finite() or not safe_viewport.has_area():
        return false
    var parent_transform: Transform2D = parent_control.get_global_transform_with_canvas()
    # Actual battle HUD parents are axis-aligned. Do not guess a rotated or
    # reflected transform or move controls into an invalid tiny rectangle.
    if not parent_transform.x.is_finite() or not parent_transform.y.is_finite() or not parent_transform.origin.is_finite():
        return false
    if absf(parent_transform.x.y) > 0.001 or absf(parent_transform.y.x) > 0.001 or parent_transform.x.x <= 0.0 or parent_transform.y.y <= 0.0:
        return false
    var inverse: Transform2D = parent_transform.affine_inverse()
    var local_start: Vector2 = inverse * safe_viewport.position
    var local_end: Vector2 = inverse * safe_viewport.end
    var available := Rect2(Vector2.ZERO,parent_control.size)
    var usable: Rect2 = available.intersection(Rect2(local_start,local_end-local_start))
    if usable.size.x < 560.0 or usable.size.y < 280.0:
        return false
    var previous: Rect2 = safe_parent_rect()
    _safe_hud_layout = true
    _safe_requested_viewport = safe_viewport
    _safe_requested_canvas = get_viewport_rect()
    # Absolute top-left anchors prevent a growing parent from expanding an
    # old inset HUD into the system bar before the next platform sample.
    set_anchors_preset(Control.PRESET_TOP_LEFT)
    position = usable.position
    size = usable.size
    reflow_for_size(usable.size)
    if not previous.is_equal_approx(get_rect()):
        safe_layout_changed.emit()
    return true

func safe_parent_rect() -> Rect2:
    return get_rect() if _safe_hud_layout else Rect2()

func _on_safe_parent_rect_changed() -> void:
    if not _safe_hud_layout or _safe_parent_reflow_queued:
        return
    _safe_parent_reflow_queued = true
    call_deferred("_reflow_safe_parent_rect")

func _reflow_safe_parent_rect() -> void:
    _safe_parent_reflow_queued = false
    if _safe_hud_layout:
        var logical: Rect2 = get_viewport_rect()
        if logical != _safe_requested_canvas:
            # Keep provisional geometry separate from measured receipts.
            _last_safe_signature = ""
            _last_safe_geometry_receipt = ""
            _safe_poll_remaining = 0.0
            var provisional: Rect2 = MobileSafeRect.rebase_logical(_safe_requested_viewport,_safe_requested_canvas,logical)
            if provisional.has_area():
                apply_safe_viewport_rect(provisional)
        else:
            # Only the parent allocation changed, not the logical canvas.
            apply_safe_viewport_rect(_safe_requested_viewport)

func clear_safe_viewport_rect() -> void:
    var was_active: bool = _safe_hud_layout
    _safe_hud_layout = false
    _safe_requested_viewport = Rect2()
    _safe_requested_canvas = Rect2()
    _last_safe_signature = ""
    _last_safe_geometry_receipt = ""
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    reflow_for_size(size)
    if was_active:
        safe_layout_changed.emit()

# The places for the card of the chosen unit, the usual one first: bottom
# left, under what stands at the top left, and bottom middle. Only those that
# leave every button and the order notice clear.
func unit_card_seats(top: float) -> Array[Rect2]:
    # Its usual size, never its minimum: a text that has not been drawn yet
    # asks for one line per letter.
    var home := Rect2(_card_home.position.x,size.y+_card_home.position.y,_card_home.size.x,_card_home.size.y)
    var seats: Array[Rect2] = [home]
    var notice: Rect2 = order_panel.get_rect()
    if not radar_panel.visible:
        var high := Rect2(Vector2(home.position.x,top),home.size)
        if high.intersects(notice): # Narrow screens: under the notice.
            high.position.y = notice.end.y+9.0
        seats.append(high)
    var actions: float = minf(cargo_button.offset_left,supply_button.offset_left)
    seats.append(Rect2(Vector2(size.x+actions-9.0-home.size.x,home.position.y),home.size))
    for i in range(seats.size()-1,0,-1):
        if seats[i].intersects(home) or seats[i].intersects(notice):
            seats.remove_at(i)
    return seats

func seat_unit_card(seat: Rect2) -> void:
    _card_seat = seat
    # What does not fit goes towards the middle of the screen: at the top it
    # must not cover whose turn it is.
    if seat.position.y < size.y*0.5:
        unit_panel.grow_vertical = Control.GROW_DIRECTION_END
        _corner(unit_panel,Control.PRESET_TOP_LEFT,seat.position.x,seat.position.y,seat.end.x,seat.end.y)
    else:
        unit_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
        _corner(unit_panel,Control.PRESET_BOTTOM_LEFT,seat.position.x,seat.position.y-size.y,seat.end.x,seat.end.y-size.y)

func reflow_for_size(viewport: Vector2) -> void:
    if top_bar == null:
        return
    if _safe_hud_layout:
        viewport = size
    compact_phone = viewport.x < 980.0 or viewport.y < 530.0
    var tiny: bool = ViewMode.small_letters(compact_phone)
    game_label.visible = not compact_phone
    weather_label.add_theme_font_size_override("font_size",11 if tiny else 14)
    turn_label.add_theme_font_size_override("font_size",12 if tiny else 15)
    signal_label.add_theme_font_size_override("font_size",11 if tiny else 13)
    # A clipped label has no intrinsic width. The old compact row hid the
    # only expanding sibling (game_label), collapsing the turn title.
    turn_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    turn_label.custom_minimum_size.x = 0.0
    _layout_turn_status()
    turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
    idle_label.clip_text = true
    idle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    faction_crest.custom_minimum_size = (
        Vector2(28,28) if compact_phone else Vector2(37,37))
    credits_label.add_theme_font_size_override(
        "font_size",11 if tiny else 14)
    radar.custom_minimum_size = Vector2.ZERO
    if compact_phone:
        # Use the actual themed button minimum, not just the nominal 44px
        # touch target (Godot 4.3 measured a 56px row in native QA).
        camera_buttons.vertical = false
        var camera_height: float = 45.0
        for child in camera_buttons.get_children():
            if child is Control:
                camera_height = maxf(camera_height,child.get_combined_minimum_size().y)
        # The bottom card starts at viewport.y - 102. Reserve two 9px gaps
        # and the complete camera row before allocating minimap space.
        var radar_bottom: float = clampf(viewport.y - 120.0 - camera_height, 97.0, 145.0)
        _corner(radar_panel,Control.PRESET_TOP_LEFT,9,61,150,radar_bottom)
        _corner(camera_buttons,Control.PRESET_TOP_LEFT,9,radar_bottom+9.0,155,radar_bottom+9.0+camera_height)
        # Larger letters need a wider card to keep its two lines.
        _corner(unit_panel,Control.PRESET_BOTTOM_LEFT,9,-102,minf(273.0 if tiny else 330.0,viewport.x - 198.0),-9)
        _corner(idle_label,Control.PRESET_BOTTOM_LEFT,12,-38,240,-9)
        _corner(order_panel,Control.PRESET_CENTER_TOP,-155,66,155,118)
        if viewport.x < 650.0:
            # Keep the order notice to the right of the minimap, not over it.
            _corner(order_panel,Control.PRESET_TOP_RIGHT,-320,66,-9,118)
        _corner(end_turn_button,Control.PRESET_BOTTOM_RIGHT,-193,-67,-9,-9)
        _corner(undo_button,Control.PRESET_BOTTOM_RIGHT,-193,-198 if viewport.x < 650.0 else -121,-9,-154 if viewport.x < 650.0 else -77)
        if viewport.x < 650.0:
            # On exceptionally narrow horizontal windows the supply button
            # would collide with the unit card. Stack it above End Turn.
            _corner(supply_button,Control.PRESET_BOTTOM_RIGHT,-183,-146,-9,-86)
            _corner(cargo_button,Control.PRESET_BOTTOM_RIGHT,-392,-162,-196,-110)
        else:
            _corner(supply_button,Control.PRESET_BOTTOM_RIGHT,-358,-70,-205,-10)
            _corner(cargo_button,Control.PRESET_BOTTOM_RIGHT,-425,-126,-205,-77)
        unit_icon.custom_minimum_size = Vector2(52,52)
        unit_name.add_theme_font_size_override("font_size",13 if tiny else 15)
        unit_stats.add_theme_font_size_override("font_size",11 if tiny else 13)
        order_title.add_theme_font_size_override("font_size",12 if tiny else 14)
        order_detail.add_theme_font_size_override("font_size",11 if tiny else 13)
    else:
        _corner(radar_panel,Control.PRESET_TOP_LEFT,10,65,188,178)
        camera_buttons.vertical = true
        _corner(camera_buttons,Control.PRESET_TOP_LEFT,10,186,55,333)
        _corner(unit_panel,Control.PRESET_BOTTOM_LEFT,10,-103,332,-12)
        _corner(idle_label,Control.PRESET_BOTTOM_LEFT,12,-42,325,-11)
        _corner(order_panel,Control.PRESET_CENTER_TOP,-190,70,190,127)
        _corner(end_turn_button,Control.PRESET_BOTTOM_RIGHT,-205,-74,-11,-12)
        _corner(undo_button,Control.PRESET_BOTTOM_RIGHT,-205,-128,-11,-84)
        _corner(supply_button,Control.PRESET_BOTTOM_RIGHT,-378,-78,-217,-12)
        _corner(cargo_button,Control.PRESET_BOTTOM_RIGHT,-447,-136,-217,-84)
        unit_icon.custom_minimum_size = Vector2(65,65)
        unit_name.add_theme_font_size_override("font_size",15)
        unit_stats.add_theme_font_size_override("font_size",14)
        order_title.add_theme_font_size_override("font_size",14)
        order_detail.add_theme_font_size_override("font_size",13)
    unit_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
    _card_home = Rect2(unit_panel.offset_left,unit_panel.offset_top,unit_panel.offset_right-unit_panel.offset_left,unit_panel.offset_bottom-unit_panel.offset_top)
    _card_seat = Rect2()
