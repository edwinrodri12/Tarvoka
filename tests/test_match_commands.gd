extends SceneTree

# Skirmish with several commands (Edwin, 23-dic): 1 vs 2, 2 vs 2, 1 vs 3.
const AI = preload("res://scripts/core/BasicAI.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const MEDIUM := Vector2i(24,18)
const LARGE := Vector2i(40,30)
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		if failures < 16:
			push_error("COMMANDS: "+what)

static func start(format: String, scenario: int = 0, dims: Vector2i = MEDIUM, seed: int = 0, biome: String = "temperate", fog: bool = false, all_human: bool = false) -> Dictionary:
	var terrain: Array = Scenarios.selected_terrain(scenario,dims,seed,biome)
	var opening: Dictionary = Conquest.deploy_format(format,terrain,all_human)
	if opening["units"].is_empty():
		return {}
	var state: Dictionary = Session.start(opening["units"],terrain,0,fog,false,true,true,true)
	Session.adopt_economy(state,opening["economy"])
	return state

func _saved(state: Dictionary, what: String) -> void:
	_check(Codec.decode(Codec.encode(state)) == state,"save "+what)

func _maps() -> int:
	var maps := 0
	# The first formats on every classic size; each of the others where it
	# is meant to be played (test_random_world covers the rest).
	for format in Commands.FORMATS:
		var classic: bool = format in ["1v2","2v2","coop","1v3","ffa"]
		for dims in ([Vector2i(10,8),MEDIUM,LARGE] if classic else [Rules.SIZES[Conquest.best_size(format)]]):
			var fits: bool = not classic or dims == LARGE or (dims == MEDIUM and format != "1v3")
			_check(Conquest.available_format(format,dims) == fits,"format %s on %s" % [format,dims])
			if not fits:
				_check(Conquest.deploy_format(format,Scenarios.terrain(0,dims))["economy"].is_empty(),"crowded %s" % format)
				continue
			var specs: Array = []
			for scenario in range(4):
				specs.append([scenario,0,"temperate"])
			for biome in Scenarios.GEOGRAPHY_BIOMES:
				specs.append([Scenarios.GEOGRAPHIC_SCENARIO_ID,7,biome])
			for spec in specs:
				maps += 1
				var name := "%s %s %s" % [format,dims,spec]
				var state: Dictionary = start(format,spec[0],dims,spec[1],spec[2])
				_check(not state.is_empty(),"no layout "+name)
				if state.is_empty():
					continue
				_saved(state,name)
				var cells: Dictionary = {}
				var home := Vector2i(-1,-1)
				for unit in state["units"]:
					_check(not cells.has(unit["pos"]),"units together "+name)
					cells[unit["pos"]] = true
					home = unit["pos"]
				var land: Dictionary = Scenarios._geo_reachable_land(state["terrain"],home)
				for site in state["economy"]["sites"]:
					_check(not cells.has(site["pos"]),"site misplaced "+name)
					cells[site["pos"]] = true
					if site["kind"] != "shipyard":
						_check(land.has(site["pos"]),"unreachable site "+name)
				for command in range(Commands.count(state["economy"])):
					var own: Array = state["economy"]["sites"].filter(func(site): return Commands.of(site) == command)
					var capital: Vector2i = own[0]["pos"]
					_check(own[0]["kind"] == "city" and own.any(func(site): return site["kind"] == "factory"),"incomplete home "+name)
					for site in own:
						var away: Vector2i = (site["pos"]-capital).abs()
						_check(away.x+away.y <= 8,"home of %d scattered (%s) %s" % [command,away,name])
	return maps

func _turns() -> void:
	var state: Dictionary = start("2v2")
	var economy: Dictionary = state["economy"]
	_check(state["faction"] == 0 and Commands.active(economy) == 0 and not Commands.computer_turn(state),"first command")
	var mine: Array = Commands.own_units(state)
	var friends: Array = state["units"].filter(func(unit): return unit["faction"] == 0 and Commands.of(unit) == 2)
	_check(mine.size() == 3 and friends.size() == 3,"armies")
	_check(mine.all(func(unit): return not unit["acted"]) and friends.all(func(unit): return unit["acted"]),"only the command on duty is ready")
	# No orders to an ally, nor from its buildings, nor against it.
	var step: Vector2i = friends[0]["pos"]+Vector2i(1,0)
	_check(not Session.move(state,friends[0]["id"],step)["valid"],"moved an ally")
	var forge: Dictionary = {}
	var ally_forge: Dictionary = {}
	for site in economy["sites"]:
		if site["kind"] == "factory" and Commands.of(site) == 0:
			forge = site
		if site["kind"] == "factory" and Commands.of(site) == 2:
			ally_forge = site
	_check(not Economy.can_purchase(state,ally_forge["pos"],"line") and Economy.can_purchase(state,forge["pos"],"line"),"production")
	var bought: Dictionary = Session.purchase(state,forge["pos"],"line")["state"]
	_check(Commands.credits(bought["economy"],0) == 400 and Commands.credits(bought["economy"],2) == 600,"treasuries")
	_check(Commands.of(bought["units"][-1]) == 0,"recruit without command")
	_saved(bought,"after purchase")
	var close: Dictionary = bought.duplicate(true)
	for unit in close["units"]:
		if unit["id"] == friends[0]["id"]:
			unit["pos"] = mine[0]["pos"]+Vector2i(3,0)
	_check(not Session.attack(close,mine[0]["id"],friends[0]["id"])["valid"],"shot an ally")
	# Round: 0, 1, 2, 3 and back, sides alternating; income arrives once each.
	var order: Array = []
	var played: Dictionary = bought
	for i in range(8):
		order.append(Commands.active(played["economy"]))
		_check(played["faction"] == [0,1,0,1][i%4],"side on turn %d" % i)
		_check(played["units"].all(func(unit): return unit["acted"] or unit["faction"] != played["faction"] or Commands.of(unit) == order[i]),"somebody else is ready on turn %d" % i)
		played = Session.end_turn(played)["state"]
		_saved(played,"turn %d" % i)
	_check(order == [0,1,2,3,0,1,2,3],"order %s" % [order])
	# The first round draws only on the opening bank; then 2 cities x 80.
	_check(Commands.credits(played["economy"],0) == 400+2*160 and Commands.credits(played["economy"],3) == 600+160,"income %s %s" % [played["economy"]["credits"],played["economy"][Commands.FIELD]])
	_check(Economy.income_for(played["economy"],0) == 160,"income shown")
	# A conquest belongs to the command that made it, at the usual pace.
	var field: Dictionary = start("2v2")
	var town: Dictionary = {}
	for site in field["economy"]["sites"]:
		if site["kind"] == "city" and site["owner"] == -1:
			town = site
			break
	for unit in field["units"]:
		if Commands.of(unit) == 2:
			unit["pos"] = town["pos"]
			break
	var spot: Vector2i = town["pos"]
	for i in range(3):
		field = Session.end_turn(field)["state"]
	_check(Economy.site_at(field["economy"],spot)["owner"] == -1 and Economy.site_at(field["economy"],spot)["capture"]["left"] == 10,"capture advanced on somebody else's turn")
	for i in range(4):
		field = Session.end_turn(field)["state"]
	var held: Dictionary = Economy.site_at(field["economy"],spot)
	_check(held["owner"] == 0 and Commands.of(held) == 2,"conquest of the ally")
	_saved(field,"conquest")

func _fall() -> void:
	# A defeated rival leaves its buildings free and loses its turns.
	var state: Dictionary = start("1v2")
	for unit in state["units"]:
		if Commands.of(unit) == 1:
			unit["hp"] = 0
	_check(Commands.winner(state) == -1,"one rival left")
	var next: Dictionary = Session.end_turn(state)["state"]
	_check(Commands.active(next["economy"]) == 2 and next["faction"] == 1,"skip the defeated")
	_check(next["economy"]["sites"].all(func(site): return Commands.of(site) != 1),"buildings of the defeated")
	_saved(next,"after a fall")
	next = Session.end_turn(next)["state"]
	_check(Commands.active(next["economy"]) == 0,"back to the player")
	for unit in next["units"]:
		if unit["faction"] == 1:
			unit["hp"] = 0
	_check(Commands.winner(next) == 0,"victory over both")
	# Without the player's army the battle is lost, ally or not.
	var team: Dictionary = start("2v2")
	for unit in team["units"]:
		if Commands.of(unit) == 0:
			unit["hp"] = 0
	_check(Commands.winner(team) == 1,"player out")
	var pair: Dictionary = start("coop")
	for unit in pair["units"]:
		if Commands.of(unit) == 0:
			unit["hp"] = 0
	_check(Commands.winner(pair) == -1,"the other person fights on")
	pair["faction"] = 1
	_check(not Session.end_turn(pair)["valid"],"side and command disagree")

func _forged() -> void:
	var state: Dictionary = start("1v2")
	for change in [
			func(s): s["economy"][Commands.FIELD]["active"] = 1,
			func(s): s["economy"][Commands.FIELD]["sides"] = [0,1],
			func(s): s["economy"][Commands.FIELD]["credits"][2] = -5,
			func(s): s["economy"][Commands.FIELD]["hand"] = [0,0],
			func(s): s["units"][0][Commands.TAG] = 1,
			func(s): s["units"][0].erase(Commands.TAG),
			func(s): s["economy"]["sites"][0].erase(Commands.TAG)]:
		var copy: Dictionary = state.duplicate(true)
		change.call(copy)
		_check(Codec.encode(copy).is_empty(),"forged record accepted")

func _privacy() -> void:
	var state: Dictionary = start("1v2",0,MEDIUM,0,"temperate",true)
	state = Session.end_turn(state)["state"]
	var seen: Dictionary = Visibility.observed_state(state,1)
	_check(seen["units"].all(func(unit): return unit["faction"] == 1),"hidden player")
	_check(seen["economy"]["credits"][0] == -1 and seen["economy"][Commands.FIELD]["credits"][0] == -1,"player's treasury")
	for site in seen["economy"]["sites"]:
		_check(site["owner"] != -2 or not site.has(Commands.TAG),"owner told by its command")

# Complete battles between computers: always legal, saved every turn.
func _battles() -> void:
	for spec in [["1v2",0,MEDIUM,0,"temperate"],["2v2",5,MEDIUM,42,"canyon"],["1v3",5,LARGE,7,"coastal"]]:
		var state: Dictionary = start(spec[0],spec[1],spec[2],spec[3],spec[4],true)
		var orders := 0
		for turn in range(4*Commands.count(state["economy"])):
			if state["winner"] != -1:
				break
			var command: int = Commands.active(state["economy"])
			for i in range(60):
				var step: Dictionary = AI.step(state)
				if not step.get("valid",false):
					break
				var actor: String = str(step.get("unit_id",step.get("attacker_id","")))
				for unit in state["units"]:
					if unit["id"] == actor:
						_check(Commands.of(unit) == command,"%s ordered somebody else's unit" % spec[0])
				state = step["state"]
				orders += 1
				if state["winner"] != -1:
					break
			if state["winner"] == -1:
				state = Session.end_turn(state)["state"]
			_saved(state,"%s turn %d" % [spec[0],turn])
		_check(orders > 40,"%s barely played: %d" % [spec[0],orders])
		var busy: Dictionary = {}
		for site in state["economy"]["sites"]:
			busy[Commands.of(site)] = int(busy.get(Commands.of(site),0))+1
		print("  %s: %d orders, buildings per command %s" % [spec[0],orders,busy])

func _run() -> void:
	var maps: int = _maps()
	_turns()
	_fall()
	_forged()
	_privacy()
	_battles()
	if failures == 0:
		print("PASS match commands: %d maps, turn order, treasuries, conquests, defeats, saves and complete AI battles" % maps)
	quit(0 if failures == 0 else 1)
