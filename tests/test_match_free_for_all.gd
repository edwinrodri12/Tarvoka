extends SceneTree

# Everybody against everybody (Edwin, 23-dic): four commands, no allies.
const AI = preload("res://scripts/core/BasicAI.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Setup = preload("res://scripts/ui/SkirmishSetup.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Readout = preload("res://scripts/ui/BattleTurnReadout.gd")
const MEDIUM := Vector2i(24,18)
const LARGE := Vector2i(40,30)
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		if failures < 20:
			push_error("FFA: "+what)

static func start(scenario: int = 0, dims: Vector2i = MEDIUM, seed: int = 0, biome: String = "temperate", fog: bool = false, all_human: bool = false) -> Dictionary:
	var terrain: Array = Scenarios.selected_terrain(scenario,dims,seed,biome)
	var opening: Dictionary = Conquest.deploy_format("ffa",terrain,all_human)
	if opening["units"].is_empty():
		return {}
	var state: Dictionary = Session.start(opening["units"],terrain,0,fog,false,true,true,true)
	Session.adopt_economy(state,opening["economy"])
	return state

func _saved(state: Dictionary, what: String) -> void:
	_check(Codec.decode(Codec.encode(state)) == state,"save "+what)

static func _purses(state: Dictionary) -> Array:
	return range(4).map(func(i): return Commands.credits(state["economy"],i))

static func _alive(state: Dictionary) -> Array:
	return range(4).filter(func(i): return Commands.fighting(state["units"],i))

# The person sees one side of their own and everybody else opposite.
func _dealt_for(state: Dictionary, command: int, what: String) -> void:
	for thing in state["units"]+state["economy"]["sites"]:
		var side: int = thing.get("faction",thing.get("owner",-1))
		if side >= 0:
			_check((Commands.of(thing) == command) == (side == Commands.side_of(state["economy"],command)),"sides of %s" % what)

func _maps() -> void:
	_check(not Conquest.available_format("ffa",Vector2i(10,8)),"no room on the small map")
	for dims in [MEDIUM,LARGE]:
		for scenario in range(4):
			var state: Dictionary = start(scenario,dims)
			_check(not state.is_empty(),"layout %d %s" % [scenario,dims])
			_saved(state,"start")
			_dealt_for(state,0,"start")
			_check(_purses(state).all(func(purse): return purse == _purses(state)[0]),"same money")
		for biome in Scenarios.GEOGRAPHY_BIOMES:
			_check(not start(Scenarios.GEOGRAPHIC_SCENARIO_ID,dims,7,biome).is_empty(),"layout "+biome)
	_check(Commands.format_of(start()["economy"]) == "ffa","format name")

func _place(state: Dictionary, command: int, cell: Vector2i, index: int = 0) -> Dictionary:
	var own: Array = state["units"].filter(func(unit): return Commands.of(unit) == command)
	own[index]["pos"] = cell
	return own[index]

# Every pair fights: the computer shoots its neighbour, not only the person.
func _rivals() -> void:
	var state: Dictionary = start()
	state = Session.end_turn(state)["state"]
	_check(Commands.active(state["economy"]) == 1 and state["faction"] == 1,"command 1 on duty")
	_dealt_for(state,0,"turn of 1")
	state.erase("opening")
	var shooter: Dictionary = _place(state,1,Vector2i(12,8))
	var target: Dictionary = _place(state,3,Vector2i(12,9))
	var own_view: Dictionary = Commands.look(state,1)
	var hit: Dictionary = Session.attack(own_view,shooter["id"],target["id"])
	_check(hit["valid"] and hit["damage"] > 0,"1 may shoot 3")
	_check(not Session.attack(state,shooter["id"],target["id"])["valid"],"the board of the person gives no orders to 1")
	var before: Dictionary = state.duplicate(true)
	var fought := false
	var now: Dictionary = state
	for i in 60:
		var result: Dictionary = AI.step(now)
		if not result["valid"]:
			break
		now = result["state"]
		_dealt_for(now,0,"after an order")
		if result["action"] == "attack":
			for unit in now["units"]:
				if unit["id"] == result["defender_id"] and Commands.of(unit) == 3:
					fought = true
	_check(fought,"the computer attacks another computer")
	_check(state == before,"input untouched")
	_saved(now,"after the turn of 1")

# Capturing from another computer, seen from the person's board and back.
func _sieges() -> void:
	var state: Dictionary = start()
	var target := -1
	for i in state["economy"]["sites"].size():
		if Commands.of(state["economy"]["sites"][i]) == 3 and state["economy"]["sites"][i]["kind"] == "city" and not state["economy"]["sites"][i].get("capital",false):
			target = i
	var cell: Vector2i = state["economy"]["sites"][target]["pos"]
	for unit in state["units"]:
		if unit["pos"] == cell:
			unit["pos"] = Vector2i(12,2)
	state = Session.end_turn(state)["state"]
	var keeper: Dictionary = _place(state,1,cell)
	state = Session.end_turn(state)["state"]
	_check(not state["economy"]["sites"][target].has("capture") and state["economy"][Commands.FIELD][Commands.SIEGES].size() == 1,"siege between rivals kept aside")
	_check(Commands.look(state,3)["economy"]["sites"][target].get("capture",{}).get("left",0) == 10,"the owner sees it")
	_saved(state,"siege")
	for i in 3:
		state = Session.end_turn(state)["state"]
	_check(Commands.active(state["economy"]) == 1,"round")
	state = Session.end_turn(state)["state"]
	_check(Commands.of(state["economy"]["sites"][target]) == 1 and state["economy"][Commands.FIELD][Commands.SIEGES].is_empty(),"conquered from another computer")
	_check(not keeper.is_empty(),"keeper")
	_saved(state,"conquest")

func _fog() -> void:
	var state: Dictionary = start(0,MEDIUM,0,"temperate",true)
	var mine: Dictionary = Visibility.visible_cells(state,0)
	_check(state["units"].all(func(unit): return Commands.of(unit) == 0 or not mine.has(unit["pos"])),"nobody in sight at the start")
	var rounds: Array = []
	for i in 4:
		rounds.append(Commands.active(state["economy"]))
		var known: int = state["explored"]["0"].size()
		var guard := 0
		while Commands.computer_turn(state) and guard < 80:
			guard += 1
			var view: Dictionary = Commands.look(state,Commands.active(state["economy"]))
			var side: int = view["faction"]
			var seen: Dictionary = Visibility.observed_state(view,side)
			_check(seen["units"].all(func(unit): return Commands.of(unit) == Commands.active(state["economy"]) or Visibility.visible_cells(view,side).has(unit["pos"])),"computer sees hidden units")
			_check(seen["economy"][Commands.FIELD][Commands.MEMORY].is_empty() and seen["economy"][Commands.FIELD]["credits"].count(-1) == 3,"private data of the others")
			var result: Dictionary = AI.step(state)
			if not result["valid"]:
				break
			state = result["state"]
			_check(state["explored"]["0"].size() >= known,"the person forgets the map")
		_saved(state,"fog %d" % i)
		state = Session.end_turn(state)["state"]
	_check(rounds == [0,1,2,3] and Commands.active(state["economy"]) == 0,"turn order %s" % [rounds])
	_check(range(1,4).all(func(i): return state["economy"][Commands.FIELD][Commands.MEMORY][i]["explored"].size() > 20),"every computer remembers its own map")
	# A shot is answered only by eyes of the one who is hit.
	var dark: Dictionary = start(0,MEDIUM,0,"temperate",true)
	dark.erase("opening")
	_check(Session._eyes_of(dark,"none") == dark,"unknown unit")

func _defeat() -> void:
	var state: Dictionary = start()
	for unit in state["units"]:
		if Commands.of(unit) == 2:
			unit["hp"] = 0
	state = Session.end_turn(state)["state"]
	_check(Commands.active(state["economy"]) == 1 and state["winner"] == -1,"war goes on")
	_check(state["economy"]["sites"].all(func(site): return Commands.of(site) != 2),"buildings of the defeated are free")
	state = Session.end_turn(state)["state"]
	_check(Commands.active(state["economy"]) == 3,"the defeated one is skipped")
	_saved(state,"defeat")
	var lost: Dictionary = state.duplicate(true)
	for unit in lost["units"]:
		if Commands.of(unit) == 0:
			unit["hp"] = 0
	_check(Commands.winner(lost) == 1,"without me the war is lost")
	for unit in state["units"]:
		if Commands.of(unit) in [1,3]:
			unit["hp"] = 0
	_check(Commands.winner(state) == 0,"last one standing")

func _people() -> void:
	var state: Dictionary = start(0,MEDIUM,0,"temperate",true,true)
	for turn in range(8):
		var command: int = turn%4
		_check(Commands.active(state["economy"]) == command and Commands.viewer(state) == command,"hot seat %d" % turn)
		_dealt_for(state,command,"hot seat")
		_saved(state,"hot seat %d" % turn)
		state = Session.end_turn(state)["state"]

func _battles() -> void:
	for spec in [[0,MEDIUM,0,"temperate",true],[5,MEDIUM,42,"coastal",false],[5,LARGE,91,"temperate",true]]:
		var state: Dictionary = start(spec[0],spec[1],spec[2],spec[3],spec[4])
		for id in range(4):
			state["economy"][Commands.FIELD]["human"][id] = false
		var worst := 0
		var between := 0
		var phases := 0
		while state["winner"] == -1 and phases < 48:
			phases += 1
			var clock := Time.get_ticks_msec()
			for i in 200:
				var result: Dictionary = AI.step(state)
				if not result["valid"]:
					break
				if result["action"] == "attack":
					between += 1
				state = result["state"]
			var done: Dictionary = Session.end_turn(state)
			_check(done["valid"],"end of turn %d" % phases)
			state = done["state"]
			worst = maxi(worst,Time.get_ticks_msec()-clock)
			if phases%6 == 0:
				_saved(state,"battle %d" % phases)
		var owned: Array = range(4).map(func(i): return state["economy"]["sites"].filter(func(site): return Commands.of(site) == i).size())
		print("FFA ",spec," phases ",phases," attacks ",between," alive ",_alive(state)," sites ",owned," purses ",_purses(state)," worst_ms ",worst," winner ",state["winner"])
		_check(between > 0,"nobody fought in %s" % [spec])

func _board() -> void:
	var setup: Control = Setup.new()
	root.add_child(setup)
	await process_frame
	setup.format_picker.select(1)
	setup._changed(true)
	var chosen: Dictionary = setup.options()
	_check(chosen.get("format") == "ffa" and chosen["size"] == Conquest.best_size("ffa"),"setup %s" % [chosen])
	_check(setup.nation_pickers.filter(func(field): return field.get_parent().visible).map(func(field): return field.get_parent().get_child(0).text) == ["Rival 2","Rival 3"],"labels")
	_check(setup.faction_summary.text.begins_with("Tu bando: Alianza Norte\n"),"alone: "+setup.faction_summary.text)
	setup.queue_free()
	for fog in [false,true]:
		var board: Control = Board.new()
		board.autosave_enabled = false
		board.ai_detailed = true
		board.size = Vector2(1000,700)
		root.add_child(board)
		board.new_game(0,true,fog,false,true,true,true,0,0,MEDIUM,{},"clear",false,"temperate",true,false,false,Session.Relays.DEFAULT_TARGET,"ffa")
		var nations: Array = range(4).map(func(i): return Identity.key_for(board.state,Identity.SEAT+i))
		_check(nations.all(func(nation): return nations.count(nation) == 1),"nations %s" % [nations])
		for turn in range(2):
			board.finish_turn()
			var seen: Array = []
			var guard := 0
			while board._ai_running and guard < 6000:
				guard += 1
				var command: int = Commands.active(board.state["economy"])
				if command not in seen:
					seen.append(command)
					_check(Readout.snapshot(board.state,"",{},true)["title"] == "TURNO RIVAL","title of %d" % command)
					_check(range(4).map(func(i): return Identity.key_for(board.state,Identity.SEAT+i)) == nations,"nations change hands")
				board._process(1.0)
			_check(seen == [1,2,3] and board._may_command() and board.state["faction"] == 0,"turn comes back %s" % [seen])
		_saved(board.state,"board")
		board.free()

func _run() -> void:
	_maps()
	_rivals()
	_sieges()
	_fog()
	_defeat()
	_people()
	_battles()
	await _board()
	if failures == 0:
		print("PASS free for all: every pair at war, own fog and treasury, sieges between computers, defeats, hot seat, saves and board")
	quit(0 if failures == 0 else 1)