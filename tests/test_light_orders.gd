extends SceneTree

# Edwin (S23 Ultra): "como que se congela la pantalla por un segundo antes de
# comenzar cada animación". Touching a unit, choosing where it goes and
# confirming it only do again what has changed. Here everything that is kept
# from one order to the next is compared with the same thing worked out from
# nothing, and what nobody sees must not be drawn.
const Rules = preload("res://scripts/core/Rules.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Ranges = preload("res://scripts/ui/BattleRanges3D.gd")
const Rock = preload("res://scripts/ui/BattleStudioMountain3D.gd")
const Tracks = preload("res://scripts/ui/G11FinishV2.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Shelf = preload("res://scripts/ui/UnitArtShelf.gd")
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const SIZES := [Vector2i(10,8),Vector2i(16,12),Vector2i(24,18),Vector2i(48,36)]
const KINDS := ["plain","road","forest","mountain","water"]

var failures := 0
var checks := 0
var drawn := {}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 40:
			push_error("light orders: "+label)

func _random_land(rng: RandomNumberGenerator, dims: Vector2i) -> Array:
	var land := []
	for y in dims.y:
		var row := []
		for x in dims.x:
			row.append(KINDS[rng.randi()%5] if rng.randf() < 0.5 else "plain")
		land.append(row)
	return land

# Rules.field: the same field while its tiles are the same.
func _fields(rng: RandomNumberGenerator) -> void:
	for dims in SIZES:
		var land := _random_land(rng,dims)
		_check(Rules.valid_terrain(land),"%s is a field" % dims)
		var kept: Array = Rules.field(land)
		_check(kept == land and not is_same(kept,land) and not is_same(kept[0],land[0]),"what is kept is a copy")
		_check(is_same(kept,Rules.field(land)) and is_same(kept,Rules.field(land.duplicate(true))),"the same one again")
		var was: String = land[1][2]
		land[1][2] = "lava"
		_check(not Rules.valid_terrain(land) and Rules.field(land).is_empty(),"a tile that does not exist, written in place")
		land[1][2] = 3
		_check(not Rules.valid_terrain(land),"nor a number")
		land[1][2] = "water" if was != "water" else "plain"
		_check(Rules.valid_terrain(land) and Rules.field(land) == land and not is_same(Rules.field(land),kept),"another tile, another field")
		land[1][2] = was
		_check(Rules.field(land) == land,"and back")
		var cut: Array = land.duplicate(true)
		cut[0].pop_back()
		_check(not Rules.valid_terrain(cut),"a short row")
		# Many others in between: what falls out of the list is read again.
		for i in Rules.FIELDS+2:
			Rules.field(_random_land(rng,SIZES[i%4]))
		_check(Rules.valid_terrain(land) and Rules.field(land) == land,"after many others")
	_check(not Rules.valid_terrain([]) and not Rules.valid_terrain([["plain"]]),"no field at all")

# Visibility: the same sight as with nothing kept, whatever changes in place.
func _sight(rng: RandomNumberGenerator) -> void:
	for turn in 60:
		var dims: Vector2i = SIZES[turn%4]
		var units := []
		for i in rng.randi_range(1,30):
			units.append({"id":"u%d" % i,"faction":rng.randi()%2,"hp":rng.randi_range(0,10),"role":"tank","vision":rng.randi_range(1,6),
				"pos":Vector2i(rng.randi()%dims.x,rng.randi()%dims.y)})
		var sites := []
		for i in rng.randi_range(0,8):
			sites.append({"kind":"city","owner":rng.randi_range(-1,1),"pos":Vector2i(rng.randi()%dims.x,rng.randi()%dims.y)})
		var state := {"terrain":_random_land(rng,dims),"units":units,"economy":{"sites":sites,"credits":[0,0]},
			"explored":{"0":[Vector2i(0,0),Vector2i(dims.x+3,0)],"1":[]},"fog_enabled":turn%7 != 0,"faction":0}
		for change in ["nothing","somebody walks","somebody falls","a forest burns","a city changes hands","a camp"]:
			match change:
				"somebody walks": units[0]["pos"] = Vector2i(rng.randi()%dims.x,rng.randi()%dims.y)
				"somebody falls": units[-1]["hp"] = 0
				"a forest burns": state["terrain"][rng.randi()%dims.y][rng.randi()%dims.x] = KINDS[rng.randi()%5]
				"a city changes hands":
					if not sites.is_empty():
						sites[0]["owner"] = 1-maxi(sites[0]["owner"],0)
				"a camp": state["camps"] = [{"kind":"reconocimiento","pos":Vector2i(1,1),"owner":turn%2,"hp":5,"max_hp":8,"vision":5}]
			for side in [0,1]:
				var label := "%d, %s, side %d" % [turn,change,side]
				var kept := Visibility.visible_cells(state,side)
				var again := Visibility.visible_cells(state,side)
				var known := Visibility.explored_cells(state,side)
				Visibility._sights = []
				Rules._fields = []
				_check(kept == Visibility.visible_cells(state,side) and kept == again,"sight of "+label)
				_check(kept.keys() == again.keys(),"in the same order, "+label)
				_check(known == Visibility.explored_cells(state,side) and not known.has(Vector2i(dims.x+3,0)),"what was explored, "+label)
				# Whoever asks may write on the answer.
				again[Vector2i(-5,-5)] = true
				_check(not Visibility.visible_cells(state,side).has(Vector2i(-5,-5)),"nobody else's answer, "+label)

# The ground, its coloured tiles and its massifs.
func _ground(rng: RandomNumberGenerator) -> void:
	for turn in 8:
		var dims: Vector2i = SIZES[turn%4]
		var land: Array = Scenarios.selected_terrain(Scenarios.WORLD_SCENARIO_ID,dims,500+turn*31,"temperate").duplicate(true)
		for y in dims.y:
			for x in dims.x:
				if turn%3 == 0 and rng.randf() < 0.2:
					land[y][x] = "mountain"
		var sight := {}
		if turn%2 == 1:
			sight = {"explored":{},"visible":{}}
			for y in dims.y:
				for x in dims.x:
					if x < dims.x*2/3 or y%5 == 0:
						sight["explored"][Vector2i(x,y)] = true
						if x < dims.x/2:
							sight["visible"][Vector2i(x,y)] = true
		var scene: Node3D = Terrain.build({"terrain":land,"units":[],"faction":0,"winner":-1},"",0,false,false,false,false,false,true,sight)
		var cells: Dictionary = scene.get_meta("public_cells")
		var relief: Dictionary = scene.get_meta(Rock.RELIEF,{})
		for y in dims.y+1:
			for x in dims.x+1:
				_check(Terrain._vertex_height(cells,Vector2i(x,y)) == Terrain._corner_height(cells,Vector2i(x,y)),"height of the corner %d,%d of %d" % [x,y,turn])
		var half: float = Terrain.CELL*0.49
		var sides := [Vector2(-half,-half),Vector2(half,-half),Vector2(half,half),Vector2(-half,half)]
		for cell in cells:
			if relief.has(cell):
				continue
			var tile: PackedVector3Array = Ranges.tile_surface(cells,cell,{})
			var good: bool = tile.size() == 12
			for i in 4 if good else 0:
				for j in 2:
					var side: Vector2 = sides[(i+j)%4]
					var at: Vector3 = Terrain.world_at(cell)+Vector3(side.x,Terrain.height_at(cells,cell,side.x,side.y)+Ranges.ROAD_CLEARANCE,side.y)
					good = good and tile[i*3+j*2].distance_to(at) < 0.0001
				good = good and tile[i*3+1].distance_to(Terrain.world_at(cell)+Vector3.UP*(Terrain.height_at(cells,cell)+Ranges.ROAD_CLEARANCE)) < 0.0001
			_check(good,"the coloured tile %s of %d lies on its ground" % [cell,turn])
		# The massifs, with the colours of the ground at hand and without them.
		if DisplayServer.get_name() != "headless":
			var made := []
			for tints in [{},_corner_tints(cells)]:
				Rock._mesh_cache.clear()
				Rock._pieces.clear()
				Terrain._ground_cache = {}
				var many: int = tints.size()
				var parent := Node3D.new()
				if turn%2 == 1:
					parent.set_meta(Terrain.Sight.FOG,true)
				Terrain._make_mountain_ridges(parent,cells,"temperate",true,[],tints)
				_check(many == 0 or tints.size() == many,"no colour outside the ground (%d)" % turn)
				made.append(parent.get_children().filter(func(node): return node is MeshInstance3D).map(func(node): return [node.name,node.position,node.mesh.surface_get_arrays(0)])+[parent.get_meta(Rock.RELIEF,null)])
				parent.free()
			_check(made[0] == made[1],"the same massifs (%d)" % turn)
		scene.free()
	Rock._mesh_cache.clear()
	Rock._pieces.clear()
	Terrain._ground_cache = {}

func _corner_tints(cells: Dictionary) -> Dictionary:
	var tints := {}
	for cell in cells:
		if cells[cell]["kind"] not in ["unknown","water"]:
			for step in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]:
				Terrain._cached_corner_tint(cells,cell+step,tints,"temperate")
	return tints

# The launcher asks for its pieces by name in every frame.
func _pieces() -> void:
	var trucks := []
	for i in 2:
		var truck := Node3D.new()
		truck.name = "Lanzador%d" % i
		for name in ["Torre","Rueda"]:
			var part := Node3D.new()
			part.name = name
			truck.add_child(part)
			var inner := Node3D.new()
			inner.name = name+"Dentro"
			part.add_child(inner)
		trucks.append(truck)
	for turn in 2:
		for truck in trucks:
			for name in ["Torre","TorreDentro","Rueda","RuedaDentro","Nada"]:
				_check(Tracks.part(truck,name) == truck.find_child(name,true,false),"%s of %s" % [name,truck.name])
	# A piece that is replaced, taken away, or put on the other one.
	var truck: Node3D = trucks[0]
	var old: Node3D = truck.get_node("Torre")
	truck.remove_child(old)
	_check(Tracks.part(truck,"Torre") == null and Tracks.part(truck,"TorreDentro") == null,"a piece taken away")
	trucks[1].get_node("Torre").free()
	trucks[1].add_child(old)
	_check(Tracks.part(trucks[1],"Torre") == old and Tracks.part(truck,"Torre") == null,"a piece of the other one")
	var fresh := Node3D.new()
	fresh.name = "Torre"
	truck.add_child(fresh)
	_check(Tracks.part(truck,"Torre") == fresh,"its replacement")
	for i in Tracks.KNOWN_OWNERS+3:
		var other := Node3D.new()
		other.add_child(Node3D.new())
		other.get_child(0).name = "Torre"
		_check(Tracks.part(other,"Torre") == other.get_child(0),"one of many")
		other.free()
	_check(Tracks.part(truck,"Torre") == fresh,"after many")
	for one in trucks:
		one.free()

func _watch(node: Node) -> void:
	if node is CanvasItem and not node.draw.is_connected(_count.bind(node)):
		node.draw.connect(_count.bind(node))
	for child in node.get_children(true):
		_watch(child)

func _count(item: CanvasItem) -> void:
	var light: float = item.self_modulate.a
	var node: Node = item
	while node != null:
		if node is CanvasItem:
			light *= node.modulate.a
		node = node.get_parent()
	var key: String = "unseen" if light == 0.0 else "seen"
	drawn[key] = drawn.get(key,0)+1
	drawn[item] = drawn.get(item,0)+1

func _wait(frames: int) -> void:
	for i in frames:
		await process_frame

# The player's battle: in 3D, with the flat board behind it, out of sight.
func _battle() -> void:
	Mode.play_as_player()
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _wait(6)
	var board: Control = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.require_order_confirmation = true
	if main.home_menu != null:
		main.home_menu.hide()
	board.new_game(0,false,false,false,true,true,true,0,7,Vector2i(16,12))
	node_added.connect(func(node): _watch.call_deferred(node))
	_watch(root)
	main._default_live_3d = true
	main._schedule_default_battle_3d()
	for i in 6000:
		await process_frame
		if main.battle_3d_view != null and main.battle_3d_view.visible and not (is_instance_valid(main._battle_loading) and main._battle_loading.visible):
			break
	var view: Control = main.battle_3d_view
	_check(view != null and view.visible,"the battle opens")
	if view == null:
		return
	while Shelf.tick():
		await process_frame
	await _wait(10)
	_check(board.covered and main.battle_hud_overlay.modulate.a == 0.0,"the flat board is behind it")
	drawn.clear()
	var written: int = main.unit_summary_refresh_count
	var bars: Array = view.status_overlay._plates.map(func(plate): return plate["bar"])
	_check(bars.size() >= 6,"each unit has its bar (%d)" % bars.size())
	await _wait(20)
	_check(bars.all(func(bar): return not drawn.has(bar)),"nothing changes, no bar is drawn")
	# Without a window the camera does not know where anything is.
	if DisplayServer.get_name() != "headless":
		# The camera moves: the bars go with their units, and are not drawn either.
		var place: Vector2 = bars[0].position
		view._auto_fit = false
		view._look_at += Vector3(2.4,0,0)
		view._refresh_camera()
		await _wait(3)
		_check(bars[0].position.distance_to(place) > 5.0 and bars.all(func(bar): return not drawn.has(bar)),"the bars are carried")
		# One loses life: only its bar.
		drawn.clear()
		view.status_overlay._units[2]["hp"] = 1
		await _wait(3)
		_check(bars.filter(func(bar): return drawn.has(bar)) == [bars[2]],"only the bar that changes")
	# Orders: nobody draws what the player does not see.
	var orders := 0
	for unit in board.state["units"].duplicate(true):
		if orders == 3 or unit["faction"] != board.state["faction"]:
			continue
		drawn.clear()
		view.tap_battle_cell(unit["pos"])
		await _wait(3)
		var hints: Dictionary = view._ranges_node.get_meta("hints",{}) if is_instance_valid(view._ranges_node) else {}
		var free: Array = hints.get("moves",{}).keys() if hints.get("moves") is Dictionary else Array(hints.get("moves",[]))
		free = free.filter(func(cell): return cell != unit["pos"])
		if free.is_empty():
			continue
		view.tap_battle_cell(free[0])
		await _wait(3)
		view._confirm_3d_order()
		await _wait(20)
		_check(board.state["units"].any(func(one): return one["id"] == unit["id"] and one["pos"] == free[0]),"%s moves" % unit["id"])
		_check(drawn.get("unseen",0) == 0 and drawn.get("seen",0) > 0,"%d drawings that nobody sees" % drawn.get("unseen",0))
		orders += 1
	_check(orders == 3,"three orders")
	_check(main.unit_summary_refresh_count == written,"nor are the flat panels written")
	# When the flat board comes back it is all up to date.
	drawn.clear()
	main._show_flat_board(true)
	main.battle_3d_view.hide()
	await _wait(4)
	_check(not board.covered and drawn.has(board),"the flat board is drawn again")
	_check(main.unit_summary_refresh_count == written+1,"and its panels are written")
	main._show_flat_board(false)
	_check(board.covered,"and covered again")
	main.queue_free()
	await _wait(2)

func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	_fields(rng)
	_sight(rng)
	_ground(rng)
	_pieces()
	for i in Style.FACTIONS.size():
		_check(Style.emblem_texture(i) != null and Style.emblem_texture(i) == Style.emblem_texture(i),"one emblem for each nation")
	_check(Style.emblem_texture(-1) == null and Style.emblem_texture(99) == null,"and none for nobody")
	await _battle()
	print("%s light orders: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures else 0)