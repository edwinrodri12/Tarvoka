extends VBoxContainer

# Carries the progress to another phone by hand. On the left, the code of this
# one; on the right, what the code of the other brings and what it would
# change here. Lives inside the saved games.
signal closed
signal brought(battle: bool) # Whether another battle is going on now.

const Transfer = preload("res://scripts/core/SaveTransfer.gd")
const Slots = preload("res://scripts/core/SaveSlots.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const PARTS := ["story","battles","maps"]
const DONE := Color("#75CDB2")
const SEND := "Pégalo en un mensaje para ti, por correo o por chat, y ábrelo en el otro teléfono. Si la otra instalación está en este mismo teléfono, ábrela y pégalo directamente."

var title: Label
var about: Label
var here_words: Label
var copy_button: Button
var copy_status: Label
var paste_button: Button
var paste_status: Label
var choices := {} # part: CheckBox
var details := {} # part: Label
var bring_button: Button
var undo_row: HBoxContainer
var undo_words: Label
var undo_button: Button
var keep_button: Button
var cards: Array[PanelContainer] = []
var _here := {}
var _code := {}
var _plan := {}
var _reading: Transfer
var _progress: Label
var _then: Callable

func _ready() -> void:
	add_theme_constant_override("separation",8)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation",10)
	add_child(heading)
	title = _words(heading,"TARVOKA  /  LLEVAR A OTRO TELÉFONO",21,Chrome.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := _button(heading,"‹ VOLVER",go_back)
	back.custom_minimum_size.x = 105
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	about = _words(self,"Tu progreso viaja en un texto: lo copias aquí y lo pegas allí. Vale para otro teléfono y para otra instalación de TARVOKA. No necesita internet ni cuenta.",15,Chrome.MUTED)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",10)
	scroll.add_child(columns)

	var from := _card(columns,"1 · DONDE JUGABAS",0.8)
	here_words = _words(from,"Leyendo tus partidas…",16)
	copy_button = _button(from,"COPIAR MI CÓDIGO",copy,"primary")
	copy_button.disabled = true
	copy_status = _words(from,SEND,15,Chrome.MUTED)
	_words(from,"Los ajustes de sonido y de gráficos no viajan: cada teléfono tiene los suyos.",14,Chrome.MUTED)

	var to := _card(columns,"2 · DONDE VAS A SEGUIR",1.2)
	paste_status = _words(to,"Copia el mensaje entero y toca Pegar. Antes de cambiar nada verás qué trae.",15,Chrome.MUTED)
	paste_button = _button(to,"PEGAR EL CÓDIGO",paste,"primary")
	paste_button.disabled = true
	for part in PARTS:
		var choice := CheckBox.new()
		choice.text = {"story":"HISTORIA","battles":"BATALLAS","maps":"MAPAS PROPIOS"}[part]
		choice.custom_minimum_size.y = 44
		choice.toggled.connect(func(_on: bool): _allow())
		to.add_child(choice)
		choices[part] = choice
		details[part] = _words(to,"",14)
	bring_button = _button(to,"TRAER LO ELEGIDO",bring,"success")

	undo_row = HBoxContainer.new()
	undo_row.add_theme_constant_override("separation",10)
	add_child(undo_row)
	undo_words = _words(undo_row,"",14,Chrome.MUTED)
	undo_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	undo_words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	undo_button = _button(undo_row,"",_undo,"secondary")
	undo_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	keep_button = _button(undo_row,"CANCELAR",_offer_undo,"secondary")
	keep_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_offer_undo()
	_forget_code()
	_look()

func _card(row: HBoxContainer, heading: String, share: float) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",Chrome.box_style(Color("#11293B"),Chrome.EDGE,10,12))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = share
	row.add_child(card)
	cards.append(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",8)
	card.add_child(body)
	_words(body,heading,17,Chrome.GOLD)
	return body

func _words(parent: Control, text: String, font: int, color: Color = Chrome.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",font)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, action: Callable, variant: String = "secondary") -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	Chrome.emphasize(button,variant)
	return button

func _say(label: Label, text: String, color: Color = Chrome.MUTED) -> void:
	label.text = text
	label.add_theme_color_override("font_color",color)

func go_back() -> void:
	if keep_button.visible:
		_offer_undo()
	else:
		closed.emit()

# Some of it each frame, so that the screen never stops.
func _read(copy: Transfer, words: Label, then: Callable) -> void:
	_reading = copy
	_progress = words
	_then = then
	copy_button.disabled = true
	paste_button.disabled = true
	set_process(true)

func busy() -> bool:
	return _reading != null

func _process(_delta: float) -> void:
	if _reading == null:
		set_process(false)
		return
	var until := Time.get_ticks_usec()+12000
	while _reading.step():
		if Time.get_ticks_usec() >= until:
			_say(_progress,"Leyendo %d de %d…" % [_reading.total-_reading.left(),_reading.total])
			return
	var copy := _reading
	_reading = null
	_then.call(copy)
	copy_button.disabled = Transfer.nothing(_here)
	paste_button.disabled = false

func _look() -> void:
	_say(copy_status,SEND) # What was copied before is not what there is now.
	_read(Transfer.of_this_phone(),here_words,func(copy: Transfer):
		_here = copy.data
		_say(here_words,"En este teléfono aún no hay nada que llevar." if Transfer.nothing(_here) else "Este teléfono: %s." % describe(_here),Chrome.TEXT))

static func _count(number: int, one: String, many: String) -> String:
	return "%d %s" % [number,one if number == 1 else many]

static func _together(names: Array) -> String:
	return "" if names.is_empty() else (names[0] if names.size() == 1 else "%s y %s" % [", ".join(names.slice(0,-1)),names[-1]])

static func describe(data: Dictionary) -> String:
	var facts: Array = []
	if not data["story"].is_empty():
		var won: int = Transfer.missions_won(data)
		facts.append(_count(won,"misión ganada","misiones ganadas") if won > 0 else "la historia empezada")
	if not data["battles"].is_empty():
		facts.append(_count(data["battles"].size(),"batalla","batallas"))
	if not data["maps"].is_empty():
		facts.append(_count(data["maps"].size(),"mapa propio","mapas propios"))
	return _together(facts)

# "la automática y las ranuras 1 y 3".
static func slots(keys: Array) -> String:
	var hand: Array = Slots.HAND.filter(func(key): return key in keys).map(func(key): return str(Slots.HAND.find(key)+1))
	var names: Array = ["la automática"] if Slots.AUTO in keys else []
	if not hand.is_empty():
		names.append(("la ranura %s" if hand.size() == 1 else "las ranuras %s") % _together(hand))
	return _together(names)

func copy() -> void:
	var packed: Dictionary = Transfer.pack(_here)
	DisplayServer.clipboard_set(packed["code"])
	if DisplayServer.clipboard_get() != packed["code"]:
		_say(copy_status,"Este teléfono no ha dejado copiar el código.",Chrome.GOLD)
		return
	tell_copied(packed)

func tell_copied(packed: Dictionary) -> void:
	var left: Dictionary = packed["left"]
	var out: Array = []
	if not left["battles"].is_empty():
		out.append(slots(left["battles"]))
	if not left["maps"].is_empty():
		out.append(_count(left["maps"].size(),"mapa propio","mapas propios"))
	_say(copy_status,"Copiado: %d letras. %s%s" % [packed["code"].length(),SEND,
		"" if out.is_empty() else " No cabe todo en un mensaje: se quedan fuera %s." % _together(out)],DONE if out.is_empty() else Chrome.GOLD)

# Read only on explicit request; what is not a code is never shown.
func paste() -> void:
	receive(DisplayServer.clipboard_get())

func receive(text: String) -> void:
	_forget_code()
	var found: Transfer = Transfer.of_code(text)
	match found.error:
		"none":
			_say(paste_status,"Lo último que copiaste no es un código de TARVOKA. Copia el mensaje entero y vuelve a tocar Pegar.",Chrome.GOLD)
		"map":
			_say(paste_status,"Ese código es de un mapa: se abre en el editor de mapas.",Chrome.GOLD)
		"cut":
			_say(paste_status,"El código está incompleto%s. Algunos programas recortan los mensajes largos: prueba a mandarlo por correo." % (
				": llegaron %d letras de %d" % [found.came,found.of] if found.of > 0 else ""),Chrome.GOLD)
		"changed":
			_say(paste_status,"El código ha llegado cambiado. Cópialo otra vez, sin tocar ninguna letra.",Chrome.GOLD)
		"newer":
			_say(paste_status,"El código es de una versión más nueva. Actualiza el juego en este teléfono y vuelve a pegarlo.",Chrome.GOLD)
		_:
			_read(found,paste_status,func(copy: Transfer): _show_code(copy.data))

func _forget_code() -> void:
	_code = {}
	_plan = {}
	for part in PARTS:
		choices[part].hide()
		details[part].hide()
	bring_button.hide()

func _show_code(data: Dictionary) -> void:
	if Transfer.nothing(data):
		_say(paste_status,"Ese código no trae nada que esta versión del juego pueda leer.",Chrome.GOLD)
		return
	_code = data
	_plan = Transfer.compare(data,_here)
	_say(paste_status,"El código trae %s.%s" % [describe(data),
		"" if data["unknown"] == 0 else " Esta versión del juego no puede leer %s: actualízala y vuelve a pegarlo para no dejarlo atrás." % _count(data["unknown"],"archivo","archivos")],
		Chrome.TEXT if data["unknown"] == 0 else Chrome.GOLD)
	for part in PARTS:
		var plan: Dictionary = _plan[part]
		choices[part].visible = not data[part].is_empty()
		details[part].visible = not data[part].is_empty()
		choices[part].disabled = plan["changes"].is_empty()
		choices[part].set_pressed_no_signal(plan["on"])
		details[part].text = _effect(part,plan) if not plan["changes"].is_empty() else "Aquí ya está igual."
	bring_button.show()
	_allow()

func _effect(part: String, plan: Dictionary) -> String:
	var replaced: Array = plan["replaced"]
	match part:
		"story":
			var won := [Transfer.missions_won(_code),Transfer.missions_won(_here)]
			return "El código: %s. Aquí: %d.%s" % [_count(won[0],"misión ganada","misiones ganadas"),won[1],
				"" if plan["on"] else " Este teléfono va por delante: lo que ya ganaste no se pierde, pero las misiones empezadas vuelven a como están en el código."]
		"battles":
			return "Trae %s.%s%s" % [slots(plan["changes"]),"" if replaced.is_empty() else " Aquí se reemplaza %s." % slots(replaced) if replaced.size() == 1 else " Aquí se reemplazan %s." % slots(replaced),
				"" if plan["on"] else " Lo de este teléfono es más reciente."]
	var fresh: int = plan["changes"].size()-replaced.size()
	return _together(([_count(fresh,"mapa nuevo","mapas nuevos")] if fresh > 0 else [])+([_count(replaced.size(),"mapa cambiado después que el de aquí","mapas cambiados después que los de aquí")] if not replaced.is_empty() else []))+"."

func chosen() -> Array:
	return PARTS.filter(func(part): return choices[part].visible and choices[part].button_pressed)

func _allow() -> void:
	bring_button.disabled = chosen().is_empty()

func bring() -> void:
	var parts := chosen()
	var battle: bool = "battles" in parts and Slots.AUTO in _plan["battles"]["changes"]
	if parts.is_empty():
		return
	if not Transfer.bring(_code,_plan,parts):
		_say(paste_status,"No se pudo escribir en este teléfono. Todo sigue como estaba.",Chrome.GOLD)
		return
	_forget_code()
	_say(paste_status,"Hecho. Ya puedes seguir en este teléfono.",DONE)
	_offer_undo()
	brought.emit(battle)
	_look()

# The way back stays until the next copy.
func _offer_undo() -> void:
	var last: Dictionary = Transfer.last_copy()
	undo_row.visible = not last.is_empty()
	keep_button.hide()
	undo_button.text = "DESHACER LA ÚLTIMA COPIA"
	Chrome.emphasize(undo_button,"secondary")
	if not last.is_empty():
		_say(undo_words,"Última copia traída a este teléfono: %s." % Slots.when(last["at"],int(Time.get_unix_time_from_system()),int(Time.get_time_zone_from_system()["bias"])))

func _undo() -> void:
	if not keep_button.visible:
		keep_button.show()
		undo_button.text = "DESHACER"
		Chrome.emphasize(undo_button,"danger")
		_say(undo_words,"¿Volver a como estaba antes de esa copia? Lo que hayas jugado después también se pierde.",Chrome.GOLD)
		return
	var battle: bool = Transfer.last_copy().get("files",{}).has(Slots.PATHS[Slots.AUTO])
	var done: bool = Transfer.undo()
	_forget_code()
	_say(paste_status,"Este teléfono está otra vez como antes de la copia." if done else "No se pudo deshacer del todo. Vuelve a intentarlo.",DONE if done else Chrome.GOLD)
	_offer_undo()
	brought.emit(battle)
	_look()

func reflow_for_size(viewport: Vector2) -> void:
	var small: bool = viewport.y <= 560.0
	title.add_theme_font_size_override("font_size",17 if ViewMode.small_letters(small) else 21)
	about.visible = not small
	for button in find_children("*","Button",true,false):
		button.custom_minimum_size.y = 44 if small else 48