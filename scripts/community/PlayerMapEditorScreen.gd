extends Control

# "Crea tu propio mapa" (Edwin, 24-dic): the map in 3D as in a match, with
# every tool around it. The host owns navigation; playing goes through the
# same confirmation and save as any other match.
signal back_requested
signal offline_battle_ready(state: Dictionary)

const Map = preload("res://scripts/community/PlayerMap.gd")
const Editor = preload("res://scripts/community/PlayerMapEditor.gd")
const Library = preload("res://scripts/community/PlayerMapLibrary.gd")
const Board = preload("res://scripts/community/PlayerMapBoard3D.gd")
const Portraits = preload("res://scripts/community/BuildingPortraits.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const UnitIcon = preload("res://scripts/ui/UnitArtIcon.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")

enum Tool { GROUND, SITES, UNITS, MOVE, ERASE, PICK, CAMERA }
const TOOLS := ["Terreno","Edificios","Unidades","Mover","Borrar","Copiar\nelemento","Cámara"]
const GROUND := {"plain":"Pradera","forest":"Bosque","road":"Carretera","mountain":"Montaña","water":"Agua"}
const GROUND_TINT := {"plain":Color("#7f9f5c"),"forest":Color("#33633f"),"road":Color("#5d6166"),"mountain":Color("#8a8278"),"water":Color("#2f7ba6")}
const SHAPES := ["Pincel","Línea","Rectángulo","Rellenar zona"]
const WIDTHS := [1,3,5]
const SITES := {"headquarters":"Cuartel general","city":"Ciudad","factory":"Cuartel","armor_plant":"Taller de Blindados",
	"artillery_depot":"Depósito de artillería","drone_center":"Centro de drones","airbase":"Base aérea","shipyard":"Astillero"}
const SIGNAL := "signal"
const GROUPS := ["Tierra","Aire","Mar"]
const DOMAINS := ["ground","air","naval"]
const MIRRORS := ["Sin simetría","Espejo izquierda-derecha","Espejo arriba-abajo","Giro de 180°"]
const SIZE_NAMES := {Vector2i(10,8):"10 × 8 · Rápida",Vector2i(16,12):"16 × 12 · Duelo",Vector2i(24,18):"24 × 18 · Amplio",
	Vector2i(32,24):"32 × 24 · Alianzas",Vector2i(40,30):"40 × 30 · Gran batalla",Vector2i(48,36):"48 × 36 · Guerra total"}
const SIZES := [Vector2i(10,8),Vector2i(16,12),Vector2i(24,18),Vector2i(32,24),Vector2i(40,30),Vector2i(48,36)]
const MATCHES := ["","1v2","1v3","2v2","2v3","3v3","3v4","4v4","coop","ffa","ffa6","ffa8"]
const MATCH_NAMES := {"":"Duelo · 1 contra 1","1v2":"1 contra 2","1v3":"1 contra 3","2v2":"2 contra 2","2v3":"2 contra 3","3v3":"3 contra 3",
	"3v4":"3 contra 4","4v4":"4 contra 4","coop":"2 contra 2 · dos personas","ffa":"Todos contra todos · 4","ffa6":"Todos contra todos · 6","ffa8":"Todos contra todos · 8"}
const MONEY := [0,300,600,1000,1500,2500,4000,6000,9900]

var from_skirmish := false
var play_button: Button
var editor = Editor.new()
var library = Library.new()
var board
var map_id := ""
var tool: int = Tool.GROUND
var ground := "forest"
var shape := 0
var width := 1
var site := "city"
var role := "line"
var group := 0
var command := 0
var _saved := ""
var _from := Vector2i(-1,-1)
var _last := Vector2i(-1,-1)
var _title: Label
var _match: Label
var _status: Label
var _undo: Button
var _redo: Button
var _mirror: OptionButton
var _tool_buttons: Array[Button] = []
var _panel: VBoxContainer
var _portraits
var _sheet: PanelContainer
var _columns: Array[VBoxContainer] = []
var _name: LineEdit
var _code: LineEdit
var _armed := "" # Map whose deletion waits for a second touch.

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Chrome.BACKGROUND
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portraits = Portraits.new()
	add_child(_portraits)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation",6)
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,6)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation",6)
	root.add_child(bar)
	_button(bar,"Volver",request_back,92)
	Chrome.emphasize(_button(bar,"MAPA Y REGLAS",_open_sheet,170),"primary")
	var named := VBoxContainer.new()
	named.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	named.alignment = BoxContainer.ALIGNMENT_CENTER
	named.add_theme_constant_override("separation",-3)
	bar.add_child(named)
	_title = _caption(named,18,Chrome.GOLD)
	_match = _caption(named,14,Chrome.MUTED)
	_mirror = _menu(bar,MIRRORS,func(index: int): editor.mirror = index)
	_mirror.custom_minimum_size.x = 190
	_undo = _button(bar,"Deshacer",func(): _after(editor.undo(),"Paso deshecho."),104)
	_redo = _button(bar,"Rehacer",func(): _after(editor.redo(),"Paso rehecho."),96)
	play_button = _button(bar,"JUGAR",_play,110)
	Chrome.emphasize(play_button,"success")
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation",6)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation",5)
	body.add_child(rail)
	var choice := ButtonGroup.new()
	for i in range(TOOLS.size()):
		var button := _button(rail,TOOLS[i],choose_tool.bind(i),108)
		button.toggle_mode = true
		button.button_group = choice
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",15)
		_tool_buttons.append(button)
	board = Board.new()
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(board)
	board.stroke_began.connect(_stroke_began)
	board.stroke_moved.connect(_stroke_moved)
	board.stroke_ended.connect(_stroke_ended)
	board.stroke_dropped.connect(_stroke_dropped)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 292
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_panel = VBoxContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.add_theme_constant_override("separation",6)
	scroll.add_child(_panel)
	_status = Label.new()
	_status.clip_text = true
	_status.custom_minimum_size.y = 24
	_status.add_theme_color_override("font_color",Color("a9d8e5"))
	root.add_child(_status)
	_build_sheet()
	var recent: String = library.last()
	if not recent.is_empty() and editor.open(library.read(recent)):
		map_id = recent
	else:
		editor.open(Map.blank(Vector2i(16,12)))
	_saved = Map.encode(editor.data)
	choose_tool(Tool.GROUND)
	show_map()
	say("Un dedo dibuja; con dos dedos mueves y amplías el mapa.")

