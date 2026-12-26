extends SceneTree

# Whole battles between computers, in every kind of match: after each order
# the game can be saved, and what is read back is the same battle. A state
# that cannot be saved costs the player their progress.
const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
var orders := 0
var failures := 0
var kinds := {}

func _initialize() -> void:
	var formats: Array = ["1v2","2v2","ffa","3v3"]
	var seeds: Array = [3,8]
	var turns := 40
	if not OS.get_environment("FUZZ_FORMATS").is_empty():
		formats = OS.get_environment("FUZZ_FORMATS").split(",")
		seeds = Array(OS.get_environment("FUZZ_SEEDS").split(",")).map(func(s): return int(s))
		turns = int(OS.get_environment("FUZZ_TURNS"))
	for format in formats:
		for seed in seeds:
			_play(format,seed,turns)
	for kind in ["move","attack","produce","embark","unload"]:
		if not kinds.has(kind):
			failures += 1
			print("FAILED nobody gave the order ",kind)
	print("%s every order can be saved: %d orders %s, %d failures" % ["PASS" if failures == 0 else "FAILED",orders,kinds,failures])
	quit(1 if failures else 0)

func _play(format: String, seed: int, turns: int) -> void:
	var dims: Vector2i = Rules.SIZES[Conquest.best_size(format)]
	var land: Array = Scenarios.selected_terrain(Scenarios.WORLD_SCENARIO_ID,dims,seed,"temperate")
	var opening: Dictionary = Conquest.deploy_format(format,land,true,Conquest.town_seed(Scenarios.WORLD_SCENARIO_ID,seed))
	Session.Progression.enable(opening["economy"])
	var state: Dictionary = Session.start(opening["units"],land,0,true,false,true,true,true)
	Session.adopt_economy(state,opening["economy"])
	var options := {"memory":{}}
	for turn in range(turns):
		for guard in range(300):
			var order: Dictionary = AI.step(state,options)
			if not order.get("valid",false):
				break
			state = order["state"]
			kinds[order.get("action","")] = kinds.get(order.get("action",""),0)+1
			if not _saved(state,"%s seed %d turn %d after %s" % [format,seed,turn,order.get("action")]) or int(state["winner"]) != -1:
				return
		state = Session.end_turn(state)["state"]
		if not _saved(state,"%s seed %d end of turn %d" % [format,seed,turn]) or int(state["winner"]) != -1:
			return

func _saved(state: Dictionary, where: String) -> bool:
	orders += 1
	var text: String = Codec.encode(state)
	var same: bool = not text.is_empty() and Codec.decode(text) == state
	if not same:
		failures += 1
		print("FAILED ",where,": ","cannot be saved" if text.is_empty() else "comes back different")
	return same