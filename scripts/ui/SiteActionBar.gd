extends VBoxContainer
class_name TarvokaSiteActionBar

const Economy = preload("res://scripts/core/UrbanEconomy.gd")

signal capturer_requested(unit_id: String, site_pos: Vector2i)
signal production_requested(site_pos: Vector2i)

var title_label: Label
var capturer_menu: MenuButton
var production_button: Button
var _ids: Array[String] = []
var _labels: Array[String] = []
var _site_pos := Vector2i(-1,-1)
var _active_projection := false
var _production_allowed := false

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_PASS
    add_theme_constant_override("separation",4)
    title_label = Label.new()
    title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    title_label.add_theme_font_size_override("font_size",13)
    title_label.add_theme_color_override("font_color",Color("#F0D58A"))
    title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(title_label)
    var actions := HBoxContainer.new()
    actions.add_theme_constant_override("separation",6)
    add_child(actions)
    capturer_menu = MenuButton.new()
    capturer_menu.text = "Ubicar tropas"
    capturer_menu.custom_minimum_size.y = 46
    capturer_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    capturer_menu.get_popup().id_pressed.connect(_on_capturer_chosen)
    actions.add_child(capturer_menu)
    production_button = Button.new()
    production_button.text = "Producir"
    production_button.custom_minimum_size.y = 46
    production_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    production_button.pressed.connect(_on_production_requested)
    actions.add_child(production_button)
    visibility_changed.connect(_close_hidden_popup)
    hide()

func _close_hidden_popup() -> void:
    # An ancestor HUD can be hidden without changing this bar's own
    # visible flag. A native PopupMenu must not outlive that presentation.
    if not is_visible_in_tree():
        capturer_menu.get_popup().hide()

# A site can expose a list of nearby friendly capture-capable troops without
# dispatching a move. "Llega ahora" is from the same legal movement hints
# used by the actual board; "distancia" is a tile count, not a route promise.
func bind_site(data: Dictionary) -> void:
    var position: Variant = data.get("pos")
    _active_projection = false
    _production_allowed = false
    var valid: Variant=data.get("valid")
    if not valid is bool or not valid or not position is Vector2i or position.x < 0 or position.y < 0:
        _ids.clear()
        _labels.clear()
        _site_pos = Vector2i(-1,-1)
        capturer_menu.get_popup().hide()
        capturer_menu.get_popup().clear()
        capturer_menu.disabled = true
        production_button.disabled = true
        capturer_menu.hide()
        production_button.hide()
        hide()
        return
    var next_pos: Vector2i = position
    _active_projection = data.get("action_phase") is String and data["action_phase"] == "active"
    title_label.text = str(data.get("detail",""))
    var next_ids: Array[String] = []
    var next_labels: Array[String] = []
    var rows: Variant = data.get("capturers",[])
    for unit in (rows if _active_projection and rows is Array else []):
        if not unit is Dictionary:
            continue
        # Rows are public read-only projections, not arbitrary values to
        # coerce into unit IDs, availability or distance labels.
        var uid: Variant=unit.get("id")
        var unit_label: Variant=unit.get("label")
        var at_site: Variant=unit.get("at_site")
        var reachable: Variant=unit.get("reachable_now")
        var distance: Variant=unit.get("distance")
        if not uid is String or uid.is_empty() or uid.length()>64 or uid in next_ids:
            continue
        if not unit_label is String or not at_site is bool or not reachable is bool or not distance is int or distance<0:
            continue
        if at_site!=(distance==0) or (at_site and reachable):
            continue
        var label_text: String = "%s · %s" % [uid,unit_label]
        if at_site:
            label_text += " · Ya en la base"
        elif reachable:
            label_text += " · Llega este turno"
        else:
            label_text += " · Distancia directa %d" % distance
        next_ids.append(uid)
        next_labels.append(label_text)
    # Rebinding the same projection is common during HUD refresh. Keep the
    # existing menu/focus intact; close a changed menu before replacing indices.
    if next_pos != _site_pos or next_ids != _ids or next_labels != _labels:
        var popup: PopupMenu = capturer_menu.get_popup()
        popup.hide()
        popup.clear()
        _ids = next_ids
        _labels = next_labels
        for index in range(_ids.size()):
            popup.add_item(_labels[index],index)
    _site_pos = next_pos
    var raw_total: Variant = data.get("capturer_count",0)
    var total: int = maxi(_ids.size(),raw_total) if _active_projection and raw_total is int and not _ids.is_empty() else _ids.size()
    capturer_menu.text = "Ubicar tropa (%d)" % total
    capturer_menu.disabled = _ids.is_empty()
    capturer_menu.visible = _active_projection and not _ids.is_empty()
    var production: Variant = data.get("production")
    var friendly: Variant = data.get("friendly")
    var known: Variant = data.get("owner_known")
    var kind: Variant = data.get("kind")
    _production_allowed = _active_projection and production is bool and production and friendly is bool and friendly and known is bool and known and kind is String and kind in Economy.MODERN_PRODUCERS
    production_button.visible = _production_allowed
    production_button.disabled = not production_button.visible
    var status: String = str(data.get("status",""))
    production_button.text = "Ver producción" if status != "ready" else "Producir unidades"
    # Capturer can be selected in a city, factory or captured base; production
    # is not an implicit purchase. The preview has already hidden unknown sites.
    show()

func _on_capturer_chosen(index: int) -> void:
    if not _active_projection or not is_visible_in_tree() or not capturer_menu.is_visible_in_tree() or capturer_menu.disabled or index < 0 or index >= _ids.size() or _site_pos == Vector2i(-1,-1):
        return
    capturer_requested.emit(_ids[index],_site_pos)

func _on_production_requested() -> void:
    if not _active_projection or not _production_allowed or _site_pos == Vector2i(-1,-1) or not is_visible_in_tree() or not production_button.is_visible_in_tree() or production_button.disabled:
        return
    production_requested.emit(_site_pos)
