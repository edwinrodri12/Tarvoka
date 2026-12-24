extends PanelContainer
class_name TarvokaBuildingInfoPanel

# One reusable native Godot panel for friendly, hostile and neutral sites.
# All information comes from fog-filtered SiteInteractionData; only the real
# command-center production flow may create a unit or spend resources.
signal production_requested(site_pos: Vector2i)
signal close_requested

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Factions = preload("res://scripts/ui/VisualStyle.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

const FUNCTIONS := {
    "city":"Centro urbano. Su control proporciona ingresos a cada nuevo turno del propietario.",
    "factory":"Produce toda la infantería: guardia, baluarte y especialistas.",
    "armor_plant":"Taller de Blindados. Produce vehículos blindados y tanques según el nivel de la instalación y las reglas de la partida.",
    "artillery_depot":"Especialidad de artillería del Taller de Blindados. Produce artillería, lanzacohetes y defensa antiaérea; conserva su catálogo propio.",
    "drone_center":"Produce drones de reconocimiento, FPV y munición merodeadora según el nivel. Reabastece a las unidades aéreas.",
    "airbase":"Produce drones de combate, helicópteros y aviones según el nivel. Reabastece a las unidades aéreas.",
    "shipyard":"Instalación naval: produce barcos y unidades marítimas."
}
const STATUS := {
    "ready":"Lista para producir",
    "used":"Producción utilizada este turno",
    "wait":"Esperando turno disponible",
    "funds":"Créditos insuficientes",
    "blocked":"Producción bloqueada",
    "capture":"Captura en curso",
    "unknown":"Sin información de producción",
    "city":"Genera recursos, no unidades"
}

var site_pos: Vector2i = Vector2i(-1,-1)
var title_label: Label
var owner_label: Label
var function_label: Label
var status_label: Label
var production_button: Button
var close_button: Button
var emblem: TextureRect
var category_label: Label
var income_label: Label
var capture_label: Label
var corner_label: Label
var _info_scroll: ScrollContainer
var _bound_accent: Color = Color.TRANSPARENT
var _bound_emblem: int = -2
var _production_allowed: bool = false

func _make_text(parent: Node, value: String, size: int, tint: Color) -> Label:
    var item := Label.new()
    item.text = value
    item.add_theme_font_size_override("font_size",size)
    item.add_theme_color_override("font_color",tint)
    item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    item.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(item)
    return item

func _ready() -> void:
    name = "FichaEdificioSeleccionado"
    mouse_filter = Control.MOUSE_FILTER_STOP
    add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#091B2AF4"),Chrome.EDGE_BRIGHT,12,10))
    var shell := VBoxContainer.new()
    shell.name = "PantallaDeEdificio"
    shell.add_theme_constant_override("separation",7)
    add_child(shell)

    var top := HBoxContainer.new()
    top.add_theme_constant_override("separation",7)
    shell.add_child(top)
    var emblem_frame := PanelContainer.new()
    emblem_frame.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#10283A"),Chrome.EDGE,8,5))
    top.add_child(emblem_frame)
    emblem = TextureRect.new()
    emblem.custom_minimum_size = Vector2(45,45)
    emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
    emblem_frame.add_child(emblem)
    var identity := VBoxContainer.new()
    identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    identity.add_theme_constant_override("separation",2)
    top.add_child(identity)
    _make_text(identity,"TARVOKA  /  INSTALACIÓN",10,Chrome.MUTED)
    title_label = _make_text(identity,"EDIFICIO",18,Chrome.TEXT)
    # A wrapping label that also clips has no height of its own: the name of
    # the building was never seen.
    title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
    title_label.clip_text = true
    title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    close_button = Button.new()
    close_button.name = "CerrarFichaEdificio"
    close_button.text = "✕"
    close_button.custom_minimum_size = Vector2(44,44)
    close_button.tooltip_text = "Cerrar ficha"
    close_button.pressed.connect(_request_close)
    top.add_child(close_button)

    var separator := HSeparator.new()
    shell.add_child(separator)

    _info_scroll = ScrollContainer.new()
    _info_scroll.name = "DatosDesplazablesDeEdificio"
    _info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _info_scroll.custom_minimum_size.y = 44.0
    _info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _info_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
    shell.add_child(_info_scroll)
    var info := VBoxContainer.new()
    info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    info.add_theme_constant_override("separation",6)
    _info_scroll.add_child(info)

    # Keep the action and close controls fixed; let long ownership labels
    # wrap in the same scroll area as the installation data.
    var allegiance := PanelContainer.new()
    allegiance.name = "IdentidadDeInstalacion"
    allegiance.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#132C3C"),Chrome.EDGE,6,7))
    info.add_child(allegiance)
    owner_label = _make_text(allegiance,"PROPIETARIO",13,Chrome.TEXT)

    category_label = _make_text(info,"TIPO DE EDIFICIO",12,Chrome.GOLD)
    function_label = _make_text(info,"",13,Chrome.TEXT)

    var vital := PanelContainer.new()
    vital.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#102637"),Chrome.EDGE,7,7))
    info.add_child(vital)
    var columns := VBoxContainer.new()
    columns.add_theme_constant_override("separation",5)
    vital.add_child(columns)
    income_label = _make_text(columns,"",13,Chrome.GOLD)
    status_label = _make_text(columns,"",13,Chrome.TEXT)
    corner_label = _make_text(columns,"",12,Chrome.MUTED)
    capture_label = _make_text(info,"",12,Chrome.MUTED)

    production_button = Button.new()
    production_button.name = "AbrirCompraDeUnidades"
    production_button.text = "VER UNIDADES Y PRECIOS  ›"
    production_button.tooltip_text = "Abre el catálogo original, sin comprar automáticamente"
    production_button.custom_minimum_size.y = 48
    production_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    production_button.pressed.connect(_request_production)
    Chrome.emphasize(production_button,"primary")
    shell.add_child(production_button)
    hide()

func bind_site(data: Dictionary, can_open_catalog: bool) -> void:
    _production_allowed=false
    var valid: Variant=data.get("valid")
    var position: Variant=data.get("pos")
    var raw_kind: Variant=data.get("kind")
    if not valid is bool or not valid or not position is Vector2i or position.x<0 or position.y<0 or not raw_kind is String or not FUNCTIONS.has(raw_kind):
        site_pos = Vector2i(-1,-1)
        production_button.hide()
        production_button.disabled = true
        _bound_emblem=-1
        emblem.texture=null
        emblem.hide()
        hide()
        return
    var next_pos: Vector2i = position
    if next_pos != site_pos or not visible:
        _info_scroll.scroll_vertical = 0
    site_pos = next_pos
    var raw_phase: Variant=data.get("action_phase")
    var phase: String=raw_phase if raw_phase is String and raw_phase in ["active","review"] else "unavailable"
    var active: bool = phase == "active"
    var kind: String = raw_kind
    var raw_owner: Variant=data.get("owner")
    var raw_known: Variant=data.get("owner_known")
    var known: bool=raw_known is bool and raw_known and raw_owner is int and raw_owner in [-1,0,1]
    var owner: int=raw_owner if known else -2
    var raw_friendly: Variant=data.get("friendly")
    var friendly: bool=known and owner in [0,1] and raw_friendly is bool and raw_friendly
    var owner_text := "SIN CONFIRMAR"
    if known:
        match owner:
            -1: owner_text = "NEUTRAL"
            0,1: owner_text = "ALIADO" if friendly else "ENEMIGO"
    var accent: Color = (
        Chrome.GREEN if friendly else
        Chrome.RED if known and owner in [0,1] else Chrome.GOLD)
    # The same panel changes its accent by actual ownership: green ally,
    # red adversary, amber neutral/unknown. No invented building levels.
    # Keep only the current presentation resources; no unbounded per-site
    # cache. Rebind the crest when public ownership becomes unknown or changes.
    if _bound_accent != accent:
        _bound_accent = accent
        add_theme_stylebox_override("panel",
            Chrome.box_style(Color("#091B2AF4"),accent,12,10))
        status_label.add_theme_color_override("font_color",accent.lightened(0.35))
        owner_label.add_theme_color_override("font_color",accent.lightened(0.35))
    var raw_emblem: Variant=data.get("owner_emblem")
    var emblem_id: int=raw_emblem if known and owner in [0,1] and raw_emblem is int and raw_emblem>=0 and raw_emblem<8 else -1
    if emblem_id != _bound_emblem or (emblem_id>=0 and emblem.texture==null):
        _bound_emblem = emblem_id
        emblem.texture = Factions.emblem_texture(emblem_id) if emblem_id>=0 else null
    emblem.visible = emblem.texture != null
    emblem.get_parent().visible = emblem.visible
    title_label.text = str(data.get("title","Instalación")).to_upper()
    title_label.tooltip_text = title_label.text
    var raw_name: Variant=data.get("owner_name")
    var owner_name: String=raw_name if known and owner in [0,1] and raw_name is String else ""
    owner_label.text = "PROPIETARIO: %s%s" % [
        owner_text,("  ·  "+owner_name) if known and not owner_name.is_empty() else ""]
    category_label.text = "TIPO  ·  "+("TALLER / ARTILLERÍA" if kind=="artillery_depot" else preload("res://scripts/ui/SiteNames.gd").of(kind).to_upper())
    function_label.text = str(FUNCTIONS.get(kind,"Instalación estratégica del mapa."))
    income_label.visible = kind=="city"
    var income: Variant=data.get("income")
    income_label.text = ("INGRESOS: +%d créditos/turno" if active else "INGRESO BASE: +%d créditos/turno · solo consulta") % income if Economy.valid_city_income(income) else "INGRESOS: No confirmados"
    var raw_status: Variant=data.get("status")
    var raw_pending: Variant=data.get("capture_pending")
    var pending: bool=active and known and not friendly and raw_pending is bool and raw_pending and raw_status is String and raw_status=="capture"
    var status: String=raw_status if raw_status is String and (friendly or (kind=="city" and raw_status=="city")) else "unknown"
    if status=="capture" and not pending:
        status="unknown"
    status_label.text = "ESTADO: "+str(STATUS.get(status,"No disponible"))
    if pending:
        status_label.text = "ESTADO: Captura en curso"
    if not friendly and kind!="city" and not pending:
        status_label.text = "ESTADO: No puedes producir sin conquistar esta instalación"
    corner_label.text = "UBICACIÓN  ·  CASILLA %d, %d" % [site_pos.x+1,site_pos.y+1]
    capture_label.text = (
        "La infantería la conquista en 2 turnos completos sobre ella (menos vida, más turnos). Si sale o cae, se reinicia."
        if not friendly else
        "Controlada por tu facción. Mantén su posición para conservarla.")
    if pending:
        var left: Variant=data.get("capture_left")
        var strength: Variant=data.get("capture_strength")
        if left is int and left>0 and left<=Economy.CAPTURE_POINTS and strength is int and strength>0 and strength<=Economy.CAPTURE_STRENGTH:
            var turns: int=ceili(float(left)/strength)
            status_label.text="CAPTURA · %d/%d puntos" % [Economy.CAPTURE_POINTS-left,Economy.CAPTURE_POINTS]
            capture_label.text="%s · +%d puntos por turno con la vida actual. Mantén la posición." % [
                "Falta 1 turno" if turns==1 else "Faltan %d turnos" % turns,strength]
    elif active and not friendly and kind=="shipyard":
        capture_label.text = "Coloca infantería en la orilla junto al astillero. Un buque rival en el muelle bloquea la captura."
    if not active:
        status_label.text = "ESTADO: Partida terminada · Solo revisión" if phase == "review" else "ESTADO: Acciones no disponibles"
        capture_label.text = "Consulta la propiedad final de la instalación." if phase == "review" else "No se pueden ejecutar acciones en este estado."
    var production: Variant=data.get("production")
    production_button.visible = active and kind in Economy.MODERN_PRODUCERS and friendly and production is bool and production
    _production_allowed=production_button.visible and can_open_catalog
    production_button.disabled = not _production_allowed
    show()

func _request_production() -> void:
    if not _production_allowed or not is_visible_in_tree() or site_pos == Vector2i(-1,-1) or not production_button.is_visible_in_tree() or production_button.disabled:
        return
    production_requested.emit(site_pos)

func _request_close() -> void:
    # A stale hidden card must not mark a newly inspected site dismissed.
    # Closing is legal in review as well as in an active battle.
    if not is_visible_in_tree() or site_pos == Vector2i(-1,-1) or not close_button.is_visible_in_tree() or close_button.disabled:
        return
    close_requested.emit()
