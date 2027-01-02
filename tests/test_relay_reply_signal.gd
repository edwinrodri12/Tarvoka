extends SceneTree

# Relays on the smallest board: whoever replies starts with part of the signal,
# and only there. The player is told, in both languages.
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Language = preload("res://scripts/lang/Language.gd")

var checks := 0
var failures := 0
var board: Control

func _initialize() -> void:
	call_deferred("_run")

func _check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failures += 1
		push_error("relay reply: "+what)

func _deal(size: Vector2i, relays: bool, conquest: bool, first: int, target: int = 5, evolution: bool = true) -> Dictionary:
	board.new_game(Scenarios.WORLD_SCENARIO_ID,true,false,relays,true,true,true,first,701,size,{"0":"alianza_norte","1":"pacto_escarlata"},"clear",false,"temperate",conquest,evolution,false,target)
	return board.state

func _run() -> void:
	board = preload("res://scripts/ui/TouchBoard.gd").new()
	board.autosave_enabled = false
	root.add_child(board)
	await process_frame
	board.ai_enabled = false
	for first in [0,1]:
		for pair in [[5,2],[10,3],[20,9]]:
			var state: Dictionary = _deal(Vector2i(10,8),true,false,first,pair[0])
			_check(state["control"]["scores"][1-first] == pair[1] and state["control"]["scores"][first] == 0,"target %d, first %d: %s" % [pair[0],first,state["control"]["scores"]])
			_check(Relays.valid(state["control"],state["terrain"]) and Relays.score_winner(state["control"]) == -1,"valid and undecided")
			_check(Codec.decode(Codec.encode(state)) == state,"save")
			var said := "Quien responde empieza con %d de señal." % pair[1]
			_check(board.message.contains(said),"told: "+board.message)
			Language.choose("en")
			_check(Language.say(board.message).contains("Whoever replies starts with %d signal." % pair[1]),"English: "+Language.say(board.message))
			Language.choose("es")
		for other in [[Vector2i(16,12),true,false,true],[Vector2i(24,18),true,false,true],[Vector2i(10,8),true,true,true],[Vector2i(10,8),true,false,false]]:
			var state: Dictionary = _deal(other[0],other[1],other[2],first,5,other[3])
			_check(state.has("control") and state["control"]["scores"] == [0,0],"untouched %s" % [other])
			_check(not board.message.contains("de señal"),"nothing to tell %s" % [other])
		_check(not _deal(Vector2i(10,8),false,false,first).has("control"),"no relays")
	board.queue_free()
	await process_frame
	print("%s relay reply signal: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)