extends PanelContainer
class_name TarvokaDestinationComparisonPanel

signal destination_chosen(cell: Vector2i)

# 1-3 actual legal endpoints, each with a two-stage "Preparar" button.
# No movement is committed here. Built once; updates are presentation-only.
var compact := false
var title_label: Label
var note_label: Label
var line_labels: Array[Label] = []
var choose_buttons: Array[Button] = []
var line_rows: Array[HBoxContainer] = []
var _cells: Array[Vector2i] = []
var rows_scroll: ScrollContainer

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_PASS
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.035,0.100,0.150,0.95)
    style.border_color = Color("#D3B46D")
    style.set_border_width_all(1)
    style.set_corner_radius_all(8)
    style.content_margin_left = 9
    style.content_margin_right = 9
    style.content_margin_top = 6
    style.content_margin_bottom = 6
    add_theme_stylebox_override("panel",style)
    var stack := VBoxContainer.new()
    stack.add_theme_constant_override("separation",3)
    stack.mouse_filter = Control.MOUSE_FILTER_PASS
    add_child(stack)
    title_label = _label(stack,15 if not compact else 13,Color("#F4D994"))
    var row_parent: VBoxContainer = stack
    if compact:
        rows_scroll = ScrollContainer.new()
        rows_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
        rows_scroll.custom_minimum_size.y = 48
        rows_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
        stack.add_child(rows_scroll)
        row_parent = VBoxContainer.new()
        row_parent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row_parent.add_theme_constant_override("separation",3)
        rows_scroll.add_child(row_parent)
    for i in range(3):
        var line := HBoxContainer.new()
        line.add_theme_constant_override("separation",7)
        row_parent.add_child(line)
        line_rows.append(line)
        var label: Label = _label(line,13 if not compact else 12,Color("#DAE7EF"))
        label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        label.clip_text = true
        if compact:
            label.clip_text = false
            label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        else:
            label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        line_labels.append(label)
        var button := Button.new()
        button.text = "Preparar"
        button.custom_minimum_size = Vector2(81,44)
        button.disabled = true
        button.tooltip_text = "Preparar este destino. El movimiento NO ocurrirá hasta pulsar Confirmar."
        button.pressed.connect(_choose.bind(i))
        line.add_child(button)
        choose_buttons.append(button)
        line.hide()
    note_label = _label(stack,11,Color("#B5C6D1"))
    note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    note_label.clip_text = compact
    title_label.clip_text = true
    hide()

func _label(parent: Container, font_size: int, color: Color) -> Label:
    var label := Label.new()
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    label.add_theme_font_size_override("font_size",font_size)
    label.add_theme_color_override("font_color",color)
    parent.add_child(label)
    return label

func _choose(slot: int) -> void:
    if slot < 0 or slot >= _cells.size() or not is_visible_in_tree():
        return
    if not line_rows[slot].is_visible_in_tree() or not choose_buttons[slot].is_visible_in_tree() or choose_buttons[slot].disabled:
        return
    destination_chosen.emit(_cells[slot])

# A comparison is an atomic projection; do not partially publish an
# invalid row set or coerce a stale/malformed flag into an active choice.
func _validated_rows(data: Dictionary) -> Array:
    if not data.get("valid") is bool or not data["valid"] or not data.get("rows") is Array:
        return []
    var rows: Array = data["rows"]
    if rows.is_empty() or rows.size() > 3 or not data.get("count") is int or data["count"] != rows.size():
        return []
    if not data.get("unit_id") is String or data["unit_id"].is_empty() or data["unit_id"].length()>64 or not data.get("source") is Vector2i or not data.get("fog") is bool:
        return []
    var source: Vector2i=data["source"]
    if source.x<0 or source.y<0:
        return []
    for field in ["current_threats","current_cover"]:
        if not data.get(field) is int or data[field]<0:
            return []
    var seen: Dictionary = {}
    for i in range(rows.size()):
        var row: Variant = rows[i]
        if not row is Dictionary or not row.get("pos") is Vector2i or not row.get("slot") is int or row["slot"] != i+1:
            return []
        var pos: Vector2i = row["pos"]
        if pos.x < 0 or pos.y < 0 or pos==source or seen.has(pos):
            return []
        for key in ["cost","threats","threat_delta","cover","cover_delta","visible_targets"]:
            if not row.get(key) is int:
                return []
        if row["cost"] < 0 or row["threats"] < 0 or row["cover"] < 0 or row["visible_targets"] < 0:
            return []
        if row["threat_delta"]!=row["threats"]-data["current_threats"] or row["cover_delta"]!=row["cover"]-data["current_cover"]:
            return []
        seen[pos] = true
    return rows

func bind_comparison(data: Dictionary, active: bool) -> void:
    _cells.clear()
    for i in range(line_rows.size()):
        line_rows[i].hide()
        choose_buttons[i].disabled = true
        line_labels[i].text = ""
        line_labels[i].tooltip_text = ""
    if not active:
        title_label.text=""
        note_label.text=""
        tooltip_text=""
        hide()
        return
    var rows: Array = _validated_rows(data)
    # An empty/rejected quote can keep the selection-mode help visible,
    # but cannot claim that the battlefield has no fog.
    var known_fog: bool=not rows.is_empty() and data["fog"]
    title_label.text = "COMPARAR DESTINOS · %d/3" % rows.size()
    for i in range(3):
        if i >= rows.size():
            line_rows[i].hide()
            continue
        var row: Dictionary = rows[i]
        var pos: Vector2i = row["pos"]
        _cells.append(pos)
        line_labels[i].text = "%d · (%d,%d)  Mov %d  |  Riesgo %d (%+d)  |  Cob +%d (%+d)  |  Tiro %d" % [
            i+1,pos.x+1,pos.y+1,int(row["cost"]),
            int(row["threats"]),int(row["threat_delta"]),
            int(row["cover"]),int(row["cover_delta"]),int(row["visible_targets"])]
        line_labels[i].tooltip_text = line_labels[i].text
        choose_buttons[i].disabled = false
        line_rows[i].show()
    note_label.text = ("Elige 1–3 casillas azules. Pulsa Preparar y luego Confirmar. "
        + ("La niebla oculta posibles peligros." if known_fog
            else "Riesgo teórico; ninguna casilla garantiza seguridad."))
    tooltip_text = note_label.text
    if compact:
        note_label.text = "Riesgo teórico · Niebla" if known_fog else "Riesgo teórico · No garantiza seguridad"
    show()
