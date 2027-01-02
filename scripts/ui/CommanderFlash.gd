extends CanvasLayer

const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
# How long the card stays when what the power does is seen on the map next.
const BRIEF := 2.0

var card := PanelContainer.new()
var portrait := TextureRect.new()
var crest := TextureRect.new()
var heading := Label.new()
var power := Label.new()
var effect := Label.new()

static func present(parent: Node, key: String, title: String, summary: String, reduced: bool = false, brief: bool = false) -> void:
    var index := Identity.index_for(key)
    if index < 0 or not is_instance_valid(parent) or not parent.is_inside_tree():
        return
    # Latest activation wins, even for two commands in a single frame.
    var old := parent.get_node_or_null("CommanderFlash")
    if old != null:
        old.queue_free()
        parent.remove_child(old)
    var flash = new()
    flash.name = "CommanderFlash"
    flash.layer = 8
    parent.add_child(flash)
    flash._show_power(index, title, summary, reduced, brief)

func _show_power(index: int, title: String, summary: String, reduced: bool, brief: bool) -> void:
    var accent := Style.faction_color(index)
    var frame := Chrome.box_style(Chrome.BACKGROUND.lerp(accent, 0.09), accent, 8, 10)
    frame.border_width_left = 6
    frame.content_margin_left = 16
    frame.content_margin_right = 16
    frame.shadow_color = Color(0, 0, 0, 0.52)
    frame.shadow_size = 7
    frame.shadow_offset = Vector2(0, 4)
    card.add_theme_stylebox_override("panel", frame)
    add_child(card)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 16)
    card.add_child(row)
    portrait.texture = Style.commander_texture(index,true)
    portrait.visible = portrait.texture != null
    portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    row.add_child(portrait)

    var column := VBoxContainer.new()
    column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    column.alignment = BoxContainer.ALIGNMENT_CENTER
    column.add_theme_constant_override("separation", 2)
    row.add_child(column)
    heading.text = "%s   /   PODER ACTIVADO" % str(Style.FACTIONS[index].name).to_upper()
    heading.add_theme_color_override("font_color", accent.lightened(0.50))
    power.text = title.to_upper()
    power.add_theme_color_override("font_color", Chrome.GOLD)
    effect.text = summary
    effect.add_theme_color_override("font_color", Chrome.TEXT)
    for label in [heading, power, effect]:
        label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        column.add_child(label)
    crest.texture = Style.emblem_texture(index)
    crest.visible = crest.texture != null
    crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    row.add_child(crest)
    for item in [card, row, portrait, column, heading, power, effect, crest]:
        item.mouse_filter = Control.MOUSE_FILTER_IGNORE
    card.minimum_size_changed.connect(_fit_height)
    get_viewport().size_changed.connect(_layout)
    _layout()

    var animation := create_tween()
    if not reduced:
        offset = Vector2(-68, 0)
        card.modulate.a = 0.0
        animation.tween_property(self, "offset", Vector2.ZERO, 0.23).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
        animation.parallel().tween_property(card, "modulate:a", 1.0, 0.14)
    animation.tween_interval(BRIEF - 0.47 if brief else clampf(1.7 + summary.length() * 0.022, 2.6, 4.5))
    animation.tween_property(card, "modulate:a", 0.0, 0.24)
    animation.tween_callback(queue_free)

func _layout() -> void:
    var viewport_size := get_viewport().get_visible_rect().size
    var width := minf(920.0, viewport_size.x * 0.90)
    var compact := width < 680
    portrait.custom_minimum_size = Vector2(92, 65) if compact else Vector2(152, 107)
    portrait.visible = width >= 460 and portrait.texture != null
    crest.custom_minimum_size = Vector2(52, 52) if compact else Vector2(88, 88)
    heading.add_theme_font_size_override("font_size", 13 if compact else 16)
    power.add_theme_font_size_override("font_size", 21 if compact else 28)
    effect.add_theme_font_size_override("font_size", 16 if compact else 19)
    # Seed the labels before the first sort to avoid a full-screen flash.
    var text_width := width - 64 - crest.custom_minimum_size.x
    if portrait.visible:
        text_width -= portrait.custom_minimum_size.x
    for label in [heading, power, effect]:
        label.size.x = text_width
    card.size = Vector2(width, 0)
    card.position = Vector2((viewport_size.x - width) / 2, viewport_size.y * 0.14).round()

func _fit_height() -> void:
    # Wrapped labels may report one character per line until the first
    # container sort. Follow their corrected minimum on layout and resize.
    card.size.y = card.get_combined_minimum_size().y
