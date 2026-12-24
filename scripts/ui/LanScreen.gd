extends PanelContainer
class_name TarvokaLanScreen

# Online menu: a duel between two phones on the same Wi-Fi or hotspot.
# It only shows and asks; Main owns the match (scripts/lan/LanMatch.gd).
signal back_requested
signal create_requested
signal join_requested(code: String)
signal network_requested
signal resume_requested
signal leave_requested
signal restore_requested

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Backdrop = preload("res://scripts/ui/GameUiBackdrop.gd")
const NEEDS := "Los dos teléfonos deben estar en la misma red Wi-Fi, o uno conectado al punto de acceso del otro, y tener la misma versión de TARVOKA. No necesita cuenta ni gasta datos."

var page := "start"
var heading: Label
var status_label: Label
var code_label: Label
var help_label: Label
var code_field: LineEdit
var create_button: Button
var join_button: Button
var network_button: Button
var resume_button: Button
var leave_button: Button
var restore_button: Button
var back_button: Button
var _start: Control
var _match: Control

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel",Chrome.box_style(Chrome.BACKGROUND,Chrome.EDGE_BRIGHT,9,8))
	var backdrop := Backdrop.new()
	backdrop.mode = "command"
	add_child(backdrop)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation",10)
	add_child(layout)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 53
	layout.add_child(header)
	heading = _text(header,"PARTIDA POR WI-FI",27,Chrome.GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	back_button = _button(header,"‹ VOLVER","secondary",request_back)
	back_button.custom_minimum_size = Vector2(120,48)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",12)
	scroll.add_child(body)

	_start = HBoxContainer.new()
	_start.add_theme_constant_override("separation",12)
	body.add_child(_start)
	var first := _card(_start)
	_text(first,"CREAR PARTIDA",21,Chrome.GOLD)
	_text(first,"Elige el mapa y las reglas. Este teléfono te dará un código para tu rival.",17,Chrome.TEXT)
	create_button = _button(first,"CREAR PARTIDA","primary",func(): create_requested.emit())
	restore_button = _button(first,"CONTINUAR EL DUELO PENDIENTE","primary",func(): restore_requested.emit())
	restore_button.hide()
	var second := _card(_start)
	_text(second,"UNIRSE",21,Chrome.GOLD)
	_text(second,"Escribe el código que aparece en el otro teléfono.",17,Chrome.TEXT)
	code_field = LineEdit.new()
	code_field.placeholder_text = "XXXXX-XXXXX"
	code_field.max_length = 14
	code_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_field.custom_minimum_size.y = 56
	code_field.add_theme_font_size_override("font_size",26)
	code_field.text_submitted.connect(func(_t: String): _ask_join())
	second.add_child(code_field)
	join_button = _button(second,"UNIRSE A LA PARTIDA","primary",_ask_join)

	_match = _card(body).get_parent()
	var column: Control = _match.get_child(0)
	code_label = _text(column,"",54,Chrome.GOLD)
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	network_button = _button(column,"USAR OTRA RED DE ESTE TELÉFONO","secondary",func(): network_requested.emit())
	resume_button = _button(column,"VOLVER A LA BATALLA","primary",func(): resume_requested.emit())
	leave_button = _button(column,"SALIR DE LA PARTIDA","danger",func(): leave_requested.emit())

	status_label = _text(body,"",20,Chrome.TEXT)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_label = _text(body,NEEDS,16,Chrome.MUTED)
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hide()

func _text(parent: Control, value: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label

func _button(parent: Control, value: String, variant: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 56
	button.pressed.connect(pressed)
	parent.add_child(button)
	Chrome.emphasize(button,variant)
	return button

func _card(parent: Control) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel",Chrome.box_style(Color("#0D273A"),Chrome.EDGE,10,14))
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	card.add_child(column)
	return column

func _ask_join() -> void:
	if not code_field.text.strip_edges().is_empty():
		join_requested.emit(code_field.text)

# "pending": this phone keeps a duel that was cut short. "last": the code of
# the match this phone was in, so the person does not type it again.
func show_start(note: String = "", pending: bool = false, last: String = "") -> void:
	page = "start"
	restore_button.visible = pending
	if code_field.text.is_empty():
		code_field.text = last
	_start.show()
	_match.hide()
	status_label.text = note

# "waiting": this phone created it; "joining": looking for the other phone;
# "playing": the battle has begun.
func show_match(new_page: String, code: String, status: String, networks: int = 1) -> void:
	page = new_page
	_start.hide()
	_match.show()
	code_label.text = code
	code_label.visible = not code.is_empty()
	network_button.visible = page == "waiting" and networks > 1
	resume_button.visible = page == "playing"
	leave_button.text = "SALIR DE LA PARTIDA" if page == "playing" else "CANCELAR"
	status_label.text = status

func request_back() -> void:
	match page:
		"start": back_requested.emit()
		"playing": resume_requested.emit()
		_: leave_requested.emit()