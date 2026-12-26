extends PanelContainer
class_name TarvokaCommandMenu

const SafeMenuExtent = preload("res://scripts/ui/MenuSafeLayout.gd")

signal close_requested
signal save_requested
signal save_elsewhere_requested
signal load_requested
signal new_battle_requested
signal campaign_requested
signal home_requested
signal surrender_requested
signal objectives_requested
signal battery_requested
signal ai_speed_requested
signal minimap_requested
signal full_screen_requested
signal ranges_requested
signal fps_requested
signal graphics_changed(key: String)
signal inspect_unit_requested(unit_id: String)
signal purchase_requested(role: String)

const Evolution = preload("res://scripts/core/UnitEvolution.gd")
const Progress = preload("res://scripts/core/FacilityProgression.gd")
const Powers = preload("res://scripts/core/CommanderPowers.gd")
var evolution_body: VBoxContainer
var confirm_row: HBoxContainer
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const BattleReport = preload("res://scripts/ui/BattleReport.gd")
const UnitIcon = preload("res://scripts/ui/UnitArtIcon.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const CompareData = preload("res://scripts/ui/UnitComparisonData.gd")
const CompareView = preload("res://scripts/ui/UnitComparisonView.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Backplate = preload("res://scripts/ui/GameUiBackdrop.gd")
const SettingsScreen = preload("res://scripts/ui/SettingsHomeScreen.gd")
var graphics_buttons: Dictionary = {}
const CommanderStrip = preload("res://scripts/ui/CommanderIdentityStrip.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const MiniMap = preload("res://scripts/ui/BattleMinimap.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")
const StatBars = preload("res://scripts/ui/UnitStatBars.gd")
const ShopSheet = preload("res://scripts/ui/UnitShopSheet.gd")
const BattleViewMode = preload("res://scripts/ui/BattleViewMode.gd")
# Full view of the unit chosen in the simple shop.
var shop_sheet: VBoxContainer
var _status_card: PanelContainer
var _close_button: Button

var board: Control
var minimap_enabled := false
var tabs: TabContainer
var info_label: Label
var battle_body: VBoxContainer
var army_body: VBoxContainer
var production_body: VBoxContainer
var settings_body: VBoxContainer
var _cached_signature := -1
var _cached_state:Dictionary={}
var _last_main_summary_key:Variant=null
var _catalog_revision:int=0
var _pending_scroll_restore:Dictionary={}
var selected_catalog_role := ""
var comparison_catalog_role := ""
var production_site_key := ""
var comparison_preview: Control
var battle_columns: BoxContainer
var settings_columns: BoxContainer
var settings_buttons: Dictionary = {}
var operational_values: Dictionary = {}
var army_columns: BoxContainer
var army_list_body: VBoxContainer
var army_details_body: VBoxContainer
var army_selected_id := ""
var army_filter_picker: OptionButton
var army_filter_index := 0
var army_roster_units: Array[Dictionary] = []
var army_row_nodes: Dictionary = {}
var army_filter_empty: Label
var army_stats_grid: GridContainer
var army_stat_cells: Array[PanelContainer] = []
var army_list_scroll: ScrollContainer
var production_columns: BoxContainer
var production_list_body: VBoxContainer
var production_list_scroll: ScrollContainer
var production_purchase_buttons: Dictionary = {}
var production_site_picker: OptionButton
var production_air_link: Button
var production_site_positions: Array[Vector2i] = []
var production_filter_picker: OptionButton
var production_filter_index := 0
var production_list_rows: Dictionary = {}
var production_candidates: Dictionary = {}
var production_funds_label: Label
var production_status_label: Label
var production_selection_label: Label
var production_available_count := 0
var production_confirm_dialog: ConfirmationDialog
var pending_production_role := ""
# Bind confirmation to the exact board, state and installation that were
# quoted, not whatever selection happens to exist when the dialog closes.
var _production_quote: Dictionary = {}
var production_header_crest: TextureRect
var production_compare_scroll: ScrollContainer
# Direct purchase from a building (Edwin, 20-dic): only that building's
# catalog, without the Batalla/Ejército/Ajustes tabs or the A/B comparator.
var site_mode := false
# Edwin (21-dic): the purchase catalog is the same simple one everywhere
# (also Produccion from the command menu): graphical bars and PRODUCIR,
# no A/B comparator. The comparator is kept behind this flag.
var simple_catalog := true
var _stat_caps := {}
var production_empty_filter: Label
var _tab_transition: Tween
var command_buttons: Dictionary = {}
var command_grid: GridContainer
var command_extras: VBoxContainer
var command_more_button: Button
var command_map: Control
var command_commander_strip: Control
var command_detail_label: Label
var command_overview_title: Label
var command_confirm_exit: ConfirmationDialog
var _exit_quote:Dictionary={}
var surrender_confirm_dialog: ConfirmationDialog
var _surrender_quote: Dictionary = {}
var command_compact := false
var _show_extra_commands := false
var _command_header_title: Label

# Full-screen, legible controller on phone and tablet. Hidden during combat;
# the map receives all touches until the player explicitly opens the drawer.
func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var background := StyleBoxFlat.new()
    background.bg_color = Color("#0A1928")
    background.border_color = Chrome.EDGE_BRIGHT
    background.border_width_top = 3
    background.content_margin_left = 14
    background.content_margin_right = 14
    background.content_margin_top = 10
    background.content_margin_bottom = 10
    add_theme_stylebox_override("panel",background)
    var backdrop := Backplate.new()
    backdrop.mode = "command"
    add_child(backdrop)
    var column := VBoxContainer.new()
    column.size_flags_vertical = Control.SIZE_EXPAND_FILL
    column.add_theme_constant_override("separation",9)
    add_child(column)

    var header := HBoxContainer.new()
    column.add_child(header)
    var title := Label.new()
    title.text = "TARVOKA  /  CENTRO DE MANDO"
    _command_header_title = title
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    title.add_theme_font_size_override("font_size",25)
    title.add_theme_color_override("font_color",Color("#F1D58C"))
    header.add_child(title)
    var close := Button.new()
    close.text = "REANUDAR"
    _close_button = close
    close.custom_minimum_size = Vector2(130,48)
    close.pressed.connect(func(): close_requested.emit())
    header.add_child(close)
    Chrome.emphasize(close,"secondary")

    info_label = Label.new()
    info_label.add_theme_color_override("font_color",Color("#BED2DF"))
    info_label.add_theme_font_size_override("font_size",15)
    info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    var status_card := PanelContainer.new()
    status_card.add_theme_stylebox_override("panel",Chrome.box_style(Color("#152D3F"),Chrome.EDGE,8,9))
    column.add_child(status_card)
    status_card.add_child(info_label)
    _status_card = status_card

    tabs = TabContainer.new()
    tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
    tabs.add_theme_font_size_override("font_size",17)
    column.add_child(tabs)
    battle_body = _add_page("Batalla")
    army_body = _add_page("Ejército")
    production_body = _add_page("Producción")
    settings_body = _add_page("Ajustes")
    tabs.tab_changed.connect(_on_tab_changed)
    command_confirm_exit = ConfirmationDialog.new()
    command_confirm_exit.title = "Volver al menú principal"
    command_confirm_exit.dialog_text = (
        "¿Abandonar la batalla actual? El progreso no guardado puede perderse. "
        + "La partida únicamente se conservará si ya fue guardada.")
    Chrome.style_confirmation(command_confirm_exit,"Salir al menú","Cancelar","danger")
    command_confirm_exit.dialog_hide_on_ok=false
    command_confirm_exit.confirmed.connect(_confirm_exit)
    command_confirm_exit.canceled.connect(_discard_exit_quote)
    command_confirm_exit.visibility_changed.connect(_on_exit_visibility_changed)
    add_child(command_confirm_exit)
    surrender_confirm_dialog = ConfirmationDialog.new()
    surrender_confirm_dialog.title = "Rendirse"
    surrender_confirm_dialog.dialog_text = "La batalla termina ahora y cuenta como derrota. Esta decisión no se puede deshacer."
    Chrome.style_confirmation(surrender_confirm_dialog,"Rendirme","Seguir luchando","danger")
    surrender_confirm_dialog.confirmed.connect(_confirm_surrender)
    surrender_confirm_dialog.canceled.connect(func(): _surrender_quote = {})
    add_child(surrender_confirm_dialog)
    production_confirm_dialog = ConfirmationDialog.new()
    production_confirm_dialog.title = "Confirmar producción"
    Chrome.style_confirmation(production_confirm_dialog,"Producir unidad","Cancelar")
    # Godot AcceptDialog normally hides before emitting confirmed. Keep
    # it visible until our single-use handler consumes the live quote.
    production_confirm_dialog.dialog_hide_on_ok=false
    production_confirm_dialog.confirmed.connect(_confirm_production)
    production_confirm_dialog.canceled.connect(_discard_production_quote)
    production_confirm_dialog.visibility_changed.connect(_on_production_dialog_visibility_changed)
    add_child(production_confirm_dialog)
    visibility_changed.connect(_on_command_visibility_changed)
    get_viewport().size_changed.connect(_reflow)
    hide()

# A restrained 160ms content transition makes navigation feel more fluid,
# but keeps every button interactive and is skipped in battery-saver mode.
func _on_tab_changed(_index: int) -> void:
    _cancel_evolution()
    if tabs == null or not is_visible_in_tree():
        return
    _pending_scroll_restore={}
    if _index!=0:
        _discard_exit_quote()
    if _index!=2:
        _discard_production_quote()
    if _tab_transition != null and _tab_transition.is_running():
        _tab_transition.kill()
    for page in tabs.get_children():
        if page is Control:
            page.modulate.a = 1.0
    var page: Control = tabs.get_current_tab_control()
    if page == null or (board != null and bool(board.battery_saver)):
        return
    page.modulate.a = 0.84
    _tab_transition = create_tween()
    _tab_transition.tween_property(page,"modulate:a",1.0,0.16).set_trans(
        Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _add_page(name: String) -> VBoxContainer:
    var scroll := ScrollContainer.new()
    scroll.name = name
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    tabs.add_child(scroll)
    var margin := MarginContainer.new()
    for edge in ["margin_left","margin_right","margin_top","margin_bottom"]:
        margin.add_theme_constant_override(edge,10)
    margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.add_child(margin)
    var body := VBoxContainer.new()
    body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    body.add_theme_constant_override("separation",9)
    margin.add_child(body)
    return body

func _clear(body: VBoxContainer) -> void:
    for child in body.get_children():
        body.remove_child(child)
        child.queue_free()

# Two adjacent mission surfaces, rather than one full-width list of controls.
# The root is still the original scrolling tab; no commands or callbacks are
# duplicated, so landscape phones remain functional at smaller densities.
func _dashboard_columns(parent: VBoxContainer, title: String) -> Dictionary:
    var rail := BoxContainer.new()
    rail.name = title
    rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    rail.add_theme_constant_override("separation",12)
    parent.add_child(rail)
    var sections: Array[VBoxContainer] = []
    for i in range(2):
        var panel := PanelContainer.new()
        panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        panel.size_flags_stretch_ratio = 1.08 if i == 0 else 0.92
        panel.add_theme_stylebox_override("panel",Chrome.box_style(
            Color("#102638") if i == 0 else Color("#0B2132"),
            Chrome.EDGE if i == 0 else Chrome.EDGE_BRIGHT,8,10))
        rail.add_child(panel)
        var section := VBoxContainer.new()
        section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        section.add_theme_constant_override("separation",8)
        panel.add_child(section)
        sections.append(section)
    return {"rail":rail,"left":sections[0],"right":sections[1]}

func _operational_tile(parent: GridContainer, heading: String, value: String, tint: Color) -> Label:
    var card := PanelContainer.new()
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    card.add_theme_stylebox_override("panel",Chrome.box_style(Color("#0C2232"),Chrome.EDGE,7,6))
    parent.add_child(card)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation",2)
    card.add_child(column)
    var name := Label.new()
    name.text = heading
    name.add_theme_color_override("font_color",Chrome.MUTED)
    name.add_theme_font_size_override("font_size",13)
    column.add_child(name)
    var number := Label.new()
    number.text = value
    number.add_theme_color_override("font_color",tint)
    number.add_theme_font_size_override("font_size",24)
    column.add_child(number)
    return number

func _toggle_graphics(key: String) -> void:
    SettingsScreen.GraphicsPrefs.set_enabled(key,not SettingsScreen.GraphicsPrefs.enabled(key))
    graphics_changed.emit(key)
    refresh_settings_controls()

func refresh_settings_controls() -> void:
    # Keep toggle labels in sync without rebuilding the entire scroll view
    # after each press. The existing preferences remain saved by Main.gd.
    if board == null or settings_buttons.is_empty():
        return
    if settings_buttons.has("ranges"):
        settings_buttons["ranges"].text = "Alcances en el mapa: %s" % ("visibles" if BattleViewMode.ranges() else "ocultos")
    if settings_buttons.has("fps"):
        settings_buttons["fps"].text = "Medidor de FPS: %s" % ("activado" if BattleViewMode.fps() else "desactivado")
    for key in graphics_buttons:
        var names: Array = SettingsScreen.GRAPHICS_LABELS[key]
        graphics_buttons[key].text = "%s: %s" % [str(names[0]).left(1)+str(names[0]).substr(1).to_lower().replace("3d","3D"),str(names[1] if SettingsScreen.GraphicsPrefs.enabled(key) else names[2]).to_lower()]
    if settings_buttons.has("battery"):
        settings_buttons["battery"].text = "Ahorro de batería: %s" % (
            "activado" if bool(board.battery_saver) else "desactivado")
    if settings_buttons.has("ai_speed"):
        settings_buttons["ai_speed"].text = "Turno enemigo: %s" % ("detallado" if bool(board.ai_detailed) else "rápido")
    if settings_buttons.has("full_screen"):
        settings_buttons["full_screen"].text = "Batalla: %s" % (
            "pantalla completa" if BattleViewMode.full_screen() else "con paneles")
    if settings_buttons.has("minimap"):
        settings_buttons["minimap"].text = "Minimapa: %s" % (
            "visible" if minimap_enabled else "oculto")

func _heading(body: VBoxContainer, content: String) -> void:
    var label := Label.new()
    label.text = content
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    Chrome.section(label)
    body.add_child(label)

func _description(body: Container, content: String) -> void:
    var label := Label.new()
    label.text = content
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size",16)
    label.add_theme_color_override("font_color",Color("#D5E0E7"))
    body.add_child(label)

func _action(body: Container, name: String, callable: Callable, enabled: bool = true) -> Button:
    var button := Button.new()
    button.text = name
    button.custom_minimum_size.y = 48
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.alignment = HORIZONTAL_ALIGNMENT_LEFT
    button.disabled = not enabled
    if enabled and callable.is_valid():
        button.pressed.connect(callable)
    body.add_child(button)
    if name.begins_with("Radar") or name.begins_with("Comprar") or name.begins_with("Volver al mapa"):
        Chrome.emphasize(button,"primary")
    elif name.begins_with("Preparar escaramuza"):
        Chrome.emphasize(button,"success")
    return button

# A nested scroll leaves both the catalog and the dossier visible at
# 1280x720; narrow horizontal Android devices can use the same layout.
func _domain_label(value: String) -> String:
    match value:
        "ground":
            return "Tierra"
        "air":
            return "Aire"
        "naval":
            return "Mar"
    return value

func _installation_label(value: String) -> String:
    match value:
        "factory":
            return "Cuartel"
        "armor_plant":
            return "Taller de Blindados"
        "artillery_depot":
            return "Depósito de artillería"
        "drone_center":
            return "Centro de drones"
        "airbase":
            return "Base aérea"
        "shipyard":
            return "Astillero"
        "city":
            return "Ciudad"
    return value

func _catalog_scroll(parent: VBoxContainer, title: String) -> VBoxContainer:
    _heading(parent,title)
    var scroller := ScrollContainer.new()
    scroller.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroller.custom_minimum_size.y = 310
    scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    parent.add_child(scroller)
    var content := VBoxContainer.new()
    content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    content.add_theme_constant_override("separation",6)
    scroller.add_child(content)
    if title.begins_with("UNIDADES"):
        army_list_scroll = scroller
    elif title.begins_with("CATÁLOGO"):
        production_list_scroll = scroller
    return content

# The roster and detail lookup must use identical identity and ownership.
# Count IDs before filtering sides so a conflicting hostile row cannot
# impersonate an allied unit or overwrite its native card.
static func _owned_army(state: Dictionary, viewer: int) -> Array[Dictionary]:
    return Navigation.public_friendly_rows(state,viewer)

static func _army_pending(unit: Dictionary) -> bool:
    return unit.get("moved",false) is bool and unit.get("acted") is bool and not unit["acted"]

static func _army_action_status(unit: Dictionary) -> String:
    if not unit.get("moved",false) is bool or not unit.get("acted") is bool:
        return "ACCIONES NO DISPONIBLES"
    return "SIN ACTUAR" if not unit["acted"] else "ACTUÓ"

func _army_viewer() -> int:
    if not is_instance_valid(board):
        return -1
    if board.ai_enabled:
        return 0
    var side: Variant = board.state.get("faction")
    return side if side is int and side in [0,1] else -1

func _army_row(unit: Dictionary, viewer: int) -> void:
    var uid: String = str(unit.get("id",""))
    var role: String = str(unit.get("role",""))
    var card := PanelContainer.new()
    card.name = "Unidad_" + uid.replace(":","_")
    card.add_theme_stylebox_override("panel",Chrome.box_style(
        Color("#102638"),Chrome.EDGE,7,5))
    army_list_body.add_child(card)
    army_row_nodes[uid] = card
    var body := HBoxContainer.new()
    body.add_theme_constant_override("separation",7)
    card.add_child(body)
    var icon := UnitIcon.new()
    icon.custom_minimum_size = Vector2(54,54)
    body.add_child(icon)
    icon.configure(role,Identity.color_for(board.state,viewer))
    var caption := VBoxContainer.new()
    caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    caption.add_theme_constant_override("separation",2)
    body.add_child(caption)
    var name := Label.new()
    name.text = "%s · %s" % [uid,Roles.label(role)]
    name.add_theme_color_override("font_color",Chrome.TEXT)
    name.add_theme_font_size_override("font_size",14)
    name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    caption.add_child(name)
    var status := Label.new()
    var supply_notice: String = Logistics.alert(unit)
    var damaged: bool = int(unit.get("hp",0)) <= 5
    var attention: bool = damaged or not supply_notice.is_empty()
    status.text = "%d PV · %s" % [
        int(unit.get("hp",0)),
        _army_action_status(unit)]
    if attention:
        status.text += " · REVISAR"
    status.add_theme_color_override("font_color",
        Chrome.RED if attention else (
        Chrome.GOLD if not bool(unit.get("acted",true)) else Chrome.MUTED))
    status.add_theme_font_size_override("font_size",13)
    caption.add_child(status)
    var actions := VBoxContainer.new()
    actions.add_theme_constant_override("separation",4)
    body.add_child(actions)
    var dossier := _action(actions,"Ficha",_catalog_callback(func(): _select_army_unit(uid),1,card))
    dossier.custom_minimum_size = Vector2(78,44)
    var locate := _action(actions,"Mapa",_catalog_callback(func(): inspect_unit_requested.emit(uid),1,card),_may_locate_unit())
    locate.custom_minimum_size = Vector2(78,44)

func _select_army_unit(uid: String) -> void:
    if board == null or army_details_body == null:
        return
    var viewer: int = _army_viewer()
    var selected: Dictionary = {}
    for unit in _owned_army(board.state,viewer):
        if unit["id"] == uid:
            selected = unit
            break
    if selected.is_empty():
        return
    army_selected_id = uid
    _clear(army_details_body)
    _heading(army_details_body,"FICHA DE UNIDAD")
    var heading := HBoxContainer.new()
    heading.add_theme_constant_override("separation",10)
    army_details_body.add_child(heading)
    var icon := UnitIcon.new()
    icon.custom_minimum_size = Vector2(92,92)
    heading.add_child(icon)
    icon.configure(str(selected.get("role","")),Identity.color_for(board.state,viewer))
    var text_column := VBoxContainer.new()
    text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    heading.add_child(text_column)
    _description(text_column,"%s · %s" % [uid,Roles.label(str(selected.get("role","")))])
    _description(text_column,"Dominio: %s" % _domain_label(str(Domains.domain(selected))))
    # U1: same rule-derived lines as the production list and the dossier.
    var economy_state: Variant = board.state.get("economy")
    var tactical: Dictionary = Tactics.for_unit(selected,economy_state is Dictionary and bool(economy_state.get("modern",false)))
    for key in ["attack_text","range_text","moves_text"]:
        if tactical.get(key) is String:
            _description(text_column,str(tactical[key]))
    var stats := GridContainer.new()
    army_stats_grid = stats
    army_stat_cells.clear()
    stats.name = "EstadisticasUnidades"
    stats.columns = 2
    stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    stats.add_theme_constant_override("h_separation",8)
    stats.add_theme_constant_override("v_separation",8)
    army_details_body.add_child(stats)
    # Each attribute owns a real width so Godot cannot wrap stat labels into
    # a vertical column on Android's smaller landscape canvases.
    for item in [
        ["VIDA",int(selected.get("hp",0))],
        ["ATAQUE",int(selected.get("attack",0))],
        ["DEFENSA",int(selected.get("defense",0))],
        ["MOVIMIENTO",int(selected.get("move_points",0))],
        ["ALCANCE MÍN.",int(selected.get("attack_min_range",1))],
        ["ALCANCE MÁX.",int(selected.get("attack_range",1))]
    ]:
        var cell := PanelContainer.new()
        cell.custom_minimum_size.x = 110 if command_compact else 190
        army_stat_cells.append(cell)
        cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        cell.add_theme_stylebox_override("panel",Chrome.box_style(
            Color("#0C2535"),Chrome.EDGE,6,5))
        stats.add_child(cell)
        var line := HBoxContainer.new()
        line.add_theme_constant_override("separation",6)
        cell.add_child(line)
        var title := Label.new()
        title.text = str(item[0])
        title.autowrap_mode = TextServer.AUTOWRAP_OFF
        title.clip_text = true
        title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        title.add_theme_font_size_override("font_size",13)
        title.add_theme_color_override("font_color",Chrome.MUTED)
        line.add_child(title)
        var number := Label.new()
        number.text = "%d" % int(item[1])
        number.custom_minimum_size.x = 26
        number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        number.add_theme_font_size_override("font_size",18)
        number.add_theme_color_override("font_color",Chrome.GOLD)
        line.add_child(number)
    if selected.has("fuel"):
        _description(army_details_body,"Combustible: %d" % int(selected["fuel"]))
    if selected.has("ammo"):
        _description(army_details_body,"Munición: %d" % int(selected["ammo"]))
    var logistical_alert: String = Logistics.alert(selected)
    if not logistical_alert.is_empty():
        _description(army_details_body,"ATENCIÓN · " + logistical_alert)
    if not selected.get("moved",false) is bool or not selected.get("acted") is bool:
        _description(army_details_body,"ACCIONES NO DISPONIBLES")
    else:
        _description(army_details_body,"Movimiento: %s · Ataque: %s" % [
            "usado" if selected.get("moved",false) else "sin usar",
            "usado" if selected["acted"] else "sin usar"
        ])
    var locate:Button=_action(army_details_body,"LOCALIZAR EN EL MAPA",Callable(),_may_locate_unit())
    if not locate.disabled:
        locate.pressed.connect(_catalog_callback(func(): inspect_unit_requested.emit(uid),1,locate))

func _unit_action(body: VBoxContainer, role: String, label_text: String, action: Callable, enabled: bool = true, faction: int = 0) -> void:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation",8)
    row.custom_minimum_size.y = 66
    body.add_child(row)
    var portrait := UnitIcon.new()
    portrait.custom_minimum_size = Vector2(62,62)
    row.add_child(portrait)
    portrait.configure(role,Identity.color_for(board.state,clampi(faction,0,1)))
    _action(row,label_text,action,enabled)

# A row detached during refresh remains alive until queue_free is
# processed. Never interpret its callback against a new site or roster.
func _catalog_action_current(revision:int,tab:int,source:Control)->bool:
    return revision==_catalog_revision and is_instance_valid(source) and source.is_visible_in_tree() and is_visible_in_tree() and tabs.current_tab==tab and is_instance_valid(board) and is_same(board.state,_cached_state) and _live_signature()==_cached_signature

func _catalog_callback(action:Callable,tab:int,source:Control)->Callable:
    var revision:int=_catalog_revision
    return func():
        if _catalog_action_current(revision,tab,source):
            action.call()

func _shop_comparator(shop_summary: VBoxContainer) -> void:
    _heading(shop_summary,"COMPARADOR A / B")
    production_selection_label = Label.new()
    production_selection_label.name = "ComparacionSeleccionActual"
    production_selection_label.add_theme_color_override("font_color",Chrome.MUTED)
    production_selection_label.add_theme_font_size_override("font_size",13)
    production_selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    shop_summary.add_child(production_selection_label)
    var preview_scroll := ScrollContainer.new()
    production_compare_scroll = preview_scroll
    preview_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    preview_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    preview_scroll.custom_minimum_size.y = 330
    preview_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    shop_summary.add_child(preview_scroll)
    comparison_preview = CompareView.new()
    comparison_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    preview_scroll.add_child(comparison_preview)
    _update_comparison_preview()
    _description(shop_summary,"A: ficha principal · B: comparación opcional.")

func _production_unit_row(role: String, viewer: int) -> void:
    var record: Dictionary = _production_candidate(role,viewer)
    if record.is_empty() or production_list_body == null:
        return
    if _simple_shop():
        _simple_unit_row(role,record,viewer)
        return
    var available: bool = bool(record.get("available",false))
    var card := PanelContainer.new()
    card.name = "Produce_" + role
    card.add_theme_stylebox_override("panel",Chrome.box_style(
        Color("#122A3A"),Chrome.EDGE if available else Color("#344B59"),7,7))
    production_list_body.add_child(card)
    production_list_rows[role] = card
    production_candidates[role] = record.duplicate(true)
    var stack := VBoxContainer.new()
    stack.add_theme_constant_override("separation",5)
    card.add_child(stack)
    var top := HBoxContainer.new()
    top.add_theme_constant_override("separation",7)
    stack.add_child(top)
    var portrait := UnitIcon.new()
    portrait.custom_minimum_size = Vector2(58,58)
    top.add_child(portrait)
    portrait.configure(role,Identity.color_for(board.state,viewer))
    var details := VBoxContainer.new()
    details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    details.add_theme_constant_override("separation",3)
    top.add_child(details)
    var heading := Label.new()
    heading.text = str(record["name"])
    heading.add_theme_font_size_override("font_size",17)
    heading.add_theme_color_override("font_color",Chrome.TEXT)
    heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    details.add_child(heading)
    var price := Label.new()
    price.text = "%d CRÉDITOS" % int(record["price"])
    price.add_theme_font_size_override("font_size",15)
    price.add_theme_color_override("font_color",Chrome.GOLD)
    details.add_child(price)
    var status := Label.new()
    status.text = str(record.get("reason",""))
    status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status.add_theme_font_size_override("font_size",13)
    status.add_theme_color_override("font_color",
        Color("#9FE4C3") if available else Color("#E7AD8F"))
    details.add_child(status)
    var specs := Label.new()
    specs.text = "ATQ %d  ·  DEF %d  ·  MOV %d  ·  RANGO %d–%d" % [
        int(record["attack"]),int(record["defense"]),int(record["move"]),
        int(record["range_min"]),int(record["range_max"])
    ]
    specs.add_theme_font_size_override("font_size",13)
    specs.add_theme_color_override("font_color",Chrome.MUTED)
    specs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    stack.add_child(specs)
    if record.get("attack_text") is String:
        # U1: "can attack" and range are explicit before buying; text, not
        # colour alone, carries the meaning.
        var tactics := Label.new()
        tactics.name = "Tactica_" + role
        tactics.text = "%s\n%s" % [str(record["attack_text"]),str(record.get("range_text",""))]
        tactics.text += "\nMovilidad · %s" % _domain_label(str(record["domain"]))
        if record["can_capture"]:
            tactics.text += " · Captura instalaciones"
        tactics.tooltip_text = "\n".join(record["tactical_lines"])
        tactics.add_theme_font_size_override("font_size",13)
        tactics.add_theme_color_override("font_color",Chrome.TEXT)
        tactics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        stack.add_child(tactics)
    var commands := HBoxContainer.new()
    commands.add_theme_constant_override("separation",6)
    stack.add_child(commands)
    var sheet := _action(commands,"VER FICHA",_catalog_callback(func(): _select_production_role(role),2,card))
    sheet.tooltip_text = "Mostrar estadísticas y disponibilidad de esta unidad"
    var compare := _action(commands,"COMPARAR",_catalog_callback(func(): _compare_production_role(role),2,card))
    compare.tooltip_text = "Comparar este modelo con la selección A"
    var buy: Button = _action(commands,"PRODUCIR",_catalog_callback(func(): _request_production(role),2,card),available)
    buy.tooltip_text = str(record.get("reason",""))
    Chrome.emphasize(buy,"primary")
    production_purchase_buttons[role] = buy

# One tap on a model opens its full view beside the list. The row only says
# what is needed to choose: picture, name, price and what it can shoot at.
func _simple_unit_row(role: String, record: Dictionary, viewer: int) -> void:
    var available: bool = bool(record.get("available",false))
    var card := Button.new()
    card.name = "Produce_" + role
    card.custom_minimum_size.y = 74
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    card.tooltip_text = str(record.get("reason",""))
    production_list_body.add_child(card)
    production_list_rows[role] = card
    production_candidates[role] = record.duplicate(true)
    var line := HBoxContainer.new()
    line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,7)
    line.mouse_filter = Control.MOUSE_FILTER_IGNORE
    line.add_theme_constant_override("separation",8)
    card.add_child(line)
    var portrait := UnitIcon.new()
    line.add_child(portrait)
    portrait.custom_minimum_size = Vector2(60,60)
    portrait.configure(role,Identity.color_for(board.state,viewer))
    portrait.modulate.a = 1.0 if available else 0.55
    var words := VBoxContainer.new()
    words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    words.alignment = BoxContainer.ALIGNMENT_CENTER
    words.mouse_filter = Control.MOUSE_FILTER_IGNORE
    words.add_theme_constant_override("separation",0)
    line.add_child(words)
    # Price and targets share the second line, so a long name keeps the
    # whole width even on a small phone.
    var second := HBoxContainer.new()
    second.mouse_filter = Control.MOUSE_FILTER_IGNORE
    second.add_theme_constant_override("separation",5)
    for entry in [[str(record["name"]),15,Chrome.TEXT if available else Chrome.MUTED],
            ["%d CR" % int(record["price"]),15,Chrome.GOLD if available else Color("#E7AD8F")]]:
        var label := Label.new()
        label.text = entry[0]
        label.clip_text = true
        label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        label.mouse_filter = Control.MOUSE_FILTER_IGNORE
        label.add_theme_font_size_override("font_size",entry[1])
        label.add_theme_color_override("font_color",entry[2])
        if words.get_child_count() == 0:
            words.add_child(label)
        else:
            second.add_child(label)
    words.add_child(second)
    for target in Tactics.for_role(role,bool(board.state.get("economy",{}).get("modern",false)))["targets"]:
        var tile := ShopSheet.DomainTile.new()
        tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        second.add_child(tile)
        tile.setup(target["domain"],target["label"],target["allowed"],true)
    card.pressed.connect(_catalog_callback(func(): _select_production_role(role),2,card))

func _update_shop_sheet() -> void:
    for role in production_list_rows:
        var row: Control = production_list_rows[role]
        if not row is Button:
            continue
        var chosen: bool = role == selected_catalog_role
        for state in ["normal","hover","pressed","focus"]:
            row.add_theme_stylebox_override(state,Chrome.box_style(
                Color("#1D4A63") if chosen else Color("#122A3A"),
                Chrome.GOLD if chosen else (Chrome.EDGE if bool(production_candidates[role].get("available",false)) else Color("#344B59")),7,6))
    if not is_instance_valid(shop_sheet):
        return
    production_purchase_buttons.clear()
    var viewer: int = 0 if bool(board.ai_enabled) else int(board.state.get("faction",0))
    var record: Dictionary = _production_candidate(selected_catalog_role,viewer) if not selected_catalog_role.is_empty() else {}
    shop_sheet.visible = not record.is_empty()
    if record.is_empty():
        return
    shop_sheet.show_unit(record,_stat_caps,Identity.index_for(Identity.key_for(board.state,viewer)),
        Identity.color_for(board.state,viewer),Identity.color_for(board.state,1-viewer),
        bool(board.state.get("economy",{}).get("modern",false)))
    production_purchase_buttons[selected_catalog_role] = shop_sheet.produce_button

func _simple_shop() -> bool:
    return site_mode or simple_catalog

func _select_production_role(role: String) -> void:
    selected_catalog_role = role
    if comparison_catalog_role == role:
        comparison_catalog_role = ""
    _update_comparison_preview()
    if _simple_shop():
        _update_shop_sheet()

func _compare_production_role(role: String) -> void:
    if selected_catalog_role.is_empty():
        selected_catalog_role = role
    else:
        comparison_catalog_role = "" if role == selected_catalog_role else role
    _update_comparison_preview()

func _update_comparison_preview() -> void:
    if comparison_preview == null or board == null:
        return
    var viewer: int = 0 if bool(board.ai_enabled) else int(board.state.get("faction",0))
    var comparison:Dictionary=CompareData.compare(board.state,board.selected_factory_pos,selected_catalog_role,comparison_catalog_role,viewer)
    if not comparison.is_empty():
        # Keep the comparison's availability message aligned with the
        # authoritative catalog buttons during a campaign/AI/order lock.
        for key in ["left","right"]:
            var record:Dictionary=comparison.get(key,{})
            if not record.is_empty():
                _apply_production_gate(record,str(record.get("role","")))
    comparison_preview.show_comparison(comparison,Identity.color_for(board.state,viewer))
    if production_selection_label != null:
        var a_name: String = Roles.label(selected_catalog_role) if not selected_catalog_role.is_empty() else "Sin selección"
        var b_name: String = Roles.label(comparison_catalog_role) if not comparison_catalog_role.is_empty() else "Sin comparación"
        production_selection_label.text = a_name if comparison_catalog_role.is_empty() else "%s frente a %s" % [a_name,b_name]

func open_for(source: Control, section: String = "", from_site: bool = false) -> void:
    _discard_exit_quote()
    _discard_production_quote()
    site_mode = from_site and section == "Producción"
    tabs.tabs_visible = not site_mode
    _status_card.visible = not site_mode
    _close_button.text = "VOLVER AL MAPA" if site_mode else "REANUDAR"
    if not site_mode:
        _command_header_title.text = "TARVOKA  /  CENTRO DE MANDO"
    board = source
    refresh()
    match section:
        "Ejército":
            tabs.current_tab = 1
        "Producción":
            tabs.current_tab = 2
        "Ajustes":
            tabs.current_tab = 3
        _:
            tabs.current_tab = 0
    show()

# What came of an order given here. The next change of the battle takes it away.
func say(words: String, done: bool = true) -> void:
    info_label.text = words
    info_label.add_theme_color_override("font_color",Color("#75CDB2") if done else Chrome.GOLD)

# The command center remains usable while detailed AI advances. Only
# rebuild on changed authoritative content/locks or a replaced state.
func _live_signature()->int:
    return hash([board.state,board.ai_enabled,board.campaign_locked,
        board._ai_running,board.compare_mode,board.pending_order,board.selected_factory_pos,
        board.selected_id])

func sync_live(main_summary_key:int)->void:
    if not is_visible_in_tree() or not is_instance_valid(board) or board.state.is_empty():
        return
    # Reuse Main's already-computed content key on stable frames. A
    # replaced but equal dictionary still needs independent detection.
    if _last_main_summary_key==main_summary_key and is_same(board.state,_cached_state):
        return
    _last_main_summary_key=main_summary_key
    var signature:int=_live_signature()
    if signature==_cached_signature and is_same(board.state,_cached_state):
        return
    _discard_exit_quote()
    _discard_production_quote()
    var army_filter:int=army_filter_index
    var production_filter:int=production_filter_index
    var more_open:bool=_show_extra_commands
    var scrolls:Dictionary=_capture_live_scroll()
    # A passive refresh must not select a new factory behind the player.
    refresh(false)
    _last_main_summary_key=main_summary_key
    _set_army_filter(army_filter)
    _filter_production(production_filter)
    if more_open and not _show_extra_commands:
        _toggle_more_commands()
    if not scrolls.is_empty():
        _pending_scroll_restore=scrolls
        _restore_live_scroll(_catalog_revision,scrolls)

# Preserve the active page and nested catalog reading position. A new
# revision can arrive before the previous layout settles; carry its intent
# forward, never write to a detached scroller or a different tab.
func _live_scroll_targets()->Dictionary:
    var targets:Dictionary={}
    var page:Control=tabs.get_current_tab_control()
    if page is ScrollContainer:
        targets["page"]=page
    if tabs.current_tab==1 and is_instance_valid(army_list_scroll):
        targets["list"]=army_list_scroll
    elif tabs.current_tab==2:
        if is_instance_valid(production_list_scroll):
            targets["list"]=production_list_scroll
        if is_instance_valid(production_compare_scroll):
            targets["comparison"]=production_compare_scroll
    return targets

func _capture_live_scroll()->Dictionary:
    if not _pending_scroll_restore.is_empty() and _pending_scroll_restore.get("tab",-1)==tabs.current_tab:
        return _pending_scroll_restore.duplicate(true)
    var offsets:Dictionary={}
    var targets:Dictionary=_live_scroll_targets()
    for key in targets:
        var scroll:ScrollContainer=targets[key]
        if scroll.is_inside_tree() and scroll.scroll_vertical>0:
            offsets[key]=scroll.scroll_vertical
    return {"tab":tabs.current_tab,"offsets":offsets} if not offsets.is_empty() else {}

func _restore_live_scroll(revision:int,request:Dictionary)->void:
    # Container minimum sizes and scroll limits settle after the rebuild.
    await get_tree().process_frame
    await get_tree().process_frame
    if revision!=_catalog_revision or not is_visible_in_tree() or not is_same(_pending_scroll_restore,request) or tabs.current_tab!=request["tab"]:
        return
    var targets:Dictionary=_live_scroll_targets()
    for key in request["offsets"]:
        if targets.has(key):
            var scroll:ScrollContainer=targets[key]
            if is_instance_valid(scroll) and scroll.is_visible_in_tree() and scroll.scroll_vertical==0:
                var bar:VScrollBar=scroll.get_v_scroll_bar()
                scroll.scroll_vertical=clampi(int(request["offsets"][key]),0,maxi(0,int(bar.max_value-bar.page)))
    _pending_scroll_restore={}

func refresh(allow_auto_select:bool=true) -> void:
    if not is_instance_valid(board) or not board.state is Dictionary or board.state.is_empty():
        return
    _pending_scroll_restore={}
    _discard_exit_quote()
    _discard_production_quote()
    _catalog_revision+=1
    var state: Dictionary = board.state
    var faction: int = int(state.get("faction",0))
    var viewer: int = 0 if bool(board.ai_enabled) else faction
    var side_name: String = Identity.name_for(state,faction)
    var turn_text := "Turno: %s" % side_name
    if state.has("economy"):
        var funds: Array = state["economy"].get("credits",[])
        if funds.size() > viewer and viewer >= 0:
            turn_text += "  ·  %d créditos" % int(funds[viewer])
    info_label.text = turn_text
    info_label.add_theme_color_override("font_color",Color("#BED2DF"))
    _clear(battle_body)
    # The approved command center puts safe actions on the left and the actual
    # visible battle situation on the right. Both continue to scroll on small
    # landscape Android devices; neither can issue an unconfirmed board order.
    var tactical: Dictionary = _dashboard_columns(battle_body,"SituacionYAcciones")
    battle_columns = tactical["rail"]
    var commands: VBoxContainer = tactical["left"]
    var situation: VBoxContainer = tactical["right"]
    _heading(commands,"ÓRDENES DE MANDO")
    command_buttons.clear()
    command_buttons["resume"] = _action(commands,"▶  REANUDAR BATALLA",
        func(): close_requested.emit())
    command_buttons["resume"].name = "ReanudarBatalla"
    command_buttons["resume"].custom_minimum_size.y = 56
    Chrome.emphasize(command_buttons["resume"],"primary")
    _refresh_evolution(commands,state,viewer)
    command_grid = GridContainer.new()
    command_grid.name = "AccionesDeMando"
    command_grid.columns = 1
    command_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    command_grid.add_theme_constant_override("h_separation",7)
    command_grid.add_theme_constant_override("v_separation",7)
    commands.add_child(command_grid)
    command_buttons["objectives"] = _action(command_grid,"⚑  OBJETIVOS",
        func(): objectives_requested.emit())
    command_buttons["units"] = _action(command_grid,"◈  ESTADO DE UNIDADES",
        func(): _open_command_tab(1))
    command_buttons["save"] = _action(command_grid,"▣  GUARDAR PARTIDA",
        func(): save_requested.emit())
    command_buttons["settings"] = _action(command_grid,"⚙  AJUSTES",
        func(): _open_command_tab(3))
    command_buttons["surrender"] = _action(command_grid,"⚐  RENDIRSE",
        _request_surrender,board.has_method("can_surrender") and board.can_surrender())
    command_buttons["surrender"].tooltip_text = "Termina la batalla ahora. Cuenta como derrota y se pide confirmación."
    # Against other phones one leaves the match; the computer takes the place.
    command_buttons["surrender"].visible = board.get("remote") == null
    command_buttons["exit"] = _action(command_grid,"⇥  SALIR AL MENÚ",
        _catalog_callback(_request_exit,0,command_grid))
    command_buttons["exit"].tooltip_text = (
        "Solicita confirmación antes de abandonar la batalla.")
    command_more_button = _action(commands,"MÁS OPERACIONES ▾",_toggle_more_commands)
    command_extras = VBoxContainer.new()
    command_extras.add_theme_constant_override("separation",5)
    commands.add_child(command_extras)
    _action(command_extras,"GUARDAR EN OTRA RANURA",func(): save_elsewhere_requested.emit())
    _action(command_extras,"CARGAR PARTIDA",func(): load_requested.emit())
    _action(command_extras,"PREPARAR ESCARAMUZA",func(): new_battle_requested.emit())
    _action(command_extras,"MODO HISTORIA · CAPÍTULO 01",
        func(): campaign_requested.emit())
    _show_extra_commands = false
    command_extras.hide()
    command_more_button.text = "MÁS OPERACIONES ▾"

    _heading(situation,"ESTADO DE LA BATALLA")
    var overview: Dictionary = BattleReport.operational_snapshot(state,viewer)
    var battle_economy: Dictionary = state.get("economy",{})
    var battle_funds: Array = battle_economy.get("credits",[])
    var own_credits := "SIN ECONOMÍA"
    if viewer >= 0 and battle_funds.size() > viewer:
        own_credits = "%d CRÉDITOS" % int(battle_funds[viewer])
    command_overview_title = Label.new()
    command_overview_title.name = "EstadoAutenticoDeLaOperacion"
    command_overview_title.text = (
        "%s  ·  %s  ·  %s" % [
            Identity.name_for(state,viewer),
            own_credits,
            Weather.label(Weather.from_state(state)).to_upper()])
    command_overview_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    command_overview_title.add_theme_color_override("font_color",Chrome.GOLD)
    command_overview_title.add_theme_font_size_override("font_size",15)
    situation.add_child(command_overview_title)
    operational_values.clear()
    var indicators := GridContainer.new()
    indicators.columns = 2
    indicators.name = "IndicadoresTacticos"
    indicators.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    indicators.add_theme_constant_override("h_separation",7)
    indicators.add_theme_constant_override("v_separation",7)
    situation.add_child(indicators)
    var own_tint: Color = Identity.color_for(state,viewer)
    operational_values["allies"] = _operational_tile(indicators,
        "UNIDADES PROPIAS",str(overview["allies"]),own_tint.lightened(0.2))
    operational_values["move"] = _operational_tile(indicators,
        "PUEDEN MOVER",str(overview["move_ready"]),Chrome.EDGE_BRIGHT)
    operational_values["attack"] = _operational_tile(indicators,
        "PUEDEN ATACAR",str(overview["attack_ready"]),Chrome.GOLD)
    operational_values["contacts"] = _operational_tile(indicators,
        "CONTACTOS VISIBLES" if bool(overview["fog"]) else "ENEMIGOS",
        str(overview["contacts"]),Chrome.RED)
    var map_label := Label.new()
    map_label.text = "RADAR TÁCTICO  /  NIEBLA PROTEGIDA"
    map_label.add_theme_color_override("font_color",Chrome.GOLD)
    map_label.add_theme_font_size_override("font_size",13)
    situation.add_child(map_label)
    command_map = MiniMap.new()
    command_map.name = "RadarSeguroDelCentroDeMando"
    command_map.call("set_board",board)
    command_map.tooltip_text = "Vista de reconocimiento. No ejecuta órdenes."
    command_map.custom_minimum_size = Vector2(190,126)
    command_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    situation.add_child(command_map)
    # BattleMinimap._ready() sets STOP by default for its navigation mode.
    # Reapply IGNORE after entering the scene tree: this preview is read-only.
    command_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
    command_detail_label = Label.new()
    command_detail_label.text = (
        "Integridad propia: %d PV. %s" % [
            int(overview["hp"]),
            "Los enemigos ocultos no se muestran." if bool(overview["fog"])
            else "Visión completa del campo."])
    command_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    command_detail_label.add_theme_color_override("font_color",Chrome.MUTED)
    command_detail_label.add_theme_font_size_override("font_size",13)
    situation.add_child(command_detail_label)
    command_commander_strip = CommanderStrip.new()
    command_commander_strip.name = "ComandantesDelCentroDeMando"
    situation.add_child(command_commander_strip)
    command_commander_strip.call("bind_state",state,bool(board.ai_enabled))

    # Army uses two independent landscape surfaces: owned roster and
    # read-only unit details. Selection does not execute a movement or attack.
    _clear(army_body)
    army_list_body = null
    army_details_body = null
    army_row_nodes.clear()
    army_roster_units.clear()
    army_filter_index = 0
    army_stats_grid = null
    var army_layout: Dictionary = _dashboard_columns(army_body,"EjercitoYFicha")
    army_columns = army_layout["rail"]
    army_columns.custom_minimum_size.y = 495
    var roster: VBoxContainer = army_layout["left"]
    army_details_body = army_layout["right"]
    var owned_units: Array[Dictionary] = _owned_army(state,_army_viewer())
    army_roster_units = owned_units.duplicate(true)
    _heading(roster,"ESTADO DE UNIDADES  ·  %d ACTIVAS" % owned_units.size())
    var pending_count := 0
    var attention_count := 0
    for friendly in owned_units:
        if _army_pending(friendly):
            pending_count += 1
        if int(friendly.get("hp",0)) <= 5 or not Logistics.alert(friendly).is_empty():
            attention_count += 1
    army_filter_picker = OptionButton.new()
    army_filter_picker.name = "FiltrarEjercito"
    army_filter_picker.custom_minimum_size.y = 48
    army_filter_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    army_filter_picker.add_item("TODAS · %d" % owned_units.size())
    army_filter_picker.add_item("SIN ACTUAR · %d" % pending_count)
    army_filter_picker.add_item("ATENCIÓN · %d" % attention_count)
    var army_picker:OptionButton=army_filter_picker
    var army_revision:int=_catalog_revision
    army_picker.item_selected.connect(func(index:int):
        if _catalog_action_current(army_revision,1,army_picker) and not army_picker.disabled:
            _set_army_filter(index))
    roster.add_child(army_filter_picker)
    _description(roster,"Ficha consulta los datos; Mapa solo localiza.")
    army_list_body = _catalog_scroll(roster,"UNIDADES EN SERVICIO")
    for unit in owned_units:
        _army_row(unit,viewer)
    army_filter_empty = Label.new()
    army_filter_empty.text = "No hay unidades para este filtro."
    army_filter_empty.add_theme_color_override("font_color",Chrome.MUTED)
    army_list_body.add_child(army_filter_empty)
    _set_army_filter(0)
    if owned_units.is_empty():
        _description(army_list_body,"No hay unidades propias activas.")
        army_selected_id = ""
        _heading(army_details_body,"FICHA DE UNIDAD")
        _description(army_details_body,"Selecciona una unidad propia en el catálogo.")
    else:
        var chosen := ""
        for unit in owned_units:
            if str(unit.get("id","")) == army_selected_id:
                chosen = army_selected_id
                break
        if chosen.is_empty():
            var focused: String = str(board.selected_id) if board.selected_id != null else ""
            for unit in owned_units:
                if str(unit.get("id","")) == focused:
                    chosen = focused
                    break
        if chosen.is_empty():
            chosen = str(owned_units[0].get("id",""))
        _select_army_unit(chosen)

    # V13 is presentation only: all costs, purchase eligibility and
    # producer roles remain sourced from the economy and comparison engines.
    _clear(production_body)
    production_purchase_buttons.clear()
    production_list_rows.clear()
    production_candidates.clear()
    production_site_positions.clear()
    production_air_link = null
    production_filter_index = 0
    production_available_count = 0
    production_filter_picker = null
    production_empty_filter = null
    production_funds_label = null
    production_status_label = null
    production_selection_label = null
    production_header_crest = null
    comparison_preview = null
    production_list_body = null
    production_compare_scroll = null

    var economy_for_picker: Dictionary = state.get("economy",{})
    var site_selector := HBoxContainer.new()
    site_selector.name = "SelectorDeBasesPropias"
    site_selector.add_theme_constant_override("separation",8)
    production_body.add_child(site_selector)
    # Opened from a building: only that building is on sale here.
    site_selector.visible = not site_mode
    var picker_label := Label.new()
    picker_label.text = "BASE"
    picker_label.add_theme_color_override("font_color",Chrome.GOLD)
    picker_label.add_theme_font_size_override("font_size",14)
    picker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    site_selector.add_child(picker_label)
    production_site_picker = OptionButton.new()
    production_site_picker.name = "SeleccionarInstalacionPropia"
    production_site_picker.custom_minimum_size.y = 48
    production_site_picker.fit_to_longest_item = false
    production_site_picker.clip_text = true
    production_site_picker.get_popup().add_theme_constant_override("v_separation", 18)
    production_site_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    site_selector.add_child(production_site_picker)
    for candidate_site in economy_for_picker.get("sites",[]):
        if not candidate_site is Dictionary:
            continue
        if int(candidate_site.get("owner",-1)) != viewer:
            continue
        if str(candidate_site.get("kind","")) == "city":
            continue
        var location: Vector2i = candidate_site.get("pos",Vector2i(-1,-1))
        if location.x < 0 or location.y < 0:
            continue
        var label_text := "%s · (%d,%d)" % [
            _installation_label(str(candidate_site.get("kind",""))),
            location.x+1,location.y+1]
        production_site_positions.append(location)
        production_site_picker.add_item(label_text)
    if production_site_positions.is_empty():
        production_site_picker.add_item("SIN BASES PROPIAS")
        production_site_picker.disabled = true
    else:
        var site_selection: int = production_site_positions.find(board.selected_factory_pos)
        if allow_auto_select and site_selection < 0 and board.pending_order.is_empty():
            site_selection = 0
            # Do not silently change the selection underneath a pending order.
            board.selected_factory_pos = production_site_positions[0]
        production_site_picker.select(site_selection)
        production_site_picker.disabled = not board.pending_order.is_empty()
        var picker:OptionButton=production_site_picker
        var revision:int=_catalog_revision
        picker.item_selected.connect(func(index:int):
            if _catalog_action_current(revision,2,picker) and not picker.disabled:
                _change_production_site(index))

    var shop_layout: Dictionary = _dashboard_columns(production_body,"InstalacionYCatalogo")
    production_columns = shop_layout["rail"]
    var shop_summary: VBoxContainer = shop_layout["left"]
    var shop_catalog: VBoxContainer = shop_layout["right"]
    var production_header := HBoxContainer.new()
    production_header.add_theme_constant_override("separation",7)
    shop_summary.add_child(production_header)
    var production_title := Label.new()
    production_title.text = "CENTRO DE PRODUCCIÓN"
    production_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    production_title.add_theme_color_override("font_color",Chrome.GOLD)
    production_title.add_theme_font_size_override("font_size",19)
    production_header.add_child(production_title)
    production_header_crest = TextureRect.new()
    production_header_crest.texture = Style.emblem_texture(
        Identity.index_for(Identity.key_for(state,viewer)))
    production_header_crest.custom_minimum_size = Vector2(37,37)
    production_header_crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    production_header_crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    production_header_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
    production_header.add_child(production_header_crest)
    var economy: Dictionary = state.get("economy",{})
    shop_sheet = null
    if economy.is_empty():
        _description(shop_summary,"La economía no está activada en esta batalla.")
        _heading(shop_catalog,"CATÁLOGO NO DISPONIBLE")
        _description(shop_catalog,"La producción depende del escenario y sus instalaciones.")
    else:
        var site: Dictionary = Economy.site_at(economy,board.selected_factory_pos)
        if site.is_empty() or int(site.get("owner",-1)) != viewer or str(site.get("kind","")) == "city":
            _description(shop_summary,"Selecciona una instalación propia en el mapa para abrir su catálogo de producción.")
            _heading(shop_catalog,"SELECCIONA UNA BASE")
            _description(shop_catalog,"Al seleccionar una base propia aparecerán aquí los modelos que realmente puede construir.")
        else:
            var kind: String = str(site.get("kind",""))
            var next_key: String = "%s:%s" % [str(board.selected_factory_pos),kind]
            if next_key != production_site_key:
                production_site_key = next_key
                selected_catalog_role = ""
                comparison_catalog_role = ""
            var credits: Array = economy.get("credits",[])
            var funds: int = int(credits[viewer]) if credits.size() > viewer and viewer >= 0 else 0
            production_status_label = Label.new()
            production_status_label.text = "BASE · %s (%d,%d)" % [
                _installation_label(kind),
                board.selected_factory_pos.x+1,board.selected_factory_pos.y+1]
            production_status_label.add_theme_font_size_override("font_size",14)
            production_status_label.add_theme_color_override("font_color",Chrome.TEXT)
            production_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
            shop_summary.add_child(production_status_label)
            if not site_mode:
                _add_air_catalog_link(shop_summary, economy, site)
            production_funds_label = Label.new()
            var used_this_turn: bool = (
                int(site.get("produced_turn",-1)) == int(economy.get("turn",-2)))
            production_funds_label.add_theme_font_size_override("font_size",14)
            production_funds_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
            shop_summary.add_child(production_funds_label)
            var modern: bool = bool(economy.get("modern",false))
            var roles: Array = Roles.catalog(modern)
            var filtered: Array[String] = []
            for candidate in roles:
                var role: String = str(candidate)
                if Economy.producer_for(role,modern) == kind:
                    filtered.append(role)
            if selected_catalog_role not in filtered:
                selected_catalog_role = str(filtered[0]) if not filtered.is_empty() else ""
                for role in filtered:
                    if _simple_shop() and bool(_production_candidate(role,viewer).get("available",false)):
                        selected_catalog_role = role
                        break
            if comparison_catalog_role not in filtered or comparison_catalog_role == selected_catalog_role:
                comparison_catalog_role = ""
            _stat_caps = {}
            for role in filtered:
                var sample: Dictionary = _production_candidate(str(role),viewer)
                for key in ["hp","attack","defense","move","range_max","vision"]:
                    _stat_caps[key] = maxi(int(_stat_caps.get(key,1)),int(sample.get(key,0)))
            if _simple_shop():
                comparison_catalog_role = ""
                # List on the left, the chosen unit in full on the right.
                (shop_summary.get_parent() as Control).size_flags_stretch_ratio = 0.62
                (shop_catalog.get_parent() as Control).size_flags_stretch_ratio = 1.38
            else:
                _shop_comparator(shop_summary)
            var availability: int = 0
            for role in filtered:
                var candidate_data: Dictionary = _production_candidate(str(role),viewer)
                if bool(candidate_data.get("available",false)):
                    availability += 1
            production_available_count = availability
            var status_text:String="SIN MODELOS DISPONIBLES"
            if int(state.get("winner",-1))!=-1:
                status_text="BATALLA FINALIZADA"
            elif board.campaign_locked:
                status_text="PASO DE CAMPAÑA PENDIENTE"
            elif board._ai_running or int(state.get("faction",-1))!=viewer:
                status_text="TURNO RIVAL"
            elif not Identity.Commands.same(state.get("economy"),Economy.site_at(state["economy"],board.selected_factory_pos),Identity.Commands.in_hand(state["economy"],viewer)):
                status_text="BASE DE TU ALIADO"
            elif not board.pending_order.is_empty():
                status_text="ORDEN PENDIENTE"
            elif used_this_turn:
                status_text="YA PRODUJO ESTE TURNO"
            elif availability>0:
                status_text="LISTA PARA PRODUCIR"
            production_funds_label.text="Saldo: %d CRÉDITOS · %s" % [funds,status_text]
            production_funds_label.add_theme_color_override("font_color",Chrome.GOLD if availability>0 else Chrome.MUTED)
            production_filter_picker = OptionButton.new()
            production_filter_picker.name = "FiltrarCatalogoDeProduccion"
            production_filter_picker.custom_minimum_size.y = 48
            production_filter_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
            production_filter_picker.add_item("TODOS · %d" % filtered.size())
            production_filter_picker.add_item("DISPONIBLES · %d" % availability)
            production_filter_picker.add_item("BLOQUEADOS · %d" % (
                filtered.size()-availability))
            var filter_picker:OptionButton=production_filter_picker
            var filter_revision:int=_catalog_revision
            filter_picker.item_selected.connect(func(index:int):
                if _catalog_action_current(filter_revision,2,filter_picker) and not filter_picker.disabled:
                    _filter_production(index))
            if _simple_shop():
                shop_sheet = ShopSheet.new()
                shop_catalog.add_child(shop_sheet)
                shop_sheet.produce_requested.connect(func(role: String) -> void:
                    if _catalog_action_current(filter_revision,2,shop_sheet):
                        _request_production(role))
                production_title.visible = not site_mode
                production_status_label.visible = not site_mode
                production_header.visible = not site_mode
                if site_mode:
                    _command_header_title.text = "%s (%d,%d)" % [_installation_label(kind).to_upper(),
                        board.selected_factory_pos.x+1,board.selected_factory_pos.y+1]
                production_filter_picker.visible = filtered.size() > 6
                shop_summary.add_child(production_filter_picker)
                production_list_body = _catalog_scroll(shop_summary,"CATÁLOGO · %d MODELOS" % filtered.size())
            else:
                shop_catalog.add_child(production_filter_picker)
                production_list_body = _catalog_scroll(
                    shop_catalog,"CATÁLOGO · %d MODELOS" % filtered.size())
            for role in filtered:
                _production_unit_row(role,viewer)
            production_empty_filter = Label.new()
            production_empty_filter.text = "No hay modelos en este filtro."
            production_empty_filter.add_theme_color_override("font_color",Chrome.MUTED)
            production_list_body.add_child(production_empty_filter)
            _filter_production(0)
            if _simple_shop():
                _update_shop_sheet()
            else:
                _update_comparison_preview()
                _description(shop_catalog,"La producción requiere confirmación y verifica la disponibilidad al ejecutarla.")

    _clear(settings_body)
    settings_buttons.clear()
    var visual: Dictionary = _dashboard_columns(settings_body,"AjustesYGuia")
    settings_columns = visual["rail"]
    var switches: VBoxContainer = visual["left"]
    var tutorial: VBoxContainer = visual["right"]
    _heading(switches,"CONTROLES Y VISUALIZACIÓN")
    _description(switches,"Las preferencias no modifican el combate, las unidades ni la dificultad.")
    settings_buttons["full_screen"] = _action(switches,"Batalla: con paneles",func(): full_screen_requested.emit())
    settings_buttons["full_screen"].tooltip_text = "Pantalla completa: el tablero ocupa toda la pantalla y los controles flotan sobre él."
    settings_buttons["minimap"] = _action(switches,"Minimapa: visible",func(): minimap_requested.emit())
    settings_buttons["ranges"] = _action(switches,"Alcances en el mapa: visibles",func(): ranges_requested.emit())
    _heading(switches,"GRÁFICOS Y RENDIMIENTO")
    settings_buttons["battery"] = _action(switches,"Ahorro de batería: desactivado",func(): battery_requested.emit())
    settings_buttons["battery"].tooltip_text = "Desactivado: calidad alta 3D. Activado: perfil de rendimiento."
    _description(switches,"Gráficos 3D: desactiva el ahorro para usar la resolución física y los modelos completos; actívalo si prefieres menor consumo.")
    graphics_buttons.clear()
    for key in SettingsScreen.GraphicsPrefs.FIELDS:
        graphics_buttons[key] = _action(switches,"",_toggle_graphics.bind(key))
    settings_buttons["fps"] = _action(switches,"Medidor de FPS: desactivado",func(): fps_requested.emit())
    settings_buttons["ai_speed"] = _action(switches,"Turno enemigo: rápido",func(): ai_speed_requested.emit())
    settings_buttons["ai_speed"].tooltip_text = "Rápido: lo ves seguido, en unos segundos; toca el mapa para adelantarlo. Detallado: orden a orden, con todas las animaciones."
    refresh_settings_controls()
    _description(switches,"Los ajustes se guardan en este dispositivo.")
    _heading(tutorial,"GESTOS Y TERRENO")
    _description(tutorial,"Pellizca con dos dedos para acercar o alejar: al acercar el mapa aparece el minimapa. Desliza para mover la cámara. Toca una unidad para consultarla y confirma las órdenes antes de ejecutarlas.")
    _heading(tutorial,"Ventajas defensivas")
    _description(tutorial,"Carretera: vehículos motorizados recorren 2 casillas por punto de movimiento; infantería, 1. Bosque: cobertura +1. Montaña: +2 y ventaja de altura. Ciudad: +1.")
    _cached_signature=_live_signature()
    _cached_state=board.state
    # An explicit refresh can observe a temporary in-place mutation
    # between Main frames. Never trust the previous Main key afterward.
    _last_main_summary_key=null
    _reflow()

func _add_air_catalog_link(body: VBoxContainer, economy: Dictionary, site: Dictionary) -> void:
    var counterpart: String
    match site["kind"]:
        "airbase":
            counterpart = "drone_center"
        "drone_center":
            counterpart = "airbase"
        _:
            return
    # The regular picker contains only known, owned installations. When
    # several qualify, the shortcut goes to the closest one.
    var best := -1
    var shortest := 0
    for index in range(production_site_positions.size()):
        var position: Vector2i = production_site_positions[index]
        if Economy.site_at(economy, position).get("kind") != counterpart:
            continue
        var offset: Vector2i = position - board.selected_factory_pos
        var distance := absi(offset.x) + absi(offset.y)
        if best < 0 or distance < shortest:
            best = index
            shortest = distance
    if best < 0:
        return
    production_air_link = Button.new()
    var button := production_air_link
    button.name = "OtroCatalogoAereo"
    button.text = "Ver drones ligeros" if counterpart == "drone_center" else "Ver aeronaves"
    button.tooltip_text = production_site_picker.get_item_text(best)
    button.custom_minimum_size.y = 48
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.disabled = not board.pending_order.is_empty()
    button.pressed.connect(_catalog_callback(func(): _change_production_site(best), 2, button))
    body.add_child(button)
    Chrome.emphasize(button, "secondary")

func _change_production_site(index: int) -> void:
    if board == null or not board.pending_order.is_empty() or index < 0 or index >= production_site_positions.size():
        return
    _discard_production_quote()
    var pos: Vector2i = production_site_positions[index]
    var viewer: int = 0 if bool(board.ai_enabled) else int(board.state.get("faction",-1))
    var economy: Dictionary = board.state.get("economy",{})
    var site: Dictionary = Economy.site_at(economy,pos)
    if site.is_empty() or int(site.get("owner",-1)) != viewer or str(site.get("kind","")) == "city":
        return
    board.selected_factory_pos = pos
    # Only the inspected UI target changes. No orders, funds or turns.
    refresh()
    tabs.current_tab = 2

func _filter_production(index: int) -> void:
    if index not in [0,1,2] or production_filter_picker == null:
        return
    production_filter_index = index
    if production_filter_picker.selected != index:
        production_filter_picker.select(index)
    var count := 0
    for role in production_list_rows:
        var record: Dictionary = production_candidates.get(role,{})
        var available: bool = bool(record.get("available",false))
        var allowed: bool = (
            index == 0 or (index == 1 and available) or (index == 2 and not available))
        production_list_rows[role].visible = allowed
        if allowed:
            count += 1
    if production_empty_filter != null:
        production_empty_filter.visible = count == 0
    # A model the filter hides cannot be bought from its open sheet either.
    if is_instance_valid(shop_sheet) and production_list_rows.has(selected_catalog_role):
        shop_sheet.visible = production_list_rows[selected_catalog_role].visible

func _may_locate_unit() -> bool:
    if not is_instance_valid(board) or not board.pending_order.is_empty() or board.compare_mode or board.campaign_locked or board._ai_running:
        return false
    var winner: Variant = board.state.get("winner")
    var side: Variant = board.state.get("faction")
    return winner is int and winner == -1 and side is int and side in [0,1] and Identity.Commands.at_the_controls(board.state,board.ai_enabled)

# Respect the board's UI/authority gates as well as the catalog's pure
# economy quote. Keep all statistics visible for read-only comparison.
func _production_candidate(role:String,viewer:int)->Dictionary:
    var record:Dictionary=CompareData.candidate(board.state,board.selected_factory_pos,role,viewer)
    _apply_production_gate(record,role)
    return record

func _apply_production_gate(record:Dictionary,role:String)->void:
    if not record.is_empty() and bool(record.get("available",false)) and not board.can_purchase_selected(role):
        record["available"]=false
        if not board.pending_order.is_empty():
            record["reason"]="Confirma o cancela la orden pendiente"
        elif board.campaign_locked:
            record["reason"]="Completa el paso de campaña"
        elif board._ai_running:
            record["reason"]="Espera a que termine el turno rival"
        else:
            record["reason"]="Producción no disponible"

func _on_command_visibility_changed()->void:
    if not visible and site_mode:
        site_mode = false
        tabs.tabs_visible = true
    if not is_visible_in_tree():
        _discard_exit_quote()
        _discard_production_quote()
        _pending_scroll_restore={}
        _catalog_revision+=1
        _cached_state={}
        _cached_signature=-1
        _last_main_summary_key=null

# Leaving a match is also a single-use, state-bound confirmation.
# Reopen/hide/cancel must not transfer consent to a different battle.
func _request_exit()->void:
    _discard_exit_quote()
    _discard_production_quote()
    if not is_visible_in_tree() or not is_instance_valid(board) or tabs.current_tab!=0:
        return
    _exit_quote={"board":weakref(board),"state":board.state,
        "snapshot":board.state.duplicate(true)}
    command_confirm_exit.popup_centered()

func _request_surrender() -> void:
    _discard_exit_quote()
    _discard_production_quote()
    if not is_visible_in_tree() or not is_instance_valid(board) or not board.can_surrender():
        return
    _surrender_quote = {"state":board.state}
    surrender_confirm_dialog.popup_centered()

# The answer is only good for the battle it was asked about.
func _confirm_surrender() -> void:
    var quote: Dictionary = _surrender_quote
    _surrender_quote = {}
    if is_visible_in_tree() and is_instance_valid(board) and not quote.is_empty() and is_same(board.state,quote["state"]) and board.can_surrender():
        surrender_requested.emit()

func _on_exit_visibility_changed()->void:
    if not command_confirm_exit.visible:
        _discard_exit_quote()

func _discard_exit_quote()->void:
    _exit_quote={}
    if is_instance_valid(command_confirm_exit) and command_confirm_exit.visible:
        command_confirm_exit.hide()

func _confirm_exit()->void:
    var quote:Dictionary=_exit_quote
    var was_visible:bool=is_instance_valid(command_confirm_exit) and command_confirm_exit.visible
    _discard_exit_quote()
    if not was_visible or not is_visible_in_tree() or not is_instance_valid(board) or tabs.current_tab!=0 or quote.is_empty():
        return
    var source:WeakRef=quote["board"]
    if source.get_ref()!=board or not is_same(board.state,quote["state"]) or board.state!=quote["snapshot"]:
        return
    home_requested.emit()

func _on_production_dialog_visibility_changed()->void:
    if not production_confirm_dialog.visible:
        _discard_production_quote()

func _discard_production_quote()->void:
    pending_production_role=""
    # Assign a new dictionary: the stored state reference belongs to board.
    _production_quote={}
    if is_instance_valid(production_confirm_dialog) and production_confirm_dialog.visible:
        production_confirm_dialog.hide()

func _request_production(role: String) -> void:
    if not is_instance_valid(board) or not is_visible_in_tree() or tabs.current_tab!=2:
        return
    _discard_exit_quote()
    var viewer: int = 0 if bool(board.ai_enabled) else int(board.state.get("faction",-1))
    _discard_production_quote()
    var record: Dictionary = _production_candidate(role,viewer)
    if record.is_empty() or not bool(record.get("available",false)):
        return
    pending_production_role = role
    _production_quote={"board":weakref(board),"state":board.state,
        "snapshot":board.state.duplicate(true),"site":board.selected_factory_pos,
        "viewer":viewer,"role":role,"price":int(record["price"])}
    production_confirm_dialog.dialog_text = (
        "%s · %d créditos\n%s (%d, %d)\nSaldo después de producir · %d créditos") % [
        record["name"], record["price"],
        _installation_label(str(Economy.site_at(
            board.state.get("economy",{}),board.selected_factory_pos).get("kind",""))),
        board.selected_factory_pos.x+1, board.selected_factory_pos.y+1, record["funds"] - record["price"]]
    production_confirm_dialog.popup_centered()

func _confirm_production() -> void:
    var role:String=pending_production_role
    var quote:Dictionary=_production_quote
    var was_visible:bool=is_instance_valid(production_confirm_dialog) and production_confirm_dialog.visible
    # Consume the confirmation before emitting the synchronous purchase.
    _discard_production_quote()
    if not was_visible or not is_instance_valid(board) or not is_visible_in_tree() or tabs.current_tab!=2 or role.is_empty() or quote.is_empty():
        return
    var source:WeakRef=quote["board"]
    var viewer:int=0 if bool(board.ai_enabled) else int(board.state.get("faction",-1))
    if source.get_ref()!=board or not is_same(board.state,quote["state"]) or board.state!=quote["snapshot"] or board.selected_factory_pos!=quote["site"] or viewer!=quote["viewer"] or role!=quote["role"]:
        refresh()
        return
    var record:Dictionary=_production_candidate(role,viewer)
    if bool(record.get("available",false)) and int(record["price"])==quote["price"]:
        purchase_requested.emit(role)
    else:
        refresh()

func _open_command_tab(index: int) -> void:
    if tabs == null:
        return
    tabs.current_tab = clampi(index,0,tabs.get_tab_count()-1)

func _set_army_filter(index: int) -> void:
    if army_filter_picker == null or index not in [0,1,2]:
        return
    army_filter_index = index
    if army_filter_picker.selected != index:
        army_filter_picker.select(index)
    var shown := 0
    var first_visible_id := ""
    var selected_still_visible := false
    for unit in army_roster_units:
        var uid: String = str(unit.get("id",""))
        if not army_row_nodes.has(uid):
            continue
        var needs_attention: bool = (
            int(unit.get("hp",0)) <= 5 or
            not Logistics.alert(unit).is_empty())
        var allowed: bool = (
            index == 0 or
            (index == 1 and _army_pending(unit)) or
            (index == 2 and needs_attention))
        army_row_nodes[uid].visible = allowed
        if allowed:
            shown += 1
            if first_visible_id.is_empty():
                first_visible_id = uid
            if uid == army_selected_id:
                selected_still_visible = true
    if army_filter_empty != null:
        army_filter_empty.visible = shown == 0
    if shown == 0 and army_details_body != null:
        army_selected_id = ""
        _clear(army_details_body)
        army_stats_grid = null
        army_stat_cells.clear()
        _heading(army_details_body,"SIN UNIDADES PARA ESTE FILTRO")
    elif shown > 0 and not selected_still_visible:
        _select_army_unit(first_visible_id)

func _toggle_more_commands() -> void:
    if command_extras == null:
        return
    _show_extra_commands = not _show_extra_commands
    command_extras.visible = _show_extra_commands
    command_more_button.text = (
        "MENOS OPERACIONES ▴" if _show_extra_commands else "MÁS OPERACIONES ▾")

func _reflow() -> void:
    reflow_for_size(SafeMenuExtent.extent(self))

func reflow_for_size(viewport: Vector2) -> void:
    if battle_columns == null:
        return
    command_compact = viewport.x > viewport.y and viewport.y <= 560.0
    var tiny: bool = BattleViewMode.small_letters(command_compact)
    battle_columns.vertical = viewport.y > viewport.x * 1.12
    if command_grid != null:
        command_grid.columns = 2 if command_compact and viewport.x >= 760.0 else 1
    _command_header_title.add_theme_font_size_override(
        "font_size",17 if tiny else 25)
    for key in command_buttons:
        var item: Button = command_buttons[key]
        item.custom_minimum_size.y = (
            44 if command_compact else (56 if key == "resume" else 50))
        item.add_theme_font_size_override(
            "font_size",12 if tiny else 17)
    if command_buttons.has("units"):
        command_buttons["units"].text = (
            "◈  UNIDADES" if command_compact else "◈  ESTADO DE UNIDADES")
    if command_buttons.has("resume"):
        command_buttons["resume"].text = (
            "▶  REANUDAR" if command_compact else "▶  REANUDAR BATALLA")
    if command_buttons.has("surrender"):
        command_buttons["surrender"].text = "⚐  RENDIRSE"
    if command_buttons.has("exit"):
        command_buttons["exit"].text = (
            "⇥  SALIR" if command_compact else "⇥  SALIR AL MENÚ")
    if command_map != null:
        command_map.custom_minimum_size = (
            Vector2(145,87) if command_compact else Vector2(190,126))
        command_map.queue_redraw()
    if command_commander_strip != null:
        command_commander_strip.visible = not command_compact
    if command_detail_label != null:
        command_detail_label.visible = not command_compact
    if command_overview_title != null:
        command_overview_title.add_theme_font_size_override(
            "font_size",11 if tiny else 15)
    for field in operational_values:
        operational_values[field].add_theme_font_size_override(
            "font_size",17 if tiny else 24)
    if army_columns != null:
        army_columns.vertical = viewport.y > viewport.x * 1.12
        army_columns.custom_minimum_size.y = 350 if command_compact else 495
    if army_list_scroll != null:
        army_list_scroll.custom_minimum_size.y = 180 if command_compact else 310
    if army_filter_picker != null:
        army_filter_picker.custom_minimum_size.y = 44 if command_compact else 48
    if army_stats_grid != null:
        army_stats_grid.columns = 1 if command_compact else 2
    for tile in army_stat_cells:
        if is_instance_valid(tile):
            tile.custom_minimum_size.x = 100 if command_compact else 190
    if production_columns != null:
        production_columns.vertical = viewport.y > viewport.x * 1.12
    if production_site_picker != null:
        production_site_picker.custom_minimum_size.y = 44 if command_compact else 48
        production_site_picker.add_theme_font_size_override(
            "font_size",12 if tiny else 16)
    if production_filter_picker != null:
        production_filter_picker.custom_minimum_size.y = 44 if command_compact else 48
    if production_list_scroll != null:
        production_list_scroll.custom_minimum_size.y = 175 if command_compact else 310
    if is_instance_valid(shop_sheet):
        # The list and the unit share the height left under the header, and
        # each one scrolls on its own; side by side unless in portrait.
        var used: float = 142.0 if site_mode else 270.0
        var tall: float = maxf(250.0,viewport.y-used)
        shop_sheet.fit(viewport)
        shop_sheet.custom_minimum_size.y = tall
        production_list_scroll.custom_minimum_size.y = maxf(150.0,tall-(96.0 if site_mode else 190.0)-(56.0 if production_filter_picker.visible else 0.0)) if not production_columns.vertical else 230.0
    if production_compare_scroll != null:
        production_compare_scroll.custom_minimum_size.y = 205 if command_compact else 330
    if production_header_crest != null:
        production_header_crest.custom_minimum_size = (
            Vector2(28,28) if command_compact else Vector2(37,37))
    if production_funds_label != null:
        production_funds_label.add_theme_font_size_override(
            "font_size",12 if tiny else 14)
    for role in production_purchase_buttons:
        var buy: Button = production_purchase_buttons[role]
        buy.custom_minimum_size.y = 44 if command_compact else 48
        buy.add_theme_font_size_override(
            "font_size",12 if tiny else 15)

func _unhandled_key_input(event: InputEvent) -> void:
    if visible and event.is_action_pressed("ui_cancel"):
        close_requested.emit()
        get_viewport().set_input_as_handled()

func _cancel_evolution()->void:
    if is_instance_valid(confirm_row):
        confirm_row.hide()
    confirm_row=null

func _offer(parent:VBoxContainer,caption:String,order:Dictionary,enabled:bool)->void:
    var revision:int = _catalog_revision
    var button:Button = _action(parent,caption,Callable(),enabled)
    button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    if not enabled:
        return
    Chrome.emphasize(button,"primary" if order.action=="power" else "success")
    var row := HBoxContainer.new()
    row.hide()
    parent.add_child(row)
    button.pressed.connect(func():
        if not _catalog_callback_valid(revision,button):
            return
        _cancel_evolution()
        confirm_row=row
        row.show()
        var page:ScrollContainer=tabs.get_current_tab_control()
        _show_confirmation.call_deferred(page,row))
    _action(row,"Cancelar",_cancel_evolution)
    var commit:Button = _action(row,"Confirmar",func():
        if confirm_row!=row or not _catalog_callback_valid(revision,row):
            return
        _cancel_evolution()
        var offsets:Dictionary=_capture_live_scroll()
        if board.develop(order) and order.action=="power":
            close_requested.emit()
            return
        refresh(false)
        if not offsets.is_empty():
            _pending_scroll_restore=offsets
            _restore_live_scroll(_catalog_revision,offsets))
    Chrome.emphasize(commit,"success")

func _show_confirmation(page:ScrollContainer,row:HBoxContainer)->void:
    if is_instance_valid(page) and is_instance_valid(row) and confirm_row==row and page.is_ancestor_of(row):
        page.ensure_control_visible(row)

func _catalog_callback_valid(revision:int,source:Control)->bool:
    return _catalog_action_current(revision,4,source) and board.can_develop()

func _refresh_evolution(commands:VBoxContainer,state:Dictionary,viewer:int)->void:
    _cancel_evolution()
    var eco:Dictionary=state.get("economy",{})
    if not Progress.enabled(eco):
        if is_instance_valid(evolution_body):
            tabs.current_tab=0 if tabs.current_tab==4 else tabs.current_tab
            var old:Control=tabs.get_tab_control(4)
            tabs.remove_child(old)
            old.queue_free()
            evolution_body=null
        return
    if not is_instance_valid(evolution_body):
        evolution_body=_add_page("Evolución")
    _clear(evolution_body)
    var power:Dictionary=Powers.describe(state) if viewer==state.faction else {}
    # It stands out from the other orders only when there is a power to use.
    var ready:bool=power.get("ready",false)
    var access:Button=_action(commands,"✦  EVOLUCIÓN  ·  PODER LISTO" if ready else "✦  EVOLUCIÓN Y PODERES",_open_command_tab.bind(4))
    if ready:
        Chrome.emphasize(access,"success")
    if power.is_empty():
        _description(evolution_body,"Turno rival en curso")
        return
    var unlocked:bool=board.can_develop()
    _heading(evolution_body,Identity.name_for(state,viewer).to_upper()+"   /   "+power.name.to_upper())
    _description(evolution_body,power.description)
    var meter:=ProgressBar.new()
    meter.custom_minimum_size.y=10
    meter.show_percentage=false
    meter.max_value=4
    meter.value=4-power.remaining
    meter.add_theme_stylebox_override("fill",Chrome.box_style(Identity.color_for(state,viewer),Chrome.EDGE_BRIGHT,4,0))
    evolution_body.add_child(meter)
    _description(evolution_body,(power.summary if power.ready else power.reason)+"   ·   Recarga en 4 turnos propios")
    if power.ready:
        _offer(evolution_body,"ACTIVAR  ·  "+power.name,{"action":"power"},unlocked)
    if not unlocked:
        _description(evolution_body,"Termina las órdenes pendientes o espera a tu siguiente turno.")
    var columns:Dictionary=_dashboard_columns(evolution_body,"Desarrollo")
    var rail:BoxContainer=columns.rail
    rail.vertical=size.x<850
    rail.resized.connect(func(): rail.vertical=rail.size.x<780)
    var sites:VBoxContainer=columns.left
    var army:VBoxContainer=columns.right
    _heading(sites,"INSTALACIONES   /   %d CR" % eco.credits[viewer])
    _description(sites,"Producir o mejorar ocupa la instalación este turno. La captura reinicia su nivel.")
    for site in eco.sites:
        if site.owner!=viewer or not Identity.Commands.same(eco,site,Identity.Commands.in_hand(eco,viewer)):
            continue
        var level:int=Progress.tier(site)
        _heading(sites,"%s %s  ·  (%d,%d)" % [_installation_label(site.kind),Progress.LEVELS[level],site.pos.x+1,site.pos.y+1])
        var next:Dictionary=Progress.next_upgrade(eco,site,viewer)
        if level==2:
            _description(sites,"Nivel máximo · "+Progress.benefit(site.kind,level,eco))
        elif next.is_empty():
            _description(sites,"Ocupada este turno")
        else:
            _description(sites,"Nivel "+next.tier+" · "+Progress.benefit(site.kind,level+1,eco))
            _offer(sites,"Mejorar a %s   ·   %d CR" % [next.tier,next.cost],{"action":"upgrade","cell":site.pos},unlocked and eco.credits[viewer]>=next.cost)
    _heading(army,"UNIDADES   /   VETERANÍA")
    _description(army,"1 EXP por PV (máx. 10 por rival), +8 por baja, +6 por primera captura y +4 por suministro. A 15 y 40 EXP sube el ataque, a 80 la defensa. El convoy gana defensa y movilidad.")
    _description(army,"Empieza junto a tu instalación o sobre ella. La mejora consume ambas acciones. En III eliges una rama permanente.")
    for unit in state.units:
        if unit.faction!=viewer or unit.hp<=0 or not Identity.Commands.same(eco,unit,Identity.Commands.in_hand(eco,viewer)):
            continue
        _heading(army,"%s  ·  %s  (%d,%d)" % [unit.id,Roles.label(unit.role),unit.pos.x+1,unit.pos.y+1])
        _description(army,Evolution.label(unit)+"\nATQ %d   DEF %d   MOV %d" % [unit.attack,unit.defense,unit.move_points])
        var offers:Array=Evolution.offers(state,unit)
        if offers.is_empty() and Evolution.level(unit)<2:
            var required:String=Progress.LEVELS[Evolution.level(unit)+1]
            _description(army,"Unidad ocupada" if unit.acted or unit.get("moved",false) else "Requiere "+_installation_label(Economy.producer_for(unit.role,true))+" "+required+" libre")
        for offer in offers:
            offer.action="refit"
            _offer(army,"%s   ·   %d CR" % [offer.title,offer.cost],offer,unlocked and eco.credits[viewer]>=offer.cost)