# --- pieces -----------------------------------------------------------------

func _button(parent: Control, text: String, action: Callable, wide: float = 0.0) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(wide,48)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _menu(parent: Control, labels: Array, action: Callable) -> OptionButton:
	var menu := OptionButton.new()
	menu.custom_minimum_size.y = 48
	menu.fit_to_longest_item = false
	menu.clip_text = true
	for label in labels:
		menu.add_item(label)
	menu.item_selected.connect(action)
	parent.add_child(menu)
	return menu

# One line that says so when it does not fit.
func _caption(parent: Control, points: int, tint: Color) -> Label:
	var label := Label.new()
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size",points)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label

func _heading(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color",Chrome.GOLD)
	parent.add_child(label)

func _note(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",15)
	label.add_theme_color_override("font_color",Chrome.MUTED)
	parent.add_child(label)
	return label

func _clear(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

func say(text: String) -> void:
	_status.text = text

# --- palette of the tool ----------------------------------------------------

func choose_tool(next: int) -> void:
	tool = next
	for i in range(_tool_buttons.size()):
		_tool_buttons[i].set_pressed_no_signal(i == next)
	board.drawing = next != Tool.CAMERA
	_hint([] as Array[Vector2i])
	_show_palette()

func nation_colour(who: int) -> Color:
	return Color("#a9ada5") if who < 0 else Identity.color_for(Map.picture(editor.data),who if editor.data["match"] == "" else Identity.SEAT+who)

func _nation_key(who: int) -> String:
	return "" if who < 0 else Identity.key_for(Map.picture(editor.data),who if editor.data["match"] == "" else Identity.SEAT+who)

# A chip per command, in the colour of its nation.
func _owners(neutral: bool) -> void:
	_heading(_panel,"DE QUIÉN ES")
	command = clampi(command,-1 if neutral else 0,Map.sides(editor.data).size()-1)
	var grid := GridContainer.new()
	grid.columns = 3
	_panel.add_child(grid)
	var order: Array = Map.sides(editor.data)
	var choice := ButtonGroup.new()
	for who in range(-1 if neutral else 0,order.size()):
		var text: String = Map.command_name(editor.data,who)
		var chip := _button(grid,text,func():
			command = who
			_show_palette.call_deferred(),92)
		chip.toggle_mode = true
		chip.button_group = choice
		chip.set_pressed_no_signal(who == command)
		chip.add_theme_font_size_override("font_size",14)
		var tint: Color = nation_colour(who)
		var face := Chrome.box_style(tint.darkened(0.45),tint,7,4)
		var lit := Chrome.box_style(tint.darkened(0.15),Color.WHITE,7,4)
		for state in ["normal","hover"]:
			chip.add_theme_stylebox_override(state,face)
		chip.add_theme_stylebox_override("pressed",lit)

func _choice(parent: Control, group_: ButtonGroup, text: String, chosen: bool, action: Callable, wide: float, tall: float) -> Button:
	var button := _button(parent,text,action,wide)
	button.custom_minimum_size.y = tall
	button.toggle_mode = true
	button.button_group = group_
	button.set_pressed_no_signal(chosen)
	button.add_theme_font_size_override("font_size",13)
	return button

func _under_picture(button: Button, picture: Control, tall: float) -> void:
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.clip_text = false
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_child(picture)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.anchor_right = 1.0
	picture.offset_top = 3
	picture.offset_bottom = tall
	for state in ["normal","hover","pressed"]:
		var face: StyleBox = button.get_theme_stylebox(state).duplicate()
		if state == "pressed" and face is StyleBoxFlat:
			face.bg_color = Color("#5a4611")
			face.border_color = Chrome.GOLD
			face.set_border_width_all(2)
		face.content_margin_top = tall
		face.content_margin_left = 2
		face.content_margin_right = 2
		face.content_margin_bottom = 3
		button.add_theme_stylebox_override(state,face)

func _show_palette() -> void:
	_clear(_panel)
	match tool:
		Tool.GROUND:
			_heading(_panel,"TERRENO")
			var grid := GridContainer.new()
			grid.columns = 2
			_panel.add_child(grid)
			var kinds := ButtonGroup.new()
			for kind: String in GROUND:
				var button := _choice(grid,kinds,GROUND[kind],kind == ground,func(): ground = kind,138,56)
				button.add_theme_font_size_override("font_size",16)
				for state in ["normal","hover","pressed"]:
					var tint: Color = GROUND_TINT[kind]
					button.add_theme_stylebox_override(state,Chrome.box_style(tint.darkened(0.1 if state == "pressed" else 0.45),Chrome.GOLD if state == "pressed" else tint,7,4))
			_heading(_panel,"FORMA")
			var forms := GridContainer.new()
			forms.columns = 2
			_panel.add_child(forms)
			var form_group := ButtonGroup.new()
			for i in range(SHAPES.size()):
				_choice(forms,form_group,SHAPES[i],i == shape,func():
					shape = i
					_show_palette.call_deferred(),138,48)
			if shape < 2:
				_heading(_panel,"ANCHO")
				var row := HBoxContainer.new()
				_panel.add_child(row)
				var width_group := ButtonGroup.new()
				for wide in WIDTHS:
					_choice(row,width_group,"%d" % wide,wide == width,func(): width = wide,90,48)
			_heading(_panel,"TODO EL MAPA")
			_button(_panel,"Cubrir todo con «%s»" % GROUND[ground],func(): _after(editor.flood_with(ground),"Mapa cubierto."))
			_button(_panel,"Terreno al azar",roll_ground)
			_button(_panel,"Copiar mitad al otro lado",copy_half)
		Tool.SITES:
			_owners(true)
			_heading(_panel,"EDIFICIO")
			var grid := GridContainer.new()
			grid.columns = 2
			_panel.add_child(grid)
			var kinds := ButtonGroup.new()
			for kind: String in SITES:
				var button := _choice(grid,kinds,SITES[kind],kind == site,func(): site = kind,138,118)
				var picture := TextureRect.new()
				picture.texture = _portraits.picture(kind,editor.data,command,_nation_key(command)+editor.data["match"])
				picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				_under_picture(button,picture,78)
			if editor.data["match"] == "":
				_choice(grid,kinds,"Antena de señal",site == SIGNAL,func(): site = SIGNAL,138,118)
			_heading(_panel,"AYUDA")
			_button(_panel,"Colocar bases automáticas",func(): _after(editor.automatic_bases(),"Bases repartidas por igual. Puedes cambiarlas."))
			_button(_panel,"Quitar edificios y unidades",func(): _after(editor.clear_content(),"Queda solo el terreno."))
		Tool.UNITS:
			_owners(false)
			var row := HBoxContainer.new()
			_panel.add_child(row)
			var group_choice := ButtonGroup.new()
			for i in range(GROUPS.size()):
				_choice(row,group_choice,GROUPS[i],i == group,func():
					group = i
					if Map.domain_of(role) != DOMAINS[group]:
						role = Roles.catalog().filter(func(name: String) -> bool: return Map.domain_of(name) == DOMAINS[group])[0]
					_show_palette.call_deferred(),91,48)
			var grid := GridContainer.new()
			grid.columns = 2
			_panel.add_child(grid)
			var kinds := ButtonGroup.new()
			var tint: Color = nation_colour(command)
			for name: String in Roles.catalog():
				if Map.domain_of(name) != DOMAINS[group]:
					continue
				var button := _choice(grid,kinds,Roles.label(name),name == role,func(): role = name,138,112)
				var icon := UnitIcon.new()
				_under_picture(button,icon,72)
				icon.custom_minimum_size = Vector2.ZERO
				icon.configure(name,tint)
		Tool.MOVE:
			_note(_panel,"Pon el dedo sobre una unidad o un edificio y arrástralo a su nuevo sitio. Si comparten casilla, primero se mueve la unidad.")
		Tool.ERASE:
			_note(_panel,"Toca o arrastra para quitar. Primero desaparecen las unidades y, con otro toque, los edificios. El terreno se queda.")
		Tool.PICK:
			_note(_panel,"Toca algo del mapa para seguir dibujando con eso mismo: una unidad, un edificio o un tipo de terreno.")
		Tool.CAMERA:
			_note(_panel,"Un dedo mueve el mapa y dos lo amplían.")
			_button(_panel,"Ver el mapa entero",func(): board.frame_map())
			_button(_panel,"Acercar",func(): board.set_zoom_factor(board.zoom_factor*1.3))
			_button(_panel,"Alejar",func(): board.set_zoom_factor(board.zoom_factor/1.3))
			var tilted := _button(_panel,"Vista inclinada",func(): pass)
			tilted.toggle_mode = true
			tilted.set_pressed_no_signal(not board.full_board)
			tilted.toggled.connect(func(on: bool): board.set_full_board(not on))
			var grid := _button(_panel,"Mostrar cuadrícula",func(): pass)
			grid.toggle_mode = true
			grid.set_pressed_no_signal(board.grid)
			grid.toggled.connect(func(on: bool): board.show_grid(on))

# --- drawing ----------------------------------------------------------------

func _hint(cells: Array[Vector2i]) -> void:
	var all: Array[Vector2i] = cells.duplicate()
	if tool not in [Tool.MOVE,Tool.PICK]:
		for cell in cells:
			if editor.across(cell) not in all:
				all.append(editor.across(cell))
	var tint: Color = Board.HINT
	if tool == Tool.GROUND:
		tint = Color(GROUND_TINT[ground],0.72)
	elif tool == Tool.ERASE:
		tint = Color(0.95,0.25,0.22,0.6)
	var waiting: Dictionary = {}
	for cell: Vector2i in _fresh:
		var colour := Color(GROUND_TINT[_fresh[cell]],0.72)
		if not waiting.has(colour):
			waiting[colour] = []
		waiting[colour].append(cell)
	board.hint(all,tint,waiting)

func _shape_cells(cell: Vector2i) -> Array[Vector2i]:
	match shape:
		1: return editor.line(_from,cell,width)
		2: return editor.rectangle(_from,cell)
		3: return editor.area(cell)
	return editor.line(_last,cell,width)

var _painted: Array[Vector2i] = []
# New ground waits a moment to be modelled, so that several quick strokes on a
# big map do not stop one another; until then its tiles keep their colour.
const PAUSE := 0.45
var _waiting := -1.0
var _fresh: Dictionary = {} # Tile: its new ground.

func _process(delta: float) -> void:
	if _waiting >= 0.0 and not board.busy():
		_waiting -= delta
		if _waiting < 0.0:
			show_map()

func _stroke_began(cell: Vector2i) -> void:
	_from = cell
	_last = cell
	_painted = []
	editor.begin()
	_stroke_moved(cell)

func _stroke_moved(cell: Vector2i) -> void:
	match tool:
		Tool.GROUND:
			var cells := _shape_cells(cell)
			if shape == 0:
				# The brush leaves its trail; the other shapes are decided at the end.
				for wet in cells:
					if wet not in _painted:
						_painted.append(wet)
			else:
				_painted = cells
			_hint(_painted)
		Tool.SITES:
			if site == SIGNAL:
				editor.raise_signal(cell)
			else:
				editor.build(cell,site,command)
			_painted.append(cell)
			_hint(_painted)
		Tool.UNITS:
			editor.deploy(cell,role,command)
			_painted.append(cell)
			_hint(_painted)
		Tool.ERASE:
			editor.erase([cell])
			_painted.append(cell)
			_hint(_painted)
		Tool.MOVE:
			_hint([_from,cell] as Array[Vector2i])
		Tool.PICK:
			_hint([cell] as Array[Vector2i])
	_last = cell

func _stroke_ended() -> void:
	match tool:
		Tool.GROUND:
			editor.paint(_painted,ground)
			if editor.finish():
				for cell in _painted:
					_fresh[cell] = ground
					_fresh[editor.across(cell)] = ground
				_waiting = PAUSE
				_refresh_bar()
			_hint([] as Array[Vector2i])
			_tell("")
			return
		Tool.MOVE:
			editor.carry(_from,_last)
		Tool.PICK:
			editor.cancel()
			_hint([] as Array[Vector2i])
			pick(_last)
			return
	_hint([] as Array[Vector2i])
	_after(editor.finish(),"")

func _stroke_dropped() -> void:
	editor.cancel()
	_hint([] as Array[Vector2i])

func pick(cell: Vector2i) -> void:
	var units: Array = editor.units_at(cell)
	var here: Dictionary = editor.site_at(cell)
	if not units.is_empty():
		role = units[0]["role"]
		command = units[0]["command"]
		group = DOMAINS.find(Map.domain_of(role))
		choose_tool(Tool.UNITS)
		say("Ahora colocas: %s." % Roles.label(role))
	elif not here.is_empty() or editor.signal_at(cell):
		site = here.get("kind",SIGNAL)
		command = here.get("owner",-1)
		choose_tool(Tool.SITES)
		say("Ahora colocas: %s." % SITES.get(site,"Antena de señal"))
	else:
		ground = editor.data["terrain"][cell.y][cell.x]
		choose_tool(Tool.GROUND)
		say("Ahora pintas: %s." % GROUND[ground])

func roll_ground() -> void:
	_after(editor.random_ground(randi_range(Scenarios.MIN_SEED,Scenarios.MAX_SEED),editor.data["biome"]),"Terreno nuevo. Toca otra vez para otro distinto.")

func copy_half() -> void:
	var way: int = editor.mirror if editor.mirror != Editor.Mirror.NONE else Editor.Mirror.SIDES
	_after(editor.copy_half(way),"Los dos lados son iguales.")

# After every step: what changed is drawn and what went wrong is said.
func _after(changed: bool, news: String) -> void:
	if changed:
		show_map()
	_tell(news,changed)

func _tell(news: String, changed: bool = true) -> void:
	if not editor.remark.is_empty():
		say(editor.remark)
		editor.remark = ""
	elif changed and not news.is_empty():
		say(news)
	elif changed:
		say("Unidades: %d · Edificios: %d" % [editor.data["units"].size(),editor.data["sites"].size()])

func show_map() -> void:
	_waiting = -1.0
	_fresh.clear()
	board.hint([] as Array[Vector2i])
	board.show_map(Map.picture(editor.data))
	_refresh_bar()

func _refresh_bar() -> void:
	_title.text = editor.data["title"]
	_match.text = MATCH_NAMES.get(editor.data["match"],editor.data["match"])
	_undo.disabled = not editor.can_undo()
	_redo.disabled = not editor.can_redo()

# --- map, rules, library ----------------------------------------------------

func _build_sheet() -> void:
	_sheet = PanelContainer.new()
	_sheet.add_theme_stylebox_override("panel",Chrome.box_style(Chrome.SURFACE,Chrome.EDGE,8,12))
	add_child(_sheet)
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,10)
	var page := VBoxContainer.new()
	_sheet.add_child(page)
	var bar := HBoxContainer.new()
	page.add_child(bar)
	_heading(bar,"MAPA Y REGLAS")
	bar.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Chrome.emphasize(_button(bar,"Seguir editando",close_sheet,190),"primary")
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",16)
	page.add_child(row)
	for i in range(3):
		var scroll := ScrollContainer.new()
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		row.add_child(scroll)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation",7)
		scroll.add_child(column)
		_columns.append(column)
	_sheet.hide()

func _open_sheet() -> void:
	_armed = ""
	_fill_sheet()
	_sheet.show()

func close_sheet() -> void:
	_commit_name()
	_sheet.hide()
	_show_palette()

func _pick(parent: Control, caption: String, labels: Array, chosen: int, action: Callable) -> OptionButton:
	_note(parent,caption)
	var menu := _menu(parent,labels,action)
	menu.select(chosen)
	return menu

func _set_rule(changed: bool) -> void:
	_after(changed,"Regla cambiada.")
	_fill_sheet.call_deferred()

func _fill_sheet() -> void:
	for column in _columns:
		_clear(column)
	var data: Dictionary = editor.data
	var left := _columns[0]
	_heading(left,"ESTE MAPA")
	_name = LineEdit.new()
	_name.text = data["title"]
	_name.max_length = Map.MAX_TITLE
	_name.custom_minimum_size.y = 48
	_name.placeholder_text = "Nombre del mapa"
	left.add_child(_name)
	_name.text_submitted.connect(func(_text: String): _commit_name())
	_name.focus_exited.connect(_commit_name)
	var keep := HBoxContainer.new()
	left.add_child(keep)
	Chrome.emphasize(_button(keep,"Guardar",func():
		_commit_name()
		say_in_sheet("Mapa guardado." if save_map() else "No se pudo guardar el mapa.")),"primary")
	_button(keep,"Guardar una copia",func():
		_commit_name()
		map_id = ""
		_saved = ""
		say_in_sheet("Copia guardada." if save_map() else "No se pudo guardar la copia."))
	for child in keep.get_children():
		child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading(left,"MIS MAPAS")
	var maps: Array = library.list()
	if maps.is_empty():
		_note(left,"Aquí aparecerán los mapas que guardes.")
	for entry in maps:
		var row := HBoxContainer.new()
		left.add_child(row)
		var open := _button(row,"%s%s\n%d × %d · %d mandos" % ["● " if entry["id"] == map_id else "",entry["title"],entry["size"].x,entry["size"].y,entry["commands"]],open_saved.bind(entry["id"]))
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.clip_text = true
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		open.custom_minimum_size.y = 58
		open.add_theme_font_size_override("font_size",15)
		var drop := _button(row,"¿Borrar?" if _armed == entry["id"] else "Borrar",_drop.bind(entry["id"]),88)
		if _armed == entry["id"]:
			Chrome.emphasize(drop,"danger")
	var old: Array = library.classic_maps()
	if not old.is_empty():
		_heading(left,"DEL EDITOR ANTERIOR")
		for entry in old:
			_button(left,entry["title"],func(): _begin_map(library.read_classic(entry["id"]),"Mapa anterior abierto en 3D.")).clip_text = true

	var middle := _columns[1]
	_heading(middle,"EMPEZAR OTRO MAPA")
	var sizes: Array = SIZES.map(func(size): return SIZE_NAMES[size])
	var fresh_size := _pick(middle,"Tamaño",sizes,SIZES.find(editor.size()),func(_i: int): pass)
	var fresh_biome := _pick(middle,"Bioma",Biomes.LABELS,Biomes.CHOICES.find(data["biome"]),func(_i: int): pass)
	_button(middle,"Nuevo mapa en blanco",func(): _begin_map(Map.blank(SIZES[fresh_size.selected],Biomes.CHOICES[fresh_biome.selected]),"Mapa en blanco listo."))
	_button(middle,"Nuevo mapa al azar con bases",func(): start_random(SIZES[fresh_size.selected],Biomes.CHOICES[fresh_biome.selected]))
	_heading(middle,"CAMBIAR ESTE MAPA")
	_pick(middle,"Tamaño (el dibujo se conserva y se centra)",sizes,SIZES.find(editor.size()),func(i: int): _set_rule(editor.resize(SIZES[i])))
	_pick(middle,"Bioma",Biomes.LABELS,Biomes.CHOICES.find(data["biome"]),func(i: int): _set_rule(editor.change("biome",Biomes.CHOICES[i])))
	_heading(middle,"COMPARTIR")
	_note(middle,"El código contiene el mapa completo. Quien lo reciba lo pega aquí.")
	_button(middle,"Copiar código del mapa",func():
		DisplayServer.clipboard_set(Map.share_code(editor.data))
		say_in_sheet("Código copiado."))
	_code = LineEdit.new()
	_code.placeholder_text = "Pega aquí un código"
	_code.custom_minimum_size.y = 48
	middle.add_child(_code)
	_button(middle,"Abrir el código",func(): open_code(_code.text))

	var right := _columns[2]
	_heading(right,"REGLAS")
	var formats: Array = MATCHES.duplicate()
	if data["match"] not in formats:
		formats.append(data["match"])
	_pick(right,"Quién combate",formats.map(func(format): return MATCH_NAMES.get(format,format)),formats.find(data["match"]),func(i: int): _set_rule(editor.set_match(formats[i])))
	if data["match"] == "":
		_pick(right,"Empieza",["Tú","El rival"],data["starter"],func(i: int): _set_rule(editor.change("starter",i)))
	var fog := CheckButton.new()
	fog.text = "Niebla de guerra"
	fog.custom_minimum_size.y = 48
	fog.set_pressed_no_signal(data["fog"])
	fog.toggled.connect(func(on: bool): _set_rule(editor.change("fog",on)))
	right.add_child(fog)
	_pick(right,"Clima al empezar",Weather.TYPES.map(func(kind): return Weather.LABELS[kind]),Weather.TYPES.find(data["weather"]),func(i: int): _set_rule(editor.change("weather",Weather.TYPES[i])))
	var changing := CheckButton.new()
	changing.text = "El clima cambia durante la partida"
	changing.custom_minimum_size.y = 48
	changing.set_pressed_no_signal(data["changing_weather"])
	changing.toggled.connect(func(on: bool): _set_rule(editor.change("changing_weather",on)))
	right.add_child(changing)
	_heading(right,"DINERO INICIAL")
	for who in range(data["credits"].size()):
		var sums: Array = MONEY.duplicate()
		if data["credits"][who] not in sums:
			sums.append(data["credits"][who])
			sums.sort()
		_pick(right,Map.command_name(data,who),sums.map(func(sum): return "%d créditos" % sum),sums.find(data["credits"][who]),func(i: int):
			var purses: Array = editor.data["credits"].duplicate()
			purses[who] = sums[i]
			_set_rule(editor.change("credits",purses)))
	_heading(right,"VICTORIA")
	_note(right,"Gana quien elimine al ejército rival." if data["signals"].is_empty() else "Gana quien elimine al rival o llegue antes a los puntos de señal con las antenas.")
	if not data["signals"].is_empty():
		var goals: Array = [3,5,7,10,15,20]
		if data["signal_target"] not in goals:
			goals.append(data["signal_target"])
			goals.sort()
		_pick(right,"Puntos de señal",goals.map(func(goal): return str(goal)),goals.find(data["signal_target"]),func(i: int): _set_rule(editor.change("signal_target",goals[i])))
	_heading(right,"REVISIÓN")
	var issues: Array = Map.problems(data)
	for text in issues:
		_note(right,"✖ "+text).add_theme_color_override("font_color",Color("#ff9d93"))
	if issues.is_empty():
		_note(right,"✔ El mapa se puede jugar.").add_theme_color_override("font_color",Color("#8fe0bd"))
	for text in Map.advice(data):
		_note(right,"• "+text)

func say_in_sheet(text: String) -> void:
	say(text)
	_fill_sheet.call_deferred()

func _commit_name() -> void:
	if not is_instance_valid(_name) or not _name.is_inside_tree() or _name.text == editor.data["title"]:
		return
	if _name.text.strip_edges().is_empty():
		_name.text = editor.data["title"]
		return
	editor.change("title",_name.text.strip_edges())
	show_map()

func changed() -> bool:
	return Map.encode(editor.data) != _saved

func save_map() -> bool:
	var id: String = library.save(editor.data,map_id)
	if id.is_empty():
		return false
	map_id = id
	_saved = Map.encode(editor.data)
	return true

# Leaving a map never loses work: it is saved first.
func _keep() -> bool:
	_commit_name()
	if not changed() or save_map():
		return true
	say("No se pudo guardar el mapa: sigue abierto.")
	return false

func _begin_map(data: Dictionary, news: String, id: String = "") -> bool:
	if not _keep():
		return false
	if not editor.open(data):
		say_in_sheet("No se pudo abrir el mapa.")
		return false
	map_id = id
	_saved = Map.encode(editor.data)
	command = 0
	show_map()
	board.frame_map()
	_sheet.hide()
	_show_palette()
	say(news)
	return true

func open_saved(id: String) -> bool:
	return _begin_map(library.read(id),"Mapa abierto.",id)

func open_code(text: String) -> bool:
	var data: Dictionary = Map.from_code(text)
	if data.is_empty():
		say_in_sheet("Ese código es de tu progreso: se pega en Partidas guardadas." if text.contains("TARVOKACOPIA") else "Ese código no es de un mapa o está incompleto.")
		return false
	if not _begin_map(data,"Mapa recibido. Se guarda en tus mapas."):
		return false
	return save_map()

func start_random(size: Vector2i, biome: String) -> void:
	var fresh := Editor.new()
	fresh.open(Map.blank(size,biome))
	fresh.set_match(editor.data["match"])
	if not fresh.has_room_for_bases():
		fresh.set_match("")
	for attempt in range(6):
		fresh.random_ground(randi_range(Scenarios.MIN_SEED,Scenarios.MAX_SEED),biome)
		if fresh.automatic_bases():
			break
	_begin_map(fresh.data,"Mapa al azar listo para jugar o cambiar.")

func _drop(id: String) -> void:
	if _armed != id:
		_armed = id
	else:
		_armed = ""
		library.remove(id)
		if id == map_id:
			map_id = ""
			_saved = "" # The open one can still be saved again.
	_fill_sheet.call_deferred()

# --- host -------------------------------------------------------------------

func request_back() -> void:
	if _sheet.visible:
		close_sheet()
	elif _keep():
		back_requested.emit()

func _play() -> void:
	var issues: Array = Map.problems(editor.data)
	if not issues.is_empty():
		say(issues[0])
		return
	offline_battle_ready.emit(Map.start_battle(editor.data))

func play_summary() -> String:
	return "%s · %s. %s" % [editor.data["title"],MATCH_NAMES.get(editor.data["match"],editor.data["match"]),
		"Gana quien elimine al ejército rival." if editor.data["signals"].is_empty() else "Gana quien elimine al rival o reúna %d puntos de señal." % editor.data["signal_target"]]

func victory_warning() -> String:
	return Map.hopeless(editor.data)

func save_before_play() -> bool:
	return (not changed() and not map_id.is_empty()) or save_map()

func show_start_error() -> void:
	say("No se pudo iniciar el mapa. Tu partida se conserva.")
