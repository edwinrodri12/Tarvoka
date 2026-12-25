extends PanelContainer
class_name TarvokaLanScreen

# Online menu: matches between phones on the same Wi-Fi or hotspot.
# It only shows and asks; Main owns the match (scripts/lan/LanMatch.gd).
signal back_requested
signal create_requested
signal join_requested(code: String)
signal network_requested
signal resume_requested
signal leave_requested
signal restore_requested
signal begin_requested
signal seat_requested(command: int)

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Backdrop = preload("res://scripts/ui/GameUiBackdrop.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Difficulty = preload("res://scripts/core/Difficulty.gd")
const NEEDS := "Todos los teléfonos deben estar en la misma red Wi-Fi, o conectados al punto de acceso de uno de ellos, y tener la misma versión de TARVOKA. No necesita cuenta ni gasta datos."

var page := "start"
var heading: Label
var status_label: Label
var code_label: Label
var code_note: Label
var help_label: Label
var code_field: LineEdit
var create_button: Button
var join_button: Button
var network_button: Button
var resume_button: Button
var leave_button: Button
var restore_button: Button
var back_button: Button
var begin_button: Button
var seat_box: HBoxContainer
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
	_text(first,"Duelo, equipos o todos contra todos, hasta 8 mandos. Este teléfono te dará un código para los demás.",17,Chrome.TEXT)
	create_button = _button(first,"CREAR PARTIDA","primary",func(): create_requested.emit())
	restore_button = _button(first,"CONTINUAR LA PARTIDA PENDIENTE","primary",func(): restore_requested.emit())
	restore_button.hide()
	var second := _card(_start)
	_text(second,"UNIRSE",21,Chrome.GOLD)
	_text(second,"Escribe el código que aparece en el teléfono que creó la partida.",17,Chrome.TEXT)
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
	code_note = _text(column,"CÓDIGO DE LA PARTIDA · los demás lo escriben en «Unirse»",16,Chrome.TEXT)
	code_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_label = _text(column,"",54,Chrome.GOLD)
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	seat_box = HBoxContainer.new()
	seat_box.add_theme_constant_override("separation",12)
	column.add_child(seat_box)
	begin_button = _button(column,"EMPEZAR LA BATALLA","primary",func(): begin_requested.emit())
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
	if code_field.text.strip_edges().is_empty():
		status_label.text = "Escribe primero el código que aparece en el otro teléfono."
		code_field.grab_focus()
		return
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
# "lobby": several commands and people choosing theirs; "playing": the battle
# has begun.
func show_match(new_page: String, code: String, status: String, networks: int = 1) -> void:
	page = new_page
	_start.hide()
	_match.show()
	code_label.text = code
	code_label.visible = not code.is_empty()
	code_note.visible = not code.is_empty() and page in ["waiting","lobby"]
	network_button.visible = page in ["waiting","lobby"] and networks > 1
	resume_button.visible = page == "playing"
	leave_button.text = "SALIR DE LA PARTIDA" if page == "playing" else "CANCELAR"
	status_label.text = status

# Every command and who plays it, by teams. "mine" is the one of this phone.
func show_seats(seats: Array, mine: int, hosting: bool) -> void:
	for child in seat_box.get_children():
		seat_box.remove_child(child)
		child.queue_free()
	seat_box.visible = not seats.is_empty()
	begin_button.visible = page == "lobby" and hosting
	if seats.is_empty():
		return
	var free: bool = seats[0]["free"]
	var columns: Array = []
	for i in range(2):
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation",6)
		seat_box.add_child(column)
		columns.append(column)
		if not free:
			_text(column,"EQUIPO %d" % (i+1),17,Chrome.GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for command in range(seats.size()):
		var seat: Dictionary = seats[command]
		var open: bool = page == "lobby" and seat["who"] == "ai" and not hosting
		var words: String = {"host":"Quien creó la partida","phone":"Otro teléfono","away":"Ausente","ai":"IA"}[seat["who"]]
		if seat["who"] == "away" and seat["covered"]:
			words = "Ausente · juega la IA"
		if command == mine:
			words = "Tú"
		elif seat["out"]:
			words += " · derrotado"
		elif open:
			words = "Libre · toca para ocuparlo"
		elif page == "lobby" and seat["who"] == "ai":
			words = "Libre · lo llevará la IA"
		if command != mine and not seat["out"] and (seat["who"] == "ai" or (seat["who"] == "away" and seat["covered"])):
			words += " · "+Difficulty.title(seat.get("level",Difficulty.USUAL))
		var nation: int = Identity.index_for(seat["nation"])
		var button := _button(columns[command%2 if free else seat["side"]],"%s\n%s" % [Style.faction_info(nation).get("name",""),words],"primary" if command == mine else "secondary",func(): seat_requested.emit(command))
		button.name = "Puesto%d" % command
		button.custom_minimum_size.y = 64
		button.add_theme_font_size_override("font_size",16)
		button.icon = Style.commander_texture(nation)
		button.add_theme_constant_override("icon_max_width",66)
		button.add_theme_color_override("icon_disabled_color",Color.WHITE)
		button.disabled = not open
		var tint: Color = Style.faction_color(nation)
		for look in ["font_color","font_disabled_color"]:
			button.add_theme_color_override(look,tint.lightened(0.45))
		if command == mine:
			button.add_theme_stylebox_override("disabled",Chrome.box_style(Color("#1B4058"),Chrome.GOLD,8,8))

func request_back() -> void:
	match page:
		"start": back_requested.emit()
		"playing": resume_requested.emit()
		_: leave_requested.emit()