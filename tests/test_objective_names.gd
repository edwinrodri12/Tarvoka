extends SceneTree

# The names of the places on the maps of the story can always be read: on the
# screen, clear of the health of the units and of one another, on the fifty
# missions as they begin and with the squads standing on those places.
const Overlay = preload("res://scripts/ui/CampaignObjectiveOverlay.gd")
const Bridge = preload("res://scripts/ui/TerrainVisualMapBridge3D.gd")

var checks := 0
var failures := 0

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL "+what)
		print("FAIL "+what)

func _initialize() -> void:
	call_deferred("_run")

func _spots() -> void:
	# A tile of 60 x 60 with its middle at 100 and its far side at 70.
	var box := Rect2(80,116,40,20)
	var none: Array[Rect2] = []
	_check(Overlay.spot(box,100,70,false,none) == box,"under the place when nothing covers it")
	var south: Array[Rect2] = [Rect2(70,120,60,20)]
	_check(Overlay.spot(box,100,70,false,south).position == Vector2(80,90),"on the empty tile when a unit is just below")
	_check(Overlay.spot(box,100,70,true,south).position == Vector2(80,50),"beyond the tile when somebody stands on it")
	var both: Array[Rect2] = [Rect2(70,120,60,20),Rect2(70,60,60,25)]
	_check(Overlay.spot(box,100,70,true,both).position == Vector2(80,39),"above the health of whoever stands on it")
	var full: Array[Rect2] = [Rect2(0,0,400,400)]
	_check(Overlay.spot(box,100,70,true,full) == box,"and in its usual place when there is no room")
	var aside: Array[Rect2] = [Rect2(400,120,60,20)]
	_check(Overlay.spot(box,100,70,true,aside) == box,"a unit elsewhere moves nothing")

# Tells how many names of a mission are covered.
func _read(screen: Control, what: String) -> int:
	var board: Control = screen.board.native_board
	var names: Array = board.objectives.layout()
	var health: Array = board.unit_status.badges()
	var whole := Rect2(Vector2.ZERO,board.holder.size)
	var hidden := 0
	for i in range(names.size()):
		var box: Rect2 = names[i]["box"]
		_check(whole.grow(1.0).encloses(box),"%s: %s is on the screen %s" % [what,names[i]["text"],box])
		if health.any(func(other): return other.intersects(box)) or names.any(func(other): return other != names[i] and other["box"].intersects(box)):
			hidden += 1
			print("  covered in %s: %s" % [what,names[i]["text"]])
	return hidden

func _run() -> void:
	_spots()
	# A road that comes to the edge of the map leaves it; one that ends inside
	# the map, or at what is not known, does not.
	var land := []
	for y in range(8):
		var row := []
		for x in range(10):
			row.append("road" if y == 3 or (x == 5 and y > 5) else "plain")
		land.append(row)
	var tiles := {}
	for x in [0,8]:
		for tile in Bridge.collect(land,Vector2i(x,0))["cells"]:
			tiles[tile["cell"]] = tile["roads"]
	_check(tiles[Vector2i(0,3)]["west"] and tiles[Vector2i(9,3)]["east"],"a road leaves the map at both ends")
	_check(not tiles[Vector2i(0,3)]["north"] and not tiles[Vector2i(0,0)]["west"],"and only the road")
	_check(tiles[Vector2i(5,7)]["south"] and not tiles[Vector2i(5,6)]["north"],"one that begins in the map has its beginning")
	var known := {Vector2i(3,3):true,Vector2i(4,3):true}
	for tile in Bridge.collect(land,Vector2i.ZERO,Vector2i(8,8),known,known,true)["cells"]:
		if tile["cell"] == Vector2i(3,3):
			_check(not tile["roads"]["west"],"a road into the unknown says nothing")
	root.size = Vector2i(1544,720)
	var covered := 0
	for number in range(2,51):
		var screen: Control = load("res://scenes/CampaignChapter%02d.tscn" % number).instantiate()
		root.add_child(screen)
		await process_frame
		screen.board.use_native_3d = true
		screen._refresh()
		var rules: Object = screen.mission_rules if number >= 8 else screen.Mission
		screen.mission = rules.begin({}) if number >= 30 else rules.start()
		screen._refresh()
		for i in range(4):
			await process_frame
		covered += _read(screen,"C%02d" % number)
		var board: Control = screen.board.native_board
		var field: Dictionary = board._saved_field.duplicate(true)
		var places: Array = board._marked.keys()
		for unit in field["units"]:
			if unit["faction"] == 0 and unit["hp"] > 0 and not places.is_empty():
				unit["pos"] = places.pop_front()
		board.sync_board(field,"",Vector2i(-1,-1),{},{},board._marked.duplicate(),false,board._saved_faction,board._saved_sight,board._night,board._prop_key.duplicate(true))
		for i in range(3):
			await process_frame
		covered += _read(screen,"C%02d with the squads there" % number)
		screen.free()
		await process_frame
	_check(covered == 0,"%d names are covered" % covered)
	print("%s objective names: %d checks, %d failures" % ["PASS" if failures == 0 and checks >= 100 else "FAILED",checks,failures])
	quit(1 if failures else 0)