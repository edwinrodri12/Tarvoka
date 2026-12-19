extends PanelContainer
class_name TarvokaUnitDetailPanel

signal close_requested

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const ArtIcon = preload("res://scripts/ui/UnitArtIcon.gd")
const Factions = preload("res://scripts/ui/VisualStyle.gd")
const RangeDiagram = preload("res://scripts/ui/UnitRangeDiagram.gd")

var inspected_id: String = ""
var title_label: Label
var subtitle_label: Label
var status_label: Label
var health: ProgressBar
var health_caption: Label
var icon: Control
var stats_grid: GridContainer
var note_label: Label
var features_label: Label
var level_label: Label
var close_button: Button
var detail_scroll: ScrollContainer
var range_section: VBoxContainer
var range_diagram: Control
var range_legend: Label
var strengths_label: Label
var weaknesses_label: Label
var _stat_names: Array[String] = []
var _stat_values: Array[Label] = []

func _txt(parent: Node, value: String, size: int, tint: Color) -> Label:
    var label:=Label.new()
    label.text=value
    label.add_theme_font_size_override("font_size",size)
    label.add_theme_color_override("font_color",tint)
    label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    label.mouse_filter=Control.MOUSE_FILTER_IGNORE
    parent.add_child(label)
    return label

func _ready() -> void:
    name="FichaDetalladaDeUnidad"
    mouse_filter=Control.MOUSE_FILTER_STOP
    add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#091C2FF8"),Chrome.EDGE_BRIGHT,12,10))
    var body:=VBoxContainer.new()
    body.add_theme_constant_override("separation",7)
    add_child(body)

    var top:=HBoxContainer.new()
    top.add_theme_constant_override("separation",8)
    body.add_child(top)
    icon=ArtIcon.new()
    icon.custom_minimum_size=Vector2(72,72)
    top.add_child(icon)
    var titles:=VBoxContainer.new()
    titles.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    titles.add_theme_constant_override("separation",2)
    top.add_child(titles)
    _txt(titles,"TARVOKA  /  UNIDAD",10,Chrome.MUTED)
    title_label=_txt(titles,"UNIDAD",18,Chrome.GOLD)
    title_label.clip_text=true
    title_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
    close_button=Button.new()
    close_button.name="CerrarFichaDeUnidad"
    close_button.text="✕"
    close_button.custom_minimum_size=Vector2(44,44)
    close_button.pressed.connect(_request_close)
    top.add_child(close_button)

    # Keep the close control fixed and put every long or variable-height
    # field inside a scroll area, including identity and health.
    detail_scroll=ScrollContainer.new()
    detail_scroll.name="EstadisticasDesplazablesDeUnidad"
    detail_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
    detail_scroll.custom_minimum_size.y=44.0
    detail_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    body.add_child(detail_scroll)
    var details:=VBoxContainer.new()
    details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    details.add_theme_constant_override("separation",8)
    detail_scroll.add_child(details)
    subtitle_label=_txt(details,"",12,Chrome.TEXT)
    var strip:=PanelContainer.new()
    strip.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#102C40"),Chrome.EDGE,7,7))
    details.add_child(strip)
    var health_col:=VBoxContainer.new()
    health_col.add_theme_constant_override("separation",4)
    strip.add_child(health_col)
    health_caption=_txt(health_col,"VIDA",14,Chrome.TEXT)
    health=ProgressBar.new()
    health.show_percentage=false
    health.custom_minimum_size.y=17
    health_col.add_child(health)
    status_label=_txt(health_col,"",12,Chrome.GOLD)

    _txt(details,"CARACTERÍSTICAS DE COMBATE",12,Chrome.GOLD)
    stats_grid=GridContainer.new()
    stats_grid.name="TablaRealDeEstadisticas"
    stats_grid.columns=2
    stats_grid.add_theme_constant_override("h_separation",8)
    stats_grid.add_theme_constant_override("v_separation",6)
    details.add_child(stats_grid)
    level_label=_txt(details,"",12,Chrome.MUTED)
    range_section=VBoxContainer.new()
    range_section.name="SegundaVistaAlcance"
    range_section.add_theme_constant_override("separation",4)
    details.add_child(range_section)
    _txt(range_section,"ALCANCE Y MOVIMIENTO",12,Chrome.GOLD)
    var diagram_row:=HBoxContainer.new()
    diagram_row.add_theme_constant_override("separation",8)
    range_section.add_child(diagram_row)
    range_diagram=RangeDiagram.new()
    range_diagram.name="DiagramaDeAlcance"
    diagram_row.add_child(range_diagram)
    range_legend=_txt(diagram_row,"",11,Chrome.TEXT)
    range_legend.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    _txt(details,"FORTALEZAS (SEGÚN LAS REGLAS)",12,Chrome.GOLD)
    strengths_label=_txt(details,"",12,Chrome.TEXT)
    strengths_label.name="FortalezasJustificadas"
    _txt(details,"DEBILIDADES (SEGÚN LAS REGLAS)",12,Chrome.GOLD)
    weaknesses_label=_txt(details,"",12,Chrome.TEXT)
    weaknesses_label.name="DebilidadesJustificadas"
    _txt(details,"CAPACIDADES Y CONDICIONES",12,Chrome.GOLD)
    features_label=_txt(details,"",12,Chrome.TEXT)
    _txt(details,"VENTAJAS Y LIMITACIONES",12,Chrome.GOLD)
    note_label=_txt(details,"",12,Chrome.TEXT)
    hide()

func _stat_item(pair: Dictionary) -> Label:
    var box:=PanelContainer.new()
    box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    box.add_theme_stylebox_override("panel",
        Chrome.box_style(Color("#122C3B"),Chrome.EDGE,6,6))
    stats_grid.add_child(box)
    var data:=VBoxContainer.new()
    data.add_theme_constant_override("separation",2)
    box.add_child(data)
    _txt(data,str(pair.get("name","")),10,Chrome.MUTED)
    return _txt(data,str(pair.get("value","—")),15,Chrome.TEXT)

