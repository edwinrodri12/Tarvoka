extends VBoxContainer
const Language = preload("res://scripts/lang/Language.gd")

# The level of the rival, always in sight: four buttons with their stripes
# instead of a list that has to be opened, and what each one means below.
signal item_selected(index: int)

const Levels = preload("res://scripts/core/Difficulty.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const SIDE := 2.0

var selected := 1
var buttons: Array[Button] = []
var note: Label
var about: Callable = Levels.about
var _points := 14

func _init() -> void:
	name = "Dificultad"
	add_theme_constant_override("separation",6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	add_child(row)
	for i in range(Levels.ALL.size()):
		var button := Button.new()
		button.name = "Nivel%d" % i
		button.text = Levels.title(Levels.ALL[i]).to_upper()
		button.custom_minimum_size = Vector2(0,64)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.pressed.connect(_press.bind(i))
		button.draw.connect(_stripes.bind(button,i))
		row.add_child(button)
		buttons.append(button)
	row.resized.connect(_fit)
	note = Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size",13)
	note.add_theme_color_override("font_color",Chrome.TEXT)
	add_child(note)
	select(selected)

# In a narrow panel the letters give way before a name is cut.
func _fit() -> void:
	var font: Font = buttons[0].get_theme_font("font")
	# The row knows its new width before its buttons do.
	var row: HBoxContainer = buttons[0].get_parent()
	var room: float = (row.size.x-row.get_theme_constant("separation")*(buttons.size()-1))/buttons.size()-SIDE*2.0
	var points := 14
	while points > 10 and buttons.any(func(button): return font.get_string_size(Language.say(button.text),HORIZONTAL_ALIGNMENT_LEFT,-1,points).x > room):
		points -= 1
	if points != _points:
		_points = points
		for button in buttons:
			button.add_theme_font_size_override("font_size",_points)

# What each level means here; the story says it with the figures of the mission.
func explain(words: Callable) -> void:
	about = words
	select(selected)

func select(index: int) -> void:
	selected = clampi(index,0,buttons.size()-1)
	for i in range(buttons.size()):
		var button: Button = buttons[i]
		Chrome.emphasize(button,"primary" if i == selected else "secondary")
		button.add_theme_font_size_override("font_size",_points)
		button.add_theme_color_override("font_color",Chrome.GOLD if i == selected else Chrome.TEXT)
		# Room for the stripes above the name.
		for state in ["normal","hover","pressed","disabled"]:
			var style: StyleBoxFlat = button.get_theme_stylebox(state)
			style.content_margin_top = 28
			style.content_margin_left = SIDE
			style.content_margin_right = SIDE
		button.tooltip_text = str(about.call(Levels.ALL[i]))
		button.queue_redraw()
	note.text = str(about.call(level()))

func level() -> String:
	return Levels.ALL[selected]

func choose(value: Variant) -> void:
	select(Levels.index(value))

func _press(index: int) -> void:
	select(index)
	item_selected.emit(index)

# One stripe more for each level.
func _stripes(button: Button, index: int) -> void:
	var tint: Color = Chrome.GOLD if index == selected else Chrome.MUTED
	var middle: float = button.size.x/2.0
	var count: int = index+1
	for i in range(count):
		var x: float = middle+(i-(count-1)/2.0)*15.0
		button.draw_polyline(PackedVector2Array([Vector2(x-5.5,21),Vector2(x,14),Vector2(x+5.5,21)]),tint,2.6,true)
