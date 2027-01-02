extends SceneTree

# Edwin (23-dic): map sizes that suit how many fight, alliances of any size
# and a generator where really everything is random.
const World = preload("res://scripts/core/RandomWorld.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Setup = preload("res://scripts/ui/SkirmishSetup.gd")
const MapCode = preload("res://scripts/ui/SkirmishMapCode.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")

const W := 6 # Scenarios.WORLD_SCENARIO_ID

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)

func _land(id: int, seed: int, biome: String) -> Array:
	return Scenarios.selected_terrain(W,Rules.SIZES[id],seed,biome)

func _count(land: Array, kind: String) -> int:
	return land.reduce(func(sum,row): return sum+row.count(kind),0)

# Squares of four road cells.
func _squares(land: Array) -> int:
	var found := 0
	for y in range(1,land.size()):
		for x in range(1,land[y].size()):
			found += int(land[y][x] == "road" and land[y-1][x] == "road" and land[y][x-1] == "road" and land[y-1][x-1] == "road")
	return found

# Networks of road that do not touch each other.
func _pieces(land: Array) -> int:
	var dims: Vector2i = Rules.map_size(land)
	var seen: Dictionary = {}
	var found := 0
	for y in range(dims.y):
		for x in range(dims.x):
			if land[y][x] == "road" and not seen.has(Vector2i(x,y)):
				found += 1
				World._piece(land,Vector2i(x,y),dims,seen)
	return found

func _worlds() -> void:
	var turned := 0
	var mirrored := 0
	for id in range(Rules.SIZES.size()):
		var dims: Vector2i = Rules.SIZES[id]
		for biome in Biomes.CHOICES:
			var seen: Array = []
			for seed in [7,4242]:
				var what := "%s %s %d" % [dims,biome,seed]
				var land: Array = _land(id,seed,biome)
				_check(Rules.valid_terrain(land) and Rules.map_size(land) == dims,"shape "+what)
				_check(not seen.has(land),"same map twice "+what)
				seen.append(land)
				# Fair: the other half is the same, seen in a mirror or turned.
				var mirror := true
				var turn := true
				for y in range(dims.y):
					for x in range(dims.x):
						mirror = mirror and land[y][x] == land[y][dims.x-1-x]
						turn = turn and land[y][x] == land[dims.y-1-y][dims.x-1-x]
				_check(mirror or turn,"halves differ "+what)
				turned += int(turn and not mirror)
				mirrored += int(mirror)
				var start: Dictionary = Conquest.deploy(W,land,Conquest.town_seed(W,seed))
				_check(not start["economy"].is_empty() and not start["units"].is_empty(),"no duel "+what)
				if start["units"].is_empty():
					continue
				var reach: Dictionary = Scenarios._geo_reachable_land(land,start["units"][0]["pos"])
				_check(start["units"].all(func(unit): return reach.has(unit["pos"])),"armies cannot meet "+what)
				for site in start["economy"]["sites"]:
					_check(site["kind"] == "shipyard" or reach.has(site["pos"]),"out of reach %s %s" % [site,what])
			# The generator keeps the last map: ask again after another one.
			_check(_land(id,7,biome) == seen[0],"not repeatable %s %s" % [dims,biome])
	_check(turned > 10 and mirrored > 10,"one symmetry only: %d turned, %d mirrored" % [turned,mirrored])

# No road is wider than a cell, and since the fourth edition none leads nowhere.
# A battle saved on an earlier edition still finds the map it was played on.
func _roads() -> void:
	var before := PackedStringArray()
	var third := PackedStringArray()
	var wide := [0,0,0]
	var broken := 0
	var right := 0
	var kept := 0
	for id in range(Rules.SIZES.size()):
		var dims: Vector2i = Rules.SIZES[id]
		for biome in Biomes.CHOICES:
			for seed in [977,9770]:
				var old: Array = Scenarios.geographic_terrain(seed,dims,biome,2)
				var new: Array = Scenarios.geographic_terrain(seed,dims,biome,3)
				var now: Array = _land(id,seed,biome)
				before.append(str(old).md5_text())
				third.append(str(new).md5_text())
				var what := "%s %s %d" % [dims,biome,seed]
				_check(_pieces(now) <= 1,"a road that leads nowhere "+what)
				if _pieces(new) > 1:
					broken += 1
				elif _squares(new) <= 2:
					kept += int(now == new)
					right += 1
				_check(biome == "urban" or _squares(now) <= 6,"wide roads %d %s" % [_squares(now),what])
				var same := true
				for y in range(dims.y):
					for x in range(dims.x):
						same = same and (new[y][x] == old[y][x] or old[y][x] == "road" or new[y][x] == "water")
						if x > 0 and y > 0:
							for n in 3:
								var map: Array = [old,new,now][n]
								wide[n] += int(map[y][x] == "road" and map[y-1][x] == "road" and map[y][x-1] == "road" and map[y-1][x-1] == "road")
				_check(same,"something else than the roads changed %s %s %d" % [dims,biome,seed])
	_check("".join(before).md5_text() == "966caaa95043faa7f4e86d51b446a34e","the maps of the saved battles changed: "+"".join(before).md5_text())
	_check("".join(third).md5_text() == "a94643f0b670996c02ee1eec3369866e","the maps of the third edition changed: "+"".join(third).md5_text())
	_check(right > 20 and kept*10 >= right*9,"maps that were right changed: %d of %d" % [right-kept,right])
	_check(broken > 10,"no example of a broken road: %d" % broken)
	_check(wide[1]*8 < wide[0] and wide[2]*8 < wide[0],"roads still wide: %s" % [wide])
	var board := Board.new()
	root.add_child(board)
	board.autosave_enabled = false
	board.new_game(W,true,false,false,true,true,true,0,977,Vector2i(16,12),{},"clear",false,"temperate",true,true)
	for edition in [2,3,4]:
		var state: Dictionary = board.state.duplicate(true)
		state[Scenarios.GEOGRAPHY_FIELD] = edition
		state["terrain"] = Scenarios.geographic_terrain(977,Vector2i(16,12),"temperate",edition)
		var back: Dictionary = Codec.decode(Codec.encode(state))
		_check(not back.is_empty() and back["terrain"] == state["terrain"] and Scenarios.scenario_for_state(back) == W,"saved battle of edition %d lost" % edition)
	board.queue_free()

