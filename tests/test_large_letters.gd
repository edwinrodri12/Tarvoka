extends SceneTree
# With very large letters every screen really grows, nothing is cut and
# nothing ends outside the screen. The menus are opened by their buttons, as a
# player does, on a wide phone and on a 16:9 one.
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const PHONES := [Vector2i(1544,720),Vector2i(1280,720)]
# Screen: the buttons that lead to it from the main menu.
const ROUTES := {
	"menu principal": [],
	"historia": ["MODO HISTORIA"],
	"escaramuza": ["ESCARAMUZA"],
	"facciones": ["ESCARAMUZA","CAMBIAR FACCIONES"],
	"editor de mapas": ["ESCARAMUZA","CREA TU PROPIO"],
	"arsenal": ["ARSENAL"],
	"partidas guardadas": ["PARTIDAS GUARDADAS"],
	"otro teléfono": ["PARTIDAS GUARDADAS","OTRO TELÉFONO"],
	"academia": ["ACADEMIA"],
	"ajustes": ["AJUSTES"],
	"créditos": ["CRÉDITOS"],
	"Wi-Fi": ["ONLINE"]
}
const PAGES := ["Batalla","Ejército","Producción","Evolución","Ajustes"]
var checks := 0
var failures := 0
var main

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("LETTERS: "+what)

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _shown(node: Node) -> bool:
	return not (node is CanvasItem and not node.visible or node is Window and node != root and not node.visible)

func _texts(node: Node, moving: bool, out: Array) -> void:
	if not _shown(node):
		return
	if (node is Label or node is Button) and node.is_visible_in_tree() and not node.text.strip_edges().is_empty() and node.size.x > 1.0:
		out.append([node,moving])
	for child in node.get_children():
		_texts(child,moving or node is ScrollContainer,out)

func _tap(words: String) -> bool:
	var all: Array = []
	_texts(root,false,all)
	all.reverse()
	for entry in all:
		if entry[0] is Button and not entry[0].disabled and entry[0].text.to_upper().contains(words):
			entry[0].pressed.emit()
			await _frames(30)
			return true
	return false

func _at_home() -> bool:
	var all: Array = []
	_texts(root,false,all)
	return main.home_menu.is_visible_in_tree() and not all.any(func(entry): return entry[0].text.to_upper().contains("VOLVER") or entry[0].text == "OMITIR")

# The room of a button for its words, or of a label that hides what is left over.
func _is_cut(node: Control) -> bool:
	if not node.clip_text or node.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return false
	var room: float = node.size.x
	if node is Button:
		room -= node.get_theme_stylebox("normal").get_minimum_size().x
		if node is OptionButton:
			room -= node.get_theme_icon("arrow").get_width()
	var font: Font = node.get_theme_font("font")
	for line in node.text.split("\n"):
		if font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,node.get_theme_font_size("font_size")).x > room+1.5:
			return true
	return false

# Every text of the screen and the pixels of its letters. In a battle only its
# own layer counts: the old panels stay covered behind it.
func _look(where: String, on: Node = root) -> Dictionary:
	var all: Array = []
	_texts(on,false,all)
	_check(all.size() >= 3,where+" is open")
	var screen: Rect2 = Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(1.5)
	var sizes: Dictionary = {}
	for entry in all:
		var node: Control = entry[0]
		var name: String = node.text.left(40).replace("\n"," / ")
		var pixels: float = node.get_theme_font_size("font_size")*root.content_scale_factor
		sizes[name] = minf(pixels,sizes.get(name,INF))
		if Mode.interface_size() == 0:
			continue
		if not entry[1]:
			_check(screen.encloses(node.get_global_rect()),"%s: '%s' is on the screen, %s" % [where,name,node.get_global_rect()])
		_check(not _is_cut(node),"%s: '%s' fits in %d" % [where,name,int(node.size.x)])
	return sizes