# Reuse the actual native labels on every refresh with the same stat
# schema. Values can change independently of the unit identity.
func _bind_stats(raw: Variant) -> void:
    var pairs: Array = []
    var names: Array[String] = []
    if raw is Array:
        for pair in raw:
            if pair is Dictionary:
                pairs.append(pair)
                names.append(str(pair.get("name","")))
    if names != _stat_names or _stat_values.size() != names.size():
        _stat_values.clear()
        for child in stats_grid.get_children():
            stats_grid.remove_child(child)
            child.queue_free()
        _stat_names = names
        for pair in pairs:
            _stat_values.append(_stat_item(pair))
        return
    for index in range(pairs.size()):
        var value: String = str(pairs[index].get("value","—"))
        if _stat_values[index].text != value:
            _stat_values[index].text = value

func _request_close() -> void:
    if inspected_id.is_empty() or not is_visible_in_tree() or not close_button.is_visible_in_tree() or close_button.disabled:
        return
    close_requested.emit()

# The panel is a consumer of FullUnitData, never a source of identity.
# Keep a malformed or stale projection from retaining a private stat tree
# or authorizing a close callback for the previously selected unit.
static func _valid_projection(data: Dictionary) -> bool:
    if not data.get("kind") is String or data["kind"]!="friendly":
        return false
    var uid: Variant=data.get("unit_id")
    if not uid is String or uid.is_empty() or uid.length()>64:
        return false
    if not data.get("faction") is int or data["faction"] not in [0,1]:
        return false
    if not data.get("hp") is int or not data.get("max_hp") is int or data["hp"]<=0 or data["max_hp"]<data["hp"]:
        return false
    if not data.get("faction_color") is Color:
        return false
    for field in ["name","role","code","domain_label","faction_name","status","level_label","note"]:
        if not data.get(field) is String:
            return false
    if not data.get("features") is Array and not data.get("features") is PackedStringArray:
        return false
    for feature in data["features"]:
        if not feature is String:
            return false
    if not data.get("stat_pairs") is Array or data["stat_pairs"].is_empty() or data["stat_pairs"].size()>32:
        return false
    var seen: Dictionary={}
    for pair in data["stat_pairs"]:
        if not pair is Dictionary or not pair.get("name") is String or pair["name"].is_empty() or seen.has(pair["name"]) or not pair.get("value") is String:
            return false
        seen[pair["name"]]=true
    return true

func _clear_projection() -> void:
    inspected_id=""
    hide()
    title_label.text=""
    title_label.tooltip_text=""
    subtitle_label.text=""
    health_caption.text=""
    status_label.text=""
    level_label.text=""
    features_label.text=""
    note_label.text=""
    strengths_label.text=""
    weaknesses_label.text=""
    range_legend.text=""
    range_diagram.call("configure",0,1,1,false,false)
    range_section.hide()
    health.max_value=1
    health.value=0
    icon.hide()
    _bind_stats([])
    detail_scroll.scroll_vertical=0

func bind_dossier(data: Dictionary) -> void:
    if not _valid_projection(data):
        _clear_projection()
        return
    var next_id: String=data["unit_id"]
    icon.show()
    if next_id!=inspected_id or not visible:
        detail_scroll.scroll_vertical=0
    inspected_id=next_id
    title_label.text=str(data.get("name","Unidad")).to_upper()
    title_label.tooltip_text=title_label.text
    subtitle_label.text="%s  ·  %s  ·  %s  ·  ID %s" % [
        str(data.get("code","")),str(data.get("domain_label","")),
        str(data.get("faction_name","")),inspected_id]
    var role: String = str(data.get("role","line"))
    var tint: Color = data.get("faction_color",Chrome.BLUE)
    if icon.get("role") != role or icon.get("faction_tint") != tint:
        icon.call("configure",role,tint)
    var hp: int=maxi(0,int(data.get("hp",0)))
    var cap: int=maxi(1,int(data.get("max_hp",hp)))
    health.max_value=cap
    health.value=mini(hp,cap)
    health_caption.text="PUNTOS DE VIDA: %d / %d" % [hp,cap]
    status_label.text="ESTADO: "+str(data.get("status",""))
    _bind_stats(data.get("stat_pairs",[]))
    var level: String=str(data.get("level_label",""))
    level_label.text="VETERANCIA: %s" % level if not level.is_empty() else (
        "VETERANCIA: aún no registrada en esta versión")
    var features: PackedStringArray=[]
    for item in data.get("features",[]):
        features.append(str(item))
    features_label.text="\n".join(features)
    note_label.text=str(data.get("note","Sin bonificaciones especiales registradas."))
    strengths_label.text="\n".join(_strings(data.get("strengths",[])))
    weaknesses_label.text="\n".join(_strings(data.get("weaknesses",[])))
    var diagram: Variant=data.get("range_diagram")
    if diagram is Dictionary and diagram.get("move") is int and diagram.get("min") is int and diagram.get("max") is int:
        range_diagram.call("configure",diagram["move"],diagram["min"],diagram["max"],
            bool(diagram.get("armed",false)),bool(diagram.get("one_way",false)),str(diagram.get("surface","llanura")))
        range_legend.text="\n".join(range_diagram.call("legend"))
        range_section.show()
    else:
        range_section.hide()
    show()

static func _strings(raw: Variant) -> PackedStringArray:
    var lines: PackedStringArray=[]
    if raw is Array or raw is PackedStringArray:
        for item in raw:
            if item is String:
                lines.append("• "+item)
    return lines