# A match by points on a drawn map always has its buildings and its relays, even
# where the usual cell of one of them is under water (26-dic), and both sides
# have the same.
func _points() -> void:
	var known := [[3,"coastal",79584],[4,"desert",372718],[4,"archipelago",40120],[2,"winter",301185],[2,"winter",309104],
		[2,"winter",412051],[2,"coastal",396213],[2,"desert",412051],[5,"winter",24413],[5,"winter",119441],[5,"coastal",174874]]
	var moved := 0
	for id in range(Rules.SIZES.size()):
		for biome in Biomes.CHOICES:
			known.append([id,biome,31+id*977])
	for row in known:
		var dims: Vector2i = Rules.SIZES[row[0]]
		var what := "%s %s %d" % [dims,row[1],row[2]]
		var land: Array = _land(row[0],row[2],row[1])
		var drowned: bool = not Session.start([],land,0,false,true,true,true).has_all(["economy","control"])
		moved += int(drowned)
		_check(drowned or row[1] != "winter" or row[2] != 301185,"the example is no longer one: "+what)
		var board: Control = Board.new()
		board.autosave_enabled = false
		root.add_child(board)
		board.new_game(W,true,false,true,true,true,true,0,row[2],dims,{},"clear",false,row[1],false,true)
		var state: Dictionary = board.state
		_check(state["terrain"] == land,"another map "+what)
		_check(state.has_all(["economy","control"]),"something missing "+what)
		if state.has_all(["economy","control"]):
			var upside: bool = Conquest.Layout.turned(land)
			var sites: Array = state["economy"]["sites"].map(func(site): return site["pos"])
			var relays: Array = state["control"]["nodes"].map(func(node): return node["pos"])
			_check(relays.size() == 4 and relays.all(func(cell): return cell not in sites and Conquest.Layout._across(cell,dims,upside) in relays),"relays %s %s" % [relays,what])
			_check(state["economy"]["sites"].filter(func(site): return site["kind"] == "city").size() == 4,"cities "+what)
			for site in state["economy"]["sites"]:
				if site["owner"] == -1:
					_check(Conquest.Layout._across(site["pos"],dims,upside) in sites,"unfair city %s %s" % [site,what])
			_check(Codec.decode(Codec.encode(state)) == state,"not saved "+what)
		board.free()
	_check(moved > 5,"no map left a post in the water: %d" % moved)
	# Conquest with relays: these never share the cell of a building or a unit.
	var shared := 0
	for scenario in range(7):
		for id in range(Rules.SIZES.size()):
			for biome in (["temperate"] if scenario < 4 else ["canyon","wetland","urban"]):
				var dims: Vector2i = Rules.SIZES[id]
				var seed: int = 55434+id
				var what := "conquest %d %s %s" % [scenario,dims,biome]
				var board: Control = Board.new()
				board.autosave_enabled = false
				root.add_child(board)
				board.new_game(scenario,true,false,true,true,true,true,0,seed,dims,{},"clear",false,biome,true,true)
				var state: Dictionary = board.state
				var land: Array = state["terrain"]
				var upside: bool = Conquest.Layout.turned(land)
				var busy: Array = (state["economy"]["sites"]+state["units"]).map(func(piece): return piece["pos"])
				var relays: Array = state.get("control",{}).get("nodes",[]).map(func(node): return node["pos"])
				_check(relays.size() == 4 and relays.all(func(cell): return cell not in busy and Conquest.Layout._across(cell,dims,upside) in relays),"relays %s %s" % [relays,what])
				for usual in Session.Relays.create(Scenarios.terrain(0,dims),5,true).get("nodes",[]):
					shared += int(usual["pos"] in busy)
				board.free()
	_check(shared > 20,"no building on a usual cell of the relays: %d" % shared)

