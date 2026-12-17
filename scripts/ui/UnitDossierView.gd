extends VBoxContainer
class_name TarvokaUnitDossierView

const UnitIcon = preload("res://scripts/ui/UnitArtIcon.gd")
const VisualStyle = preload("res://scripts/ui/VisualStyle.gd")
const GameUiTheme = preload("res://scripts/ui/GameUiTheme.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const PUBLIC_UNIT_STATS := ["ATQ","DEF","MOV","VIS","ARMA","COB"]

var compact := false
var _header: HBoxContainer
var _icon: Control
var _name: Label
var _status: Label
var _health: ProgressBar
var _health_fill: StyleBoxFlat
var _stats: Label
var _tactics: Label
var _details: Label

# One responsive graphical card for unit/building inspection. Never owns a
# battle action or persistent data; accepts already-authorized view model only.
func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_theme_constant_override("separation",3)
    _header = HBoxContainer.new()
    _header.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _header.add_theme_constant_override("separation",8)
    add_child(_header)
    _icon = UnitIcon.new()
    _icon.custom_minimum_size = Vector2(47,47) if compact else Vector2(70,70)
    _header.add_child(_icon)
    var info := VBoxContainer.new()
    info.mouse_filter = Control.MOUSE_FILTER_IGNORE
    info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _header.add_child(info)
    _name = Label.new()
    _name.add_theme_font_size_override("font_size",14 if compact else 17)
    _name.add_theme_color_override("font_color",Color("#F5D982"))
    _name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    info.add_child(_name)
    _status = Label.new()
    _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _status.add_theme_font_size_override("font_size",12 if compact else 14)
    _status.add_theme_color_override("font_color",Color("#AAC7DB"))
    info.add_child(_status)
    _health = ProgressBar.new()
    _health.show_percentage = false
    _health.custom_minimum_size.y = 12 if compact else 16
    _health.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var gauge_bg := StyleBoxFlat.new()
    gauge_bg.bg_color = Color("#051522")
    gauge_bg.border_color = GameUiTheme.EDGE
    gauge_bg.set_border_width_all(1)
    gauge_bg.set_corner_radius_all(4)
    _health.add_theme_stylebox_override("background",gauge_bg)
    _set_health_tint(1.0)
    info.add_child(_health)
    _stats = Label.new()
    _stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _stats.add_theme_font_size_override("font_size",13 if compact else 15)
    _stats.add_theme_color_override("font_color",Color("#E6EDF3"))
    add_child(_stats)
    _tactics = Label.new()
    _tactics.name = "PerfilTactico"
    _tactics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _tactics.add_theme_font_size_override("font_size",12 if compact else 14)
    _tactics.add_theme_color_override("font_color",Color("#E6EDF3"))
    _tactics.hide()
    add_child(_tactics)
    _details = Label.new()
    _details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _details.add_theme_font_size_override("font_size",12 if compact else 14)
    _details.add_theme_color_override("font_color",Color("#B5CED8"))
    add_child(_details)
    hide()

func _set_health_tint(ratio: float) -> void:
    if _health == null:
        return
    var tint: Color = Color("#2DD793") if ratio > 0.55 else (Color("#F4C33C") if ratio > 0.28 else Color("#ED5963"))
    if _health_fill == null:
        _health_fill = StyleBoxFlat.new()
        _health_fill.bg_color = tint
        _health_fill.set_corner_radius_all(4)
        _health.add_theme_stylebox_override("fill",_health_fill)
    elif _health_fill.bg_color != tint:
        _health_fill.bg_color = tint

func bind_dossier(data: Dictionary, faction_tint: Variant = null) -> void:
    var raw_kind: Variant=data.get("kind")
    if not raw_kind is String or raw_kind not in ["friendly","enemy","building"]:
        _clear_projection()
        return
    var kind: String=raw_kind
    var is_unit: bool = kind in ["friendly","enemy"]
    if is_unit and (not data.get("hp") is int or not data.get("max_hp") is int or data["hp"]<0 or data["max_hp"]<1 or data["hp"]>data["max_hp"] or not data.get("role") is String or (data.has("faction") and (not data["faction"] is int or data["faction"] not in [0,1]))):
        _clear_projection()
        return
    var site: Variant = data.get("site_kind")
    _icon.visible = is_unit or (site is String and site in UnitIcon.Catalog.SITES)
    if not is_unit and _icon.visible:
        var color: Color = faction_tint if data.get("owner") in ["Aliado","Rival"] and faction_tint is Color else Color.WHITE
        _icon.configure(site,color)
    _health.visible = is_unit
    _name.text = str(data.get("name",""))
    # Enemy dossiers never accept stale friendly action/supply text.
    _status.text = "Alcance y cobertura conocidos · suministros desconocidos" if kind=="enemy" else str(data.get("status",data.get("owner","")))
    if is_unit:
        # Allegiance is relative to the viewer; the visual faction belongs
        # to the actual engine side. Main passes its resolved public palette.
        # Older standalone cards omit faction; preserve neutral tint rather
        # than coercing absence into a confirmed engine side.
        var side: Variant = data.get("faction")
        var tint: Color = faction_tint if faction_tint is Color else (VisualStyle.faction_color(side) if side is int and side in [0,1] else Color.WHITE)
        var role: String = str(data.get("role","line"))
        if _icon.get("role") != role or _icon.get("faction_tint") != tint:
            _icon.call("configure",role,tint)
        var current: int = maxi(0,int(data.get("hp",0)))
        var full: int = maxi(1,int(data.get("max_hp",current)))
        _health.max_value = full
        _health.value = mini(current,full)
        _set_health_tint(float(current)/float(full))
        _name.text += " · HP %d/%d" % [current,full]
    var values: Variant=data.get("stats",[])
    var portions: PackedStringArray = []
    for entry in (values if values is Array else []):
        if not entry is Dictionary or not entry.get("name") is String or not entry.get("value") is String:
            continue
        if kind=="enemy" and entry["name"] not in PUBLIC_UNIT_STATS:
            continue
        portions.append("%s %s" % [entry["name"],entry["value"]])
    if compact and portions.size() > 4:
        _stats.text = "  ·  ".join(portions.slice(0,4))
    else:
        _stats.text = "  ·  ".join(portions)
    # U1: rule-derived "can attack / range / moves by" lines. Compact cards
    # keep the first view scroll-free with target permission and range only.
    var tactic_lines: PackedStringArray = []
    var raw_tactics: Variant = data.get("tactics")
    if is_unit and raw_tactics is Array:
        for line in raw_tactics.slice(0,2 if compact else 3):
            if line is String and not line.is_empty():
                tactic_lines.append(line)
    _tactics.text = "\n".join(tactic_lines)
    _tactics.visible = not tactic_lines.is_empty()
    var extras: PackedStringArray = []
    if kind=="friendly":
        if _valid_stock(data,"ammo"):
            extras.append("Munición %d/%d" % [data["ammo"],data["ammo_max"]])
        if _valid_stock(data,"fuel"):
            extras.append("Combustible %d/%d" % [data["fuel"],data["fuel_max"]])
    if not compact:
        extras.append(Roles.counter_description(data["role"]) if kind=="enemy" else str(data.get("note","")))
    _details.text = "  ·  ".join(extras)
    _details.visible = not _details.text.is_empty()
    show()

static func _valid_stock(data: Dictionary,field: String) -> bool:
    var amount: Variant=data.get(field)
    var capacity: Variant=data.get(field+"_max")
    return amount is int and capacity is int and amount>=0 and capacity>=amount and capacity>0

func _clear_projection() -> void:
    _icon.hide()
    _health.hide()
    _name.text=""
    _status.text=""
    _stats.text=""
    _tactics.text=""
    _tactics.hide()
    _details.text=""
    _details.hide()
    hide()
