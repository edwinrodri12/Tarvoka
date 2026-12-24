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
	setup.apply_preset(0)
	setup.roster_picker.select(Conquest.ROSTER_ID)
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
	_formats()
	_battles()
	await _screen()
	if failures == 0:
		print("PASS random worlds: fair and joined maps in every size and biome, all formats fit, saved exactly, everything rolls unless kept")
	quit(0 if failures == 0 else 1)