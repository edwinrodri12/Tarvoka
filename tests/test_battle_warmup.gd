extends SceneTree

# Nothing that a battle shows later on asks the driver of the graphics chip for
# a program that the loading screen has not made it write already
# (scripts/ui/BattleWarmup3D.gd): the tiles of an order, shots, hits, numbers,
# wrecks, camps, rain, snow, fog. What the units can do is in
# test_finished_units.gd.
# And the screen comes up for a battle whose units are all at hand but whose
# ground has never been drawn, once.
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const Main = preload("res://scenes/Main.tscn")
const AI = preload("res://scripts/core/BasicAI.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Warmup = preload("res://scripts/ui/BattleWarmup3D.gd")
const Shelf = preload("res://scripts/ui/UnitArtShelf.gd")
const SHIPS := ["patrol","corvette","frigate","destroyer","missile_boat","submarine","landing_ship","usv"]
var failures := 0
var checks := 0
var main: Control
var board: Control
var view: Control
var told := {}
var strange := {}
var seen := {}
var fallen := {}
var found := {}

func _initialize() -> void:
	_go.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("battle warm-up: "+label)

# One frame after another, looking at every piece that is drawn.
func _watch(what: String, going: Callable, most: int) -> void:
	for frame in most:
		if not going.call():
			return
		await process_frame
		if view == null or not view.visible:
			continue
		for rest in view.hit_feedback.get_children():
			if str(rest.name).begins_with("Restos_"):
				fallen[str(rest.name)] = true
		for part in view.preview.get_children():
			if not part is Node3D:
				continue
			for piece in Warmup.drawn(part):
				var key: Array = [piece.cast_shadow,piece is MultiMeshInstance3D]+Warmup.paints(piece)
				if not told.has(key):
					told[key] = Warmup.needs(piece).filter(func(need): return not Warmup._met.has(need))
					checks += 1
				if not told[key].is_empty():
					strange["%s, %s" % [piece.name,what]] = told[key]
				seen[str(piece.name)] = true

func _always() -> bool:
	return true

func _covered() -> bool:
	return is_instance_valid(main._battle_loading) and main._battle_loading.visible

# Every unit of the game, both sides close to each other.
func _army(size: Vector2i) -> Array:
	var terrain: Array = board.state["terrain"]
	var taken := {}
	for site in board.state["economy"]["sites"]:
		taken[Vector2i(site["pos"])] = true
	var middle := Vector2(size)/2.0
	var units := []
	var roles: Array = Roles.ORDER+Arsenal.ORDER
	for i in roles.size()*2:
		var role: String = roles[i%roles.size()]
		var best := Vector2i(-1,-1)
		for y in size.y:
			for x in size.x:
				var cell := Vector2i(x,y)
				if not taken.has(cell) and str(terrain[y][x]) in (["water"] if role in SHIPS else ["plain","road","forest"]) and (best.x < 0 or Vector2(cell).distance_to(middle) < Vector2(best).distance_to(middle)):
					best = cell
		if best.x >= 0:
			taken[best] = true
			units.append(Roles.make_unit("u%d" % i,(i/roles.size()+i)%2,best,role))
	return units

func _pos(state: Dictionary, id: String) -> Vector2i:
	for unit in state["units"]:
		if str(unit["id"]) == id:
			return unit["pos"]
	return Vector2i(-1,-1)

func _open(label: String, seed_number: int, biome: String, weather: String, fog: bool, screened: bool = true, crowded: bool = true) -> void:
	var size := Vector2i(24,18)
	board.new_game(Scenarios.WORLD_SCENARIO_ID,true,fog,false,true,true,true,0,seed_number,size,{"0":"alianza_norte","1":"pacto_escarlata"},weather,false,biome,true,true)
	if crowded:
		board.state["units"] = _army(size)
		# There is not always so much water.
		_check(board.state["units"].filter(func(unit): return unit["role"] not in SHIPS).size() == 56,label+": the whole army is there (%d)" % board.state["units"].size())
	if fog:
		board.state = Vision.update_exploration(board.state)
	board.ai_enabled = true
	main._schedule_default_battle_3d()
	await process_frame
	await process_frame
	var covered := _covered()
	for frame in 400:
		if main.battle_3d_view != null and main.battle_3d_view.visible and not _covered():
			break
		covered = covered or _covered()
		await process_frame
	view = main.battle_3d_view
	_check(view != null and view.visible and not _covered(),label+": the battle opens")
	_check(covered or not screened,label+": behind its screen the first time")
	_check(covered or not view.preview.find_children("MotasDePintura*","",true,false).is_empty(),label+": or with specks of what is still hidden")
	_check(Warmup.strange(view.preview) == 0,label+": the driver knows everything")
	for frame in 60:
		if view.preview.find_children("MotasDePintura*","",true,false).is_empty():
			break
		await create_timer(0.02).timeout
	_check(view.preview.find_children("MotasDePintura*","",true,false).is_empty(),label+": no speck is left")
	told.clear()

func _fight(label: String, orders: int, turns: int) -> void:
	await _watch(label+", at rest",_always,3)
	for n in orders:
		var order: Dictionary = AI.step(board.state)
		if not order.get("valid",false):
			break
		var what: String = str(order.get("action",""))
		var id: String = str(order.get("unit_id",order.get("attacker_id","")))
		if what not in ["move","attack"]:
			board.state = order["state"]
			await _watch("%s, %s" % [label,what],_always,3)
			continue
		var there := _pos(board.state,str(order["defender_id"])) if what == "attack" else _pos(order["state"],id)
		var name := "%s, %s of %s" % [label,what,board.state["units"].filter(func(unit): return str(unit["id"]) == id)[0]["role"]]
		view.tap_battle_cell(_pos(board.state,id))
		await _watch(name,_always,3)
		view.tap_battle_cell(there)
		await _watch(name,_always,3)
		view._confirm_3d_order()
		# The clock of the presentation moves 0.05 s at most in a frame.
		await _watch(name,_always,40)
		if board.state["winner"] != -1:
			return
	for turn in turns:
		view._end_turn_3d()
		await _watch(label+", turn of the rival",func(): return board._ai_running or board.telling() or view.last_look(),1500)
		if board.state["winner"] != -1:
			return

# The usual start sees a corner of the map: what is found later, a hill, a road,
# a wood, an air or a naval base, has been announced as well.
func _find(seed_number: int, biome: String) -> void:
	Warmup._met.clear()
	await _open(biome+" in the fog",seed_number,biome,"clear",true,false,false)
	var state: Dictionary = board.state.duplicate(true)
	var known: int = state["explored"]["0"].size()
	for y in 18:
		for x in 24:
			if Vector2i(x,y) not in state["explored"]["0"]:
				state["explored"]["0"].append(Vector2i(x,y))
	board.state = state
	view._refresh_from_board()
	await process_frame
	_check(known < 200 and Warmup.strange(view.preview) == 0,"%s: %d cells known, %d new paints in the rest" % [biome,known,Warmup.strange(view.preview)])
	for what in ["MacizosErosionadosContinuosV7","CaminosVisibles","BosqueInstanciado3D","EdificioFinal_*"]:
		found[what] = found.get(what,0)+view.preview.find_children(what,"",true,false).size()
	view.close_view()
	await process_frame

# A camp is knocked down and another one is put up.
func _camps() -> void:
	var before: Dictionary = board.state.duplicate(true)
	var free := []
	var taken: Array = board.state["economy"]["sites"].map(func(site): return Vector2i(site["pos"]))
	for y in 18:
		for x in 24:
			if str(board.state["terrain"][y][x]) == "plain" and Vector2i(x,y) not in taken:
				free.append(Vector2i(x,y))
	var at: Vector2i = free.filter(func(cell): return cell+Vector2i(1,0) in free)[0]
	var yard: Vector2i = free.filter(func(cell): return absi(cell.x-at.x)+absi(cell.y-at.y) > 4)[0]
	board.state["units"] = [Roles.make_unit("shot",0,at,"tank"),Roles.make_unit("spade",0,yard,"engineer"),Roles.make_unit("far",1,free.back(),"line")]
	board.state["camps"] = [{"kind":"suministros","pos":at+Vector2i(1,0),"owner":1,"hp":1,"max_hp":board.state["camp_rules"]["construction"]["suministros"]["hp"],"vision":0}]
	board.state["economy"]["credits"] = [9000,9000]
	await _watch("a camp",_always,4)
	view.tap_battle_cell(at)
	view.tap_battle_cell(at+Vector2i(1,0))
	view._request_camp_3d()
	view._confirm_3d_order()
	await _watch("a camp is knocked down",_always,40)
	_check(board.state["camps"].is_empty() and seen.has("Destello") and seen.has("Humo"),"the camp goes up in smoke")
	view.tap_battle_cell(yard)
	view._request_camp_3d()
	view._confirm_3d_order()
	await _watch("a camp is put up",_always,40)
	_check(board.state["camps"].size() == 1,"the engineer puts a camp up")
	board.state = before
	await _watch("the army again",_always,4)

func _go() -> void:
	root.size = Vector2i(1280,720)
	Mode.play_as_player()
	main = Main.instantiate()
	root.add_child(main)
	current_scene = main
	for i in 10:
		await process_frame
	board = main.board
	board.autosave_enabled = false
	main.home_menu.hide()
	main._default_high_quality_3d = true
	main._default_live_3d = true
	await _open("temperate",6,"temperate","clear",false)
	await _camps()
	# The first blow finishes each of them.
	for unit in board.state["units"]:
		if int(unit["faction"]) == 1:
			unit["hp"] = 1
	await _fight("temperate",14,1)
	_check(fallen.size() > 2,"wrecks have been seen (%d)" % fallen.size())
	view.close_view()
	await process_frame
	# Everything is at hand by now, but this ground has never been drawn.
	for role in Shelf.KINDS:
		Shelf.fetch(role)
	await _open("snow with fog",6,"winter","snow",true)
	await _fight("snow with fog",6,1)
	view.close_view()
	await process_frame
	await _open("rain",6,"tropical","rain",false,false)
	await _fight("rain",4,0)
	# The same one again needs no screen at all.
	view.close_view()
	await process_frame
	main._schedule_default_battle_3d()
	await process_frame
	await process_frame
	_check(view.visible and not _covered(),"the same battle again opens at once")
	view.close_view()
	await process_frame
	for map in [[601,"desert"],[733,"canyon"],[601,"coastal"],[733,"tropical"]]:
		await _find(map[0],map[1])
	for what in found:
		_check(found[what] > 0,what+" has been found in the fog")
	for name in ["CursorInspeccionSinOrden","Particulas"]:
		_check(seen.has(name),name+" has been seen")
	for what in strange:
		_check(false,"%s has a paint that nobody announced: %s" % [what,strange[what]])
	main.queue_free()
	await process_frame
	if failures == 0:
		print("PASS battle warm-up: %d checks, %d kinds" % [checks,Warmup._met.size()])
	quit(mini(failures,1))
