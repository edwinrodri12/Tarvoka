extends SceneTree

# The screen of every story chapter with the map it starts on now: the board
# shows 16 x 12 tiles, objectives are where the rules look for them, buildings
# stand on the ground and never enter the mission. With SHEET_OUT it writes
# contact sheets of all the maps.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const LARGE := [20,27,49]
const SHOT := Vector2i(772,360)

# Orders given by touching a place: who, where on the first map, what it says.
const TOUCHES := {
	11:["G","BRIDGE","cut_bridge:G"],12:["G1","TOWN","town:G1"],13:["R","CONSOLE","aa:R"],14:["G","DEPOT","fabricate"],
	17:["R","RELAY","restore"],22:["R","GATE","negotiate"],23:["R","CONTACT","contact"],
	26:["R","WEST","contact:west"],28:["R","RELAY","scan"],29:["R","SERVER","scan:server"],
}

# Places that the mission, as it starts now, adds to those of its first map.
const ADDED := {11:{Vector2i(9,2):"PUEBLO"}}

var checks := 0
var failures := 0
var sheets: Array[Image] = []

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL "+what)
		print("FAIL "+what)

func _initialize() -> void:
	_run.call_deferred()

func _opening(screen: Control, chapter: int) -> Dictionary:
	if chapter == 1:
		return screen.Mission.start_c01()
	if chapter < 8:
		return screen.Mission.start()
	if screen.briefing.has("setup"):
		return screen.briefing["setup"].call()
	return screen.mission_rules.start()

func _run() -> void:
	var only: PackedStringArray = OS.get_environment("CHAPTERS").split(",",false)
	for chapter in range(1,51):
		if chapter in LARGE or (not only.is_empty() and not str(chapter) in only):
			continue
		await _chapter(chapter)
	if not OS.get_environment("SHEET_OUT").is_empty():
		var index := 0
		while index*8 < sheets.size():
			var page := Image.create(SHOT.x*2,SHOT.y*4,false,Image.FORMAT_RGB8)
			for i in range(8):
				if index*8+i < sheets.size():
					page.blit_rect(sheets[index*8+i],Rect2i(Vector2i.ZERO,SHOT),Vector2i(i%2*SHOT.x,i/2*SHOT.y))
			page.save_png(OS.get_environment("SHEET_OUT")+"/mapas_historia_%d.png" % (index+1))
			index += 1
	print("%s story screens on their maps: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures > 0 else 0)

func _chapter(chapter: int) -> void:
	var name := "C%02d" % chapter
	var screen: Control = load("res://scenes/CampaignChapter%02d.tscn" % chapter).instantiate()
	if chapter == 1:
		screen.use_native_3d = true
	root.add_child(screen)
	await process_frame
	var state: Dictionary = _opening(screen,chapter)
	if chapter == 1:
		screen.mission = state
		screen._set_board(state)
	else:
		screen.board.use_native_3d = true
		screen.mission = state
		screen._refresh()
	if screen.shell.briefing_open():
		screen.shell.toggle_briefing()
	for _i in range(4):
		await process_frame
	var native: Control = screen.native_board if chapter == 1 else screen.board.native_board
	_check(native.visible and native.dimensions == Maps.SIZE,"%s board is %s" % [name,native.dimensions])
	_check(not native._marked.is_empty(),name+" shows objectives")
	for cell in native._marked:
		_check(Rect2i(Maps.ORIGIN,Vector2i(10,8)).has_point(cell),"%s objective %s at %s is in the mission ground" % [name,native._marked[cell],cell])
	# The same chapter on its first map: every label moves with its place.
	var now: Dictionary = native._marked.duplicate()
	if chapter > 1:
		Maps.edition = Maps.FIRST
		screen.mission = _opening(screen,chapter)
		screen._refresh()
		Maps.edition = Maps.LATEST
		_check(native.dimensions == Vector2i(10,8) and native.scenery.is_empty(),name+" still opens an old game")
		var before := {}
		for cell in native._marked:
			before[cell+Maps.ORIGIN] = native._marked[cell]
		for place in ADDED.get(chapter,{}):
			before[place+Maps.ORIGIN] = ADDED[chapter][place]
		_check(before == now,"%s labels: %s / first map %s" % [name,now,before])
		screen.mission = state
		screen._refresh()
	if TOUCHES.has(chapter):
		var row: Array = TOUCHES[chapter]
		var place: Vector2i = screen.mission_rules.get_script_constant_map()[row[1]]
		screen.selected = row[0]
		_check(screen._special_order(place+Maps.ORIGIN) == row[2],"%s %s at its place: %s" % [name,row[2],screen._special_order(place+Maps.ORIGIN)])
		_check(screen._special_order(place) != row[2],name+" not at the old place")
		screen.selected = ""
	if chapter == 21:
		screen.selected = screen.Mission.EW
		_check(screen._special_order(screen.Mission.STATIONS["north"]+Maps.ORIGIN) == "listen:north","C21 listens to the customs")
		screen.selected = ""
	var sites: Array = Maps.scenery(name,state)
	_check(native.scenery == sites,name+" board has the buildings of its map")
	var fogged: bool = Maps._field(state).get("fog_enabled",false)
	var drawn := 0
	for site in sites:
		var pos: Vector2i = site["pos"]
		if native.scene.find_child("Instalacion3D_%s_%d_%d" % [site["kind"],pos.x,pos.y],true,false) != null:
			drawn += 1
	_check(drawn == sites.size() or fogged,"%s draws %d of %d buildings" % [name,drawn,sites.size()])
	_check(not str(state).contains("shipyard") and Maps._field(state).get("economy",{}).get("sites",[]).size() <= 2,name+" rules do not know them")
	if not OS.get_environment("SHEET_OUT").is_empty():
		for _i in range(6):
			await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(SHOT.x,SHOT.y,Image.INTERPOLATE_LANCZOS)
		sheets.append(image)
	screen.free()
	await process_frame