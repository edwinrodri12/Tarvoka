extends PanelContainer

# Whose turn it is, funds, weather and the relay score while the board covers
# the screen. It mirrors the labels of the battle HUD, so it can never tell
# something the normal view does not, and it lets every tap reach the board.
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")

var crest: TextureRect
var turn: Label
var second: Label

func _init() -> void:
	name = "CapsulaDePantallaCompleta"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",Chrome.box_style(Color("#091C2DD0"),Chrome.GOLD,8,6))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",8)
	add_child(row)
	crest = TextureRect.new()
	crest.custom_minimum_size = Vector2(32,32)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(crest)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation",-2)
	row.add_child(words)
	turn = _line(words,14,Chrome.TEXT)
	second = _line(words,13,Chrome.GOLD)
	hide()

func _line(parent: Node, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label

func mirror(hud: Control) -> void:
	crest.texture = hud.faction_crest.texture
	turn.text = hud.turn_label.text
	var facts: PackedStringArray = []
	for label in [hud.credits_label,hud.signal_label,hud.weather_label]:
		if not label.text.is_empty():
			facts.append(label.text)
	if not hud._last_autosave_warning.is_empty():
		facts.append(hud.autosave_notice.text)
	second.text = "  ·  ".join(facts)
	second.visible = not facts.is_empty()
	reset_size()
