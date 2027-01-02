extends SceneTree
# Edwin (23-dic): highlights on mountains, shipyards only where ships are of
# use, always the complete army, buildings that can be left out and weather
# that changes at random.
const Setup = preload("res://scripts/ui/SkirmishSetup.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Layout = preload("res://scripts/core/ConquestLayout.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Ranges = preload("res://scripts/ui/BattleRanges3D.gd")
const Terrain3D = preload("res://scripts/ui/BattleTerrain3D.gd")
const W := Scenarios.WORLD_SCENARIO_ID
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",what)

func _run() -> void:
	_seas()
	_weather()
	_highlight()
	await _setup()
	print("%s complete match setup: %d checks" % ["PASS" if failures == 0 else "FAIL",checks])
	quit(0 if failures == 0 else 1)

func _map(rows: Array) -> Array:
	return rows.map(func(row): return Array(row.split("")).map(func(c): return {"~":"water",".":"plain","^":"mountain"}[c]))

func _seas() -> void:
	var pond := _map(["................","................","................","......~~~~......","......~~~~......","......~~~~......",
		"................","................","................","................","................","................"])
	_check(Layout.seas(pond).is_empty(),"a pond is not a sea")
	var ditch := _map(["..............~~","................","................","................","................","~~~~~~~~~~~~~~~~",
		"................","................","................","................","................","................"])
	_check(Layout.seas(ditch).is_empty(),"a ditch is not a sea")
	var coast := _map(["~~~~~~~~~~~~~~~~","~~~~~~~~~~~~~~~~","................","................","................","................",
		"................","................","................","................","................","................"])
	_check(Layout.seas(coast).size() == 1,"a coast is a sea")
	_check(Layout.deployment(pond)["sites"].all(func(site): return site["kind"] != "shipyard"),"no shipyard in a pond")
	_check(Layout.deployment(coast)["sites"].any(func(site): return site["kind"] == "shipyard"),"shipyard on the coast")
	var with := 0
	var none := 0
	for id in [3,1,4,2,5]:
		for biome in ["coastal","archipelago","winter","temperate","wetland"]:
			for seed in range(1,9):
				var map: Array = Scenarios.selected_terrain(W,Rules.SIZES[id],seed*311,biome)
				var seas: Array = Layout.seas(map)
				var yards: Array = Layout.deployment(map,[1,1],seed*311)["sites"].filter(func(site): return site["kind"] == "shipyard")
				with += int(not yards.is_empty())
				none += int(yards.is_empty())
				for yard in yards:
					var sea: Array = seas.filter(func(water): return water.has(yard["pos"]))
					_check(sea.size() == 1,"shipyard outside a sea")
					# Whoever holds one has an enemy shipyard within sailing reach.
					var half: int = Rules.SIZES[id].x/2
					_check(yards.any(func(other): return sea[0].has(other["pos"]) and (other["pos"].x < half) != (yard["pos"].x < half)),"nobody to sail to %s %s %d" % [Rules.SIZES[id],biome,seed*311])
	_check(with > 20 and none > 20,"both kinds of map %d %d" % [with,none])

func _weather() -> void:
	var a: Dictionary = Weather.random_cycle(77,"clear","temperate")
	_check(Weather.valid_cycle(a) and a == Weather.random_cycle(77,"clear","temperate"),"same dice, same weather")
	_check(Weather.valid_cycle({"remaining":4}) and not Weather.valid_cycle({"remaining":5}) and not Weather.valid_cycle({"remaining":4,"next":"snow"}),"old matches keep their sequence")
	for bad in [{"next":"hail"},{"roll":0},{"remaining":11},{"roll":Weather.ROLLS}]:
		_check(not Weather.valid_cycle(a.merged(bad,true)),"forged %s" % bad)
	var sequences := {}
	for biome in ["temperate","winter","desert","tropical"]:
		for seed in range(1,40):
			var state := {"weather":"clear","visual_biome":biome,"weather_cycle":Weather.random_cycle(seed*991,"clear",biome)}
			var story := ""
			for turn in range(80):
				var told: Dictionary = Weather.forecast(state)
				var next: Dictionary = Weather.advance_after_turn(state)
				if told["remaining"] == 1:
					_check(next["weather"] == told["next"] and next["weather"] != state["weather"],"forecast kept")
					_check(Weather.sky(biome)[Weather.TYPES.find(next["weather"])] > 0,"%s in %s" % [next["weather"],biome])
					story += next["weather"][0]+str(turn)
				_check(Weather.valid_cycle(next["weather_cycle"]),"valid")
				state = next
			sequences[biome+story] = true
	_check(sequences.size() > 100,"really different %d" % sequences.size())

func _highlight() -> void:
	var rows := []
	for y in range(12):
		rows.append("................")
	rows[4] = "....^^^........."
	rows[5] = "....^^.........."
	var terrain := _map(rows)
	var parent := Node3D.new()
	root.add_child(parent)
	for hq in [false,true]:
		var scene := Node3D.new()
		parent.add_child(scene)
		var state := {"units":[],"terrain":terrain,"faction":0,"winner":-1}
		var cells := {}
		for y in range(12):
			for x in range(16):
				cells[Vector2i(x,y)] = {"cell":Vector2i(x,y),"kind":terrain[y][x],"visible":true,"seen":true,"details":true}
		Terrain3D._make_mountain_ridges(scene,cells,"temperate",hq)
		for cell in [Vector2i(4,4),Vector2i(5,4),Vector2i(5,5)]:
			var top := -INF
			var rock := -INF
			var relief: Dictionary = scene.get_meta(Ranges.Mountains.RELIEF)[cell]
			var tiles: PackedVector3Array = Ranges.tile_surface(cells,cell,relief)
			for point in tiles:
				top = maxf(top,point.y)
			for points in relief["points"]:
				for point in points:
					rock = maxf(rock,point.y)
			_check(rock > 1.2 and top > rock,"covered by the rock %s %f %f" % [cell,top,rock])
			# Nowhere under the ground drawn at the same place.
			var at: Vector3 = Terrain3D.world_at(cell)
			_check(Array(tiles).all(func(point): return point.y > Terrain3D.height_at(cells,cell,point.x-at.x,point.z-at.z)),"under the ground %s" % cell)
		_check(Ranges.tile_surface(cells,Vector2i(12,9)).size() == 12,"open ground keeps its four triangles")
	parent.queue_free()

func _setup() -> void:
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	main.home_menu.hide()
	main._prepare_skirmish()
	var setup: Control = main.skirmish_setup
	var first: Dictionary = setup.options()
	_check(first["roster"] == 2 and first["economy"] == 1 and first["weather_cycle"] == 1 and first["scenario"] == W and not first.has("without"),"what a new match brings %s" % [first])
	for i in range(setup.roster_picker.item_count):
		_check(setup.roster_picker.get_item_id(i) in [2,Conquest.ROSTER_ID],"only complete armies")
	_check(not main.roster_picker.visible,"no old armies in more options")
	# Old or smaller matches never come back into the choices.
	setup.load_choices({"roster":0,"economy":0})
	_check(setup.options()["roster"] == 2 and setup.options()["economy"] == 1,"old army")
	for army in [2,Conquest.ROSTER_ID]:
		for without in [["shipyard"],["airbase","shipyard"],Layout.OPTIONAL]:
			setup.apply_defaults()
			setup.select_army(army)
			setup.biome_picker.select(8)
			for kind in without:
				setup.building_toggles[kind].button_pressed = false
			setup._changed(true)
			_check(setup.options()["without"] == without and setup.summary.text.contains("Sin "),"choice %s" % [without])
			main._start_skirmish_setup(setup.options())
			main.new_game_dialog.hide()
			main._confirm_new_game()
			var state: Dictionary = board.state
			var kinds := {}
			for site in state["economy"]["sites"]:
				kinds[site["kind"]] = true
			_check(without.all(func(kind): return not kinds.has(kind)) and kinds.has("factory") and kinds.has("city"),"%d without %s has %s" % [army,without,kinds.keys()])
			_check(state["units"].all(func(unit): return Economy.producer_for(unit["role"],true) not in without),"units without base")
			_check(Weather.forecast(state)["dynamic"] and state["weather_cycle"].has("roll"),"weather changes")
			_check(Economy.valid(state["economy"],state["terrain"]) and Codec.decode(Codec.encode(state)) == state,"saved")
			var both: Array = [0,0]
			for site in state["economy"]["sites"]:
				if site["owner"] >= 0:
					both[site["owner"]] += 1
			_check(both[0] == both[1],"even start")
			board.new_game(0)
	# Off means off, and stays off for the next match.
	setup.apply_defaults()
	setup.weather_cycle_picker.select(0)
	setup.building_toggles["airbase"].button_pressed = false
	main._start_skirmish_setup(setup.options())
	main.new_game_dialog.hide()
	main._confirm_new_game()
	_check(not Weather.forecast(board.state)["dynamic"],"fixed weather")
	main._prepare_skirmish()
	_check(setup.options()["weather_cycle"] == 0 and setup.options()["without"] == ["airbase"],"remembered")
	# The computer plays on without those bases.
	for format in ["","2v2"]:
		board.ai_enabled = true
		board.new_game(W,true,true,false,true,true,format.is_empty(),0,42,Vector2i(24,18),{},"clear",true,"coastal",not format.is_empty(),false,false,5,format,[],Layout.OPTIONAL,7)
		_check(not board.state["economy"].is_empty() and board.state["economy"]["sites"].all(func(site): return site["kind"] in ["city","factory"]),"bare map "+format)
		for turn in range(3):
			board.state = Session.end_turn(board.state)["state"]
		_check(Codec.decode(Codec.encode(board.state)) == board.state,"goes on "+format)
	# Two seas: a shipyard per side on each, and the match can be saved.
	board.new_game(W,true,true,false,true,true,true,0,693,Vector2i(24,18),{},"clear",true,"coastal")
	_check(board.state["economy"]["sites"].filter(func(site): return site["kind"] == "shipyard").size() == 4,"two seas")
	_check(Codec.decode(Codec.encode(board.state)) == board.state,"two seas saved")
	main.queue_free()
	await process_frame
