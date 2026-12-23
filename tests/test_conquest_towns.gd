extends SceneTree

# Edwin (23-dic): buildings spread over the map like towns, more cities and
# production bases on bigger maps, on every kind of map.
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Terrain3D = preload("res://scripts/ui/BattleTerrain3D.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const SIZES := [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]
var failures := 0
var maps := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		if failures < 12:
			push_error("TOWNS: "+what)

func _map(scenario: int, dims: Vector2i, seed: int, biome: String) -> void:
	maps += 1
	var name := "%d %s %d %s" % [scenario,dims,seed,biome]
	var terrain: Array = Scenarios.selected_terrain(scenario,dims,seed,biome)
	var start: Dictionary = Conquest.deploy(scenario,terrain)
	_check(Conquest.available(scenario,dims) and not start["economy"].is_empty(),"no layout "+name)
	if start["economy"].is_empty():
		return
	_check(start == Conquest.deploy(scenario,terrain),"not repeatable "+name)
	var sites: Dictionary = {}
	var cities := 0
	var plants := 0
	var columns: Dictionary = {}
	for site in start["economy"]["sites"]:
		_check(not sites.has(site["pos"]),"two sites in one cell "+name)
		sites[site["pos"]] = site
		if site["kind"] == "city":
			cities += 1
			columns[site["pos"].x] = true
		elif site["owner"] == -1:
			plants += 1
	_check(cities == Conquest.city_count(scenario,dims),"%d cities in %s" % [cities,name])
	_check(plants >= [4,8,14][SIZES.find(dims)],"%d neutral bases in %s" % [plants,name])
	_check(columns.size() >= [6,8,14][SIZES.find(dims)],"cities in only %d columns of %s" % [columns.size(),name])
	# Mirrored, and every site can be walked to (a shipyard, from its shore).
	var home := Vector2i(-1,-1)
	for unit in start["units"]:
		if unit["faction"] == 0:
			home = unit["pos"]
	var land: Dictionary = Scenarios._geo_reachable_land(terrain,home)
	for cell in sites:
		var twin: Dictionary = sites.get(Vector2i(dims.x-1-cell.x,cell.y),{})
		_check(not twin.is_empty() and twin["kind"] == sites[cell]["kind"] and (sites[cell]["owner"] == -1) == (twin["owner"] == -1),"not mirrored "+name)
		if sites[cell]["kind"] == "shipyard":
			_check(Rules.DIRECTIONS.any(func(d): return land.has(cell+d)),"shipyard without shore "+name)
		else:
			_check(land.has(cell),"unreachable site %s in %s" % [cell,name])
	var units: Array = start["units"]
	_check(units.size() == 2*Conquest.infantry_count(scenario,dims),"%d units in %s" % [units.size(),name])
	var state: Dictionary = Session.start(units,terrain,0,false,false,true,true,true)
	state["economy"] = start["economy"]
	_check(Codec.decode(Codec.encode(state)) == state,"save "+name)
	_check(Session.end_turn(state)["valid"],"turn "+name)

func _run() -> void:
	for dims in SIZES:
		for scenario in range(4):
			_map(scenario,dims,0,"temperate")
		for seed in [1,42,777,31337]:
			_map(Scenarios.RANDOM_SCENARIO_ID,dims,seed,"temperate")
		for biome in Scenarios.GEOGRAPHY_BIOMES:
			for seed in [7,5000]:
				_map(Scenarios.GEOGRAPHIC_SCENARIO_ID,dims,seed,biome)
	# The balanced 10x8 opening is untouched; bigger maps always have more.
	_check(Conquest.deploy(0,Scenarios.terrain(0))["economy"] == Conquest.economy(Scenarios.terrain(0)),"compact opening changed")
	_check(Conquest.city_count(0,SIZES[0]) == 12 and Conquest.city_count(0,SIZES[1]) == 28 and Conquest.city_count(0,SIZES[2]) == 52,"city counts")
	# Real start through the board, with fog, on a generated map.
	var board = Board.new()
	root.add_child(board)
	await process_frame
	board.ai_enabled = false
	board.new_game(Scenarios.GEOGRAPHIC_SCENARIO_ID,true,true,false,true,true,false,0,42,Vector2i(24,18),{},"clear",false,"coastal",true)
	var state: Dictionary = board.state
	_check(state["units"].size() == 6 and state["economy"].get(Economy.PROFILE_FIELD) == Economy.TOWNS_PROFILE,"board start")
	_check(Economy.income_for(state["economy"],0) == 160 and state["economy"]["credits"] == [600,600],"opening money")
	_check(Codec.decode(Codec.encode(state)) == state,"board save")
	# An older identifier cannot smuggle in more sites than it allows.
	var forged: Dictionary = state["economy"].duplicate(true)
	forged[Economy.PROFILE_FIELD] = Economy.DISTRICT_PROFILE
	_check(not Economy.valid(forged,state["terrain"]),"district limit")
	# Trees leave the tile of every building the viewer has seen, and only
	# those: a clearing under fog would give an unexplored site away.
	var scene: Node3D = Terrain3D.build(state,"",0)
	var public: Dictionary = scene.get_meta("public_cells")
	var cleared := 0
	for site in state["economy"]["sites"]:
		var tile: Dictionary = public[site["pos"]]
		_check(tile.has("building") == bool(tile.get("seen",false)),"clearing at %s" % site["pos"])
		cleared += int(tile.has("building"))
	_check(cleared > 0 and cleared < state["economy"]["sites"].size(),"cleared %d" % cleared)
	scene.free()
	board.queue_free()
	await process_frame
	if failures == 0:
		print("PASS conquest towns: %d maps, mirrored, reachable, more cities on bigger maps, saves" % maps)
	quit(0 if failures == 0 else 1)