func _formats() -> void:
	for format in Commands.FORMATS:
		for id in range(Rules.SIZES.size()):
			var dims: Vector2i = Rules.SIZES[id]
			if not Conquest.available_format(format,dims):
				continue
			var biome: String = Biomes.CHOICES[(id*5+format.hash()%7)%Biomes.CHOICES.size()]
			var seed: int = 100+id
			var land: Array = _land(id,seed,biome)
			var start: Dictionary = Conquest.deploy_format(format,land,false,Conquest.town_seed(W,seed))
			_check(not start["economy"].is_empty(),"%s has no room in %s %s" % [format,dims,biome])
			if start["economy"].is_empty():
				continue
			var spots: Array = start["economy"]["sites"].map(func(site): return site["pos"])
			_check(spots.all(func(spot): return spots.count(spot) == 1),"buildings together %s %s" % [format,dims])
		_check(Conquest.available_format(format,Rules.SIZES[Conquest.best_size(format)]),"best size of "+format)

func _battles() -> void:
	# Every size with the standard army and with Conquest, saved exactly.
	for id in range(Rules.SIZES.size()):
		var dims: Vector2i = Rules.SIZES[id]
		for roster in [0,2,Conquest.ROSTER_ID]:
			for scenario in [0,Scenarios.GEOGRAPHIC_SCENARIO_ID,W]:
				var board: Control = Board.new()
				board.autosave_enabled = false
				root.add_child(board)
				var conquest: bool = roster == Conquest.ROSTER_ID
				var format: String = "4v4" if conquest and id == 5 else ""
				board.new_game(scenario,true,true,format.is_empty(),roster > 0,true,roster > 0,0,77,dims,{},"clear",false,"coastal",conquest,false,false,Session.Relays.DEFAULT_TARGET,format)
				var what := "%s roster %d scenario %d" % [dims,roster,scenario]
				_check(Rules.map_size(board.state["terrain"]) == dims and not board.state["units"].is_empty(),"not started "+what)
				var text: String = Codec.encode(board.state)
				_check(not text.is_empty() and Codec.decode(text) == board.state,"not saved "+what)
				if scenario == W:
					_check(Scenarios.scenario_for_state(board.state) == W,"forgets how it was made "+what)
				board.free()

func _screen() -> void:
	var setup: Control = Setup.new()
	root.add_child(setup)
	await process_frame
	setup.apply_defaults()
	setup.select_army(Conquest.ROSTER_ID)
	setup._changed(true)
	var sizes: Dictionary = {}
	var biomes: Dictionary = {}
	var skies: Dictionary = {}
	for i in range(60):
		setup.generate_button.pressed.emit()
		var roll: Dictionary = setup.options()
		sizes[roll["size"]] = true
		biomes[roll["biome"]] = true
		skies[setup.weather_picker.selected] = true
		_check(roll["scenario"] == W and not setup.start_button.disabled,"roll %s" % [roll])
		var again: Dictionary = MapCode.decode(MapCode.encode(W,roll["size"],roll["biome"],roll["seed"]))
		_check(again.get("seed") == roll["seed"],"code of a roll")
	_check(sizes.size() == 6 and biomes.size() >= 7 and skies.size() == 3,"not random: sizes %s biomes %s skies %s" % [sizes.keys(),biomes.keys(),skies.keys()])
	# Whatever the player picks by hand stays; the rest keeps changing.
	setup._select_size(4)
	setup.size_picker.item_selected.emit(setup.size_picker.selected)
	setup.biome_picker.select(3)
	setup.biome_picker.item_selected.emit(3)
	_check(setup.size_lock.button_pressed and setup.biome_lock.button_pressed and not setup.weather_lock.button_pressed,"locks")
	var seeds: Dictionary = {}
	for i in range(12):
		setup.generate_button.pressed.emit()
		_check(setup.options()["size"] == 4 and setup.options()["biome"] == 3,"lock ignored")
		seeds[setup.options()["seed"]] = true
	_check(seeds.size() == 12,"same map again")
	# Alliances only get maps where everybody has room.
	setup.size_lock.button_pressed = false
	setup.select_format("3v3")
	setup._changed(true)
	for i in range(20):
		setup.generate_button.pressed.emit()
		_check(setup.options().get("format") == "3v3" and Conquest.available_format("3v3",Rules.SIZES[setup.options()["size"]]),"3v3 roll %s" % [setup.options()])
	setup.queue_free()

func _run() -> void:
	_worlds()
	_roads()
	_points()
	_formats()
	_battles()
	await _screen()
	if failures == 0:
		print("PASS random worlds: fair and joined maps in every size and biome, all formats fit, saved exactly, matches by points complete, everything rolls unless kept")
	quit(0 if failures == 0 else 1)