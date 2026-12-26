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
	_check(plants >= [4,4,10][SIZES.find(dims)],"%d neutral bases in %s" % [plants,name])
	_check(columns.size() >= [5,7,12][SIZES.find(dims)],"cities in only %d columns of %s" % [columns.size(),name])
	_grouped(start["economy"]["sites"],start["units"],terrain,name)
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

# Every side starts with ONE city: its buildings together around the capital,
# the army on its street, and all neutral towns outside.
func _grouped(sites: Array, units: Array, terrain: Array, name: String) -> void:
	for side in [0,1]:
		var own: Array = sites.filter(func(site): return site["owner"] == side and site["kind"] != "shipyard")
		var homes: Array = own.filter(func(site): return site["kind"] == "city")
		if homes.is_empty():
			_check(false,"no capital "+name)
			continue
		var capital: Vector2i = homes[0]["pos"]
		for site in own:
			var away: Vector2i = (site["pos"]-capital).abs()
			_check(away.x+away.y <= 7,"%s of side %d is %s from its capital in %s" % [site["kind"],side,away,name])
		if terrain[0].size() > 10:
			_check(own.any(func(site): return site["kind"] == "factory") and own.any(func(site): return site["kind"] == "armor_plant"),"home without production "+name)
		for unit in units:
			if unit["faction"] == side:
				_check((unit["pos"]-capital).length_squared() <= 64,"army away from home "+name)

# The standard skirmish keeps every installation it always had, gathered.
func _standard(board: Control, scenario: int, seed: int, dims: Vector2i, biome: String) -> void:
	board.new_game(scenario,true,true,false,true,true,true,0,seed,dims,{},"clear",false,biome)
	var state: Dictionary = board.state
	var name := "standard %d %s %d %s" % [scenario,dims,seed,biome]
	var count := func(list: Array) -> Dictionary:
		var result: Dictionary = {}
		for site in list:
			var label := "%s %d" % [site["kind"],site["owner"]]
			result[label] = int(result.get(label,0))+1
		return result
	var before: Array = Economy.create(state["terrain"],true)["sites"]
	var after: Array = state["economy"]["sites"]
	if scenario == Scenarios.GEOGRAPHIC_SCENARIO_ID:
		# Drawn maps: shipyards only on water worth sailing (Edwin, 23-dic).
		var seas: Array = Conquest.Layout.seas(state["terrain"])
		for site in after:
			_check(site["kind"] != "shipyard" or seas.any(func(sea): return sea.has(site["pos"])),"shipyard in a pond "+name)
		before = before.filter(func(site): return site["kind"] != "shipyard")
		after = after.filter(func(site): return site["kind"] != "shipyard")
	_check(count.call(after) == count.call(before),"installations changed "+name)
	_check(Economy.valid(state["economy"],state["terrain"]) and Codec.decode(Codec.encode(state)) == state,"save "+name)
	var cells: Dictionary = {}
	for unit in state["units"]:
		_check(not cells.has(unit["pos"]) and Economy.site_at(state["economy"],unit["pos"]).is_empty(),"unit misplaced "+name)
		cells[unit["pos"]] = true
	for site in state["economy"]["sites"]:
		_check(not cells.has(site["pos"]),"site misplaced "+name)
		cells[site["pos"]] = true
	if dims == Vector2i(10,8):
		_check(after == before,"compact skirmish moved "+name)
	else:
		_grouped(state["economy"]["sites"],state["units"],state["terrain"],name)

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
	_check(Economy.income_for(state["economy"],0) == 240 and state["economy"]["credits"] == [600,600],"opening money")
	_check(Codec.decode(Codec.encode(state)) == state,"board save")
	for dims in SIZES:
		for scenario in range(4):
			_standard(board,scenario,0,dims,"temperate")
		for biome in Scenarios.GEOGRAPHY_BIOMES:
			_standard(board,Scenarios.GEOGRAPHIC_SCENARIO_ID,42,dims,biome)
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
		print("PASS conquest towns: %d maps, home cities together, mirrored, reachable, more cities on bigger maps, saves" % maps)
	quit(0 if failures == 0 else 1)