func _tour(phone: Vector2i, size: int) -> Dictionary:
	Mode.set_interface_size(size)
	Mode.apply_interface_size(root)
	root.size = phone
	await _frames(4)
	main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(20)
	main.board.autosave_enabled = false
	main._acquire_system_back() # Only Android has it by itself.
	var seen: Dictionary = {}
	main._show_home_menu()
	await _frames(12)
	for name: String in ROUTES:
		var there := true
		for words: String in ROUTES[name]:
			there = there and await _tap(words)
		_check(there,"%s opens" % name)
		await _frames(12)
		seen[name] = _look("%s %d %s" % [name,phone.x,Mode.SIZE_NAMES[size]])
		# Back with the gesture of the phone, one screen at a time.
		# The story shows its prologue the first time: one screen more.
		var steps := 0
		while not _at_home() and steps <= ROUTES[name].size():
			main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await _frames(12)
			steps += 1
		_check(_at_home(),"%s leads back to the menu" % name)
	main.home_menu.hide()
	# Conquest with evolution, the match that shows most.
	main.board.new_game(0,true,true,false,true,true,true,0,0,Vector2i(24,18),{"0":"confederacion_solar","1":"union_verde"},"clear",false,Winter.TEMPERATE,true,true)
	_check(main.board.state["economy"].has("facility_progression"),"with evolution")
	main._open_battle_3d()
	await _frames(40)
	seen["batalla"] = _look("batalla %d %s" % [phone.x,Mode.SIZE_NAMES[size]],main.battle_3d_view)
	for site: Dictionary in main.board.state["economy"]["sites"]:
		if site["owner"] == 0 and site["kind"] == "factory":
			main.battle_3d_view.tap_battle_cell(site["pos"])
			break
	await _frames(20)
	seen["cuartel"] = _look("cuartel %d %s" % [phone.x,Mode.SIZE_NAMES[size]],main.battle_3d_view)
	_check(await _tap("VER UNIDADES"),"the units on sale open")
	await _frames(20)
	seen["compra"] = _look("compra %d %s" % [phone.x,Mode.SIZE_NAMES[size]],main.command_menu)
	_check(await _tap("VOLVER AL MAPA"),"and close")
	await _frames(30)
	_check(main.battle_3d_view.is_visible_in_tree(),"back on the map")
	var mine: Array = main.board.state["units"].filter(func(unit): return unit["faction"] == 0)
	main.battle_3d_view._select_3d_unit(mine[0]["id"])
	await _frames(12)
	seen["unidad elegida"] = _look("unidad elegida %d %s" % [phone.x,Mode.SIZE_NAMES[size]],main.battle_3d_view)
	main.command_menu.open_for(main.board,"")
	await _frames(12)
	var tabs: TabContainer = main.command_menu.tabs
	for page: String in PAGES:
		for i in range(tabs.get_tab_count()):
			if tabs.get_tab_title(i).contains(page) and not tabs.is_tab_hidden(i):
				tabs.current_tab = i
				await _frames(8)
				seen[page] = _look("%s %d %s" % [page,phone.x,Mode.SIZE_NAMES[size]],main.command_menu)
	main.queue_free()
	await _frames(4)
	return seen

func _run() -> void:
	DirAccess.remove_absolute(Mode.FILE_PATH)
	Mode.reload()
	Mode.play_as_player()
	for phone: Vector2i in PHONES:
		var normal: Dictionary = await _tour(phone,0)
		for size in [1,2]:
			var large: Dictionary = await _tour(phone,size)
			_check(large.keys() == normal.keys(),"the same screens at %s: %s" % [Mode.SIZE_NAMES[size],large.keys()])
			for screen: String in normal:
				var shared := 0
				for text: String in normal[screen]:
					if large.get(screen,{}).has(text):
						shared += 1
						# Half of the promised growth at least, also for names in narrow
						# places; a headline that was already huge may stay.
						_check(normal[screen][text] >= 24.0 or large[screen][text] >= normal[screen][text]*(1.0+(Mode.SIZES[size]-1.0)*0.5),"%s %d: '%s' grows, %.1f to %.1f" % [screen,phone.x,text,normal[screen][text],large[screen][text]])
				_check(shared >= 3,"%s %d keeps its texts at %s" % [screen,phone.x,Mode.SIZE_NAMES[size]])
	DirAccess.remove_absolute(Mode.FILE_PATH)
	print("PASS large letters: %d checks" % checks if failures == 0 and checks > 2000 else "FAIL large letters: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)