extends VBoxContainer
class_name TarvokaUnitComparisonView

const UnitIcon = preload("res://scripts/ui/UnitArtIcon.gd")
const VisualStyle = preload("res://scripts/ui/VisualStyle.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const METRICS := [["hp","VIDA"],["attack","ATAQUE"],["defense","DEFENSA"],["move","MOVIMIENTO"],["vision","VISIÓN"],["range_min","ALCANCE MÍN."],["range_max","ALCANCE MÁX."],["price","PRECIO"]]

var _content: VBoxContainer
var _rendered_projection: Dictionary={}
var _rendered_tint: Color=Color.TRANSPARENT

func _ready() -> void:
    add_theme_constant_override("separation",5)
    mouse_filter = Control.MOUSE_FILTER_PASS
    _content = VBoxContainer.new()
    _content.add_theme_constant_override("separation",4)
    add_child(_content)

func _clear() -> void:
    _rendered_projection.clear()
    for child in _content.get_children():
        _content.remove_child(child)
        child.queue_free()

func _text(parent: Container, value: String, size: int = 14, tint: Color = Color("#E0E9EF")) -> Label:
    var label := Label.new()
    label.text = value
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size",size)
    label.add_theme_color_override("font_color",tint)
    parent.add_child(label)
    return label

func _domain_text(source: String) -> String:
    return source.replace("ground","tierra").replace("air","aire").replace("naval","mar")

func _portrait(parent: Container, data: Dictionary, side: String, tint: Color) -> void:
    var cell := VBoxContainer.new()
    cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    parent.add_child(cell)
    _text(cell,side,13,Color("#F1D58C"))
    var visual := HBoxContainer.new()
    cell.add_child(visual)
    var icon := UnitIcon.new()
    icon.custom_minimum_size = Vector2(50,50)
    visual.add_child(icon)
    icon.configure(str(data.get("role","line")),tint)
    var labels := VBoxContainer.new()
    labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    visual.add_child(labels)
    _text(labels,str(data.get("name","")),15)
    _text(labels,"%d cr." % int(data.get("price",0)),14,Color("#F1D58C"))
    _text(labels,"%s · Blanco: %s" % [
        _domain_text(str(data.get("domain",""))),
        _domain_text(str(data.get("targets","")))
    ],12)
    var logistics: PackedStringArray = []
    if int(data.get("ammo_capacity",0)) > 0:
        logistics.append("Mun. %d" % int(data["ammo_capacity"]))
    if int(data.get("fuel_capacity",0)) > 0:
        logistics.append("Gas. %d" % int(data["fuel_capacity"]))
    if bool(data.get("can_capture",false)):
        logistics.append("Conquista")
    if bool(data.get("road_fast",false)):
        logistics.append("Carretera x2")
    if not logistics.is_empty():
        _text(cell," · ".join(logistics),12,Color("#B3D2C3"))

# Fixed-width labels avoid the Godot GridContainer shrink-to-one-character
# issue when attribute names and two values share a compact landscape panel.
func _metric_row(parent: VBoxContainer, title: String, a: String, b: String = "", header: bool = false) -> void:
    var row := HBoxContainer.new()
    row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_theme_constant_override("separation",8)
    parent.add_child(row)
    var metric := _text(row,title,12,Color("#F1D58C") if header else Color("#B3CEDD"))
    metric.custom_minimum_size.x = 148
    metric.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    metric.autowrap_mode = TextServer.AUTOWRAP_OFF
    metric.clip_text = true
    var value_a := _text(row,a,14,Color("#F1D58C") if header else Color("#E0E9EF"))
    value_a.custom_minimum_size.x = 62
    value_a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    value_a.autowrap_mode = TextServer.AUTOWRAP_OFF
    if not b.is_empty():
        var value_b := _text(row,b,14,Color("#F1D58C") if header else Color("#E0E9EF"))
        value_b.custom_minimum_size.x = 62
        value_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        value_b.autowrap_mode = TextServer.AUTOWRAP_OFF

# Atomic, read-only presentation validation. A caller may adjust the
# availability reason for UI locks, but the typed row values must agree
# with their corresponding portraits and never silently become zero.
static func _valid_candidate(data: Dictionary) -> bool:
    if not data.get("role") is String or not Roles.valid(data["role"]) or not data.get("domain") is String or not Domains.valid_domain(data["domain"]):
        return false
    for field in ["name","targets","note","reason"]:
        if not data.get(field) is String or data[field].is_empty():
            return false
    for field in ["available","can_capture","road_fast"]:
        if not data.get(field) is bool:
            return false
    for field in ["hp","attack","defense","move","vision","range_min","range_max","price","funds","ammo_capacity","fuel_capacity"]:
        if not data.get(field) is int or data[field]<0:
            return false
    return data["hp"]>0 and data["range_min"]>=1 and data["range_max"]>=data["range_min"]

static func _valid_projection(result: Dictionary) -> bool:
    if not result.get("left") is Dictionary or not result.get("right") is Dictionary or not result.get("rows") is Array:
        return false
    var left:Dictionary=result["left"]
    var right:Dictionary=result["right"]
    if not _valid_candidate(left) or (not right.is_empty() and not _valid_candidate(right)):
        return false
    if not right.is_empty() and left["funds"]!=right["funds"]:
        return false
    if result["rows"].size()!=METRICS.size():
        return false
    for i in range(METRICS.size()):
        var entry:Variant=result["rows"][i]
        var field:String=METRICS[i][0]
        if not entry is Dictionary or not entry.get("metric") is String or entry["metric"]!=METRICS[i][1]:
            return false
        for key in ["left","right","difference"]:
            if not entry.get(key) is int:
                return false
        var expected_right:int=right[field] if not right.is_empty() else -1
        var expected_delta:int=left[field]-expected_right if not right.is_empty() else 0
        if entry["left"]!=left[field] or entry["right"]!=expected_right or entry["difference"]!=expected_delta:
            return false
    return true

# Render ONLY actual producer-eligible roles already authorized by the model.
# The comparison is informational: there are no clickable purchase surfaces.
func show_comparison(result: Dictionary, tint: Color = Color("#2375F3")) -> void:
    # Reflow and catalog refresh can deliver the same quote repeatedly.
    # Retain labels, icons, table and scroll geometry on equal projections;
    # own the cache so caller mutation cannot disguise a changed quote.
    if not result.is_empty() and result==_rendered_projection and tint==_rendered_tint and _content.get_child_count()>0:
        show()
        return
    _clear()
    if not _valid_projection(result):
        hide()
        return
    var left: Dictionary = result["left"]
    var right: Dictionary = result["right"]
    _text(_content,"COMPARADOR DE UNIDADES",17,Color("#F1D58C"))
    var columns := HBoxContainer.new()
    columns.add_theme_constant_override("separation",6)
    _content.add_child(columns)
    _portrait(columns,left,"A · Selección",tint)
    if not right.is_empty():
        _portrait(columns,right,"B · Comparación",tint)
    var metrics := VBoxContainer.new()
    metrics.name = "TablaComparativa"
    metrics.add_theme_constant_override("separation",5)
    _content.add_child(metrics)
    _metric_row(metrics,"ATRIBUTO","A","B" if not right.is_empty() else "",true)
    for entry in result.get("rows",[]):
        if not entry is Dictionary:
            continue
        _metric_row(metrics,str(entry["metric"]),str(entry["left"]),
            str(entry["right"]) if not right.is_empty() else "")
    _text(_content,"A: %s" % str(left.get("reason","")),13,
        Color("#A9DBAF") if bool(left.get("available",false)) else Color("#EEBC91"))
    _text(_content,"Función A: %s" % str(left.get("note","")),13)
    if not right.is_empty():
        _text(_content,"B: %s" % str(right.get("reason","")),13,
            Color("#A9DBAF") if bool(right.get("available",false)) else Color("#EEBC91"))
        _text(_content,"Función B: %s" % str(right.get("note","")),13)
        _text(_content,"El valor más alto no siempre es mejor: precio, objetivos y alcance mínimo importan.",12,Color("#AFC5D2"))
    _rendered_projection=result.duplicate(true)
    _rendered_tint=tint
    show()
