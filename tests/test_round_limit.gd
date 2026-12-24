extends SceneTree
# Optional length of a battle: who holds more when the last round closes.
const Session = preload("res://scripts/core/BattleSession.gd")
const Limit = preload("res://scripts/core/RoundLimit.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Results = preload("res://scripts/ui/ResultsData.gd")
const Readout = preload("res://scripts/ui/BattleTurnReadout.gd")
const View = preload("res://scripts/lan/LanView.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("ROUNDS: "+what)

func _battle(format: String, limit: int) -> Dictionary:
	var size := Vector2i(16,12) if format == "" else Vector2i(24,18)
	var terrain: Array = Scenarios.selected_terrain(0,size,7,"temperate")
	var opening: Dictionary = Conquest.deploy(0,terrain,7) if format == "" else Conquest.deploy_format(format,terrain,false,7)
	Session.Progression.enable(opening["economy"])
	var state: Dictionary = Session.start(opening["units"],terrain,0,false,false,true,true,true)
	Session.adopt_economy(state,opening["economy"])
	if limit > 0:
		state["round_limit"] = limit
	return state

func _play(state: Dictionary, turns: int) -> Dictionary:
	for i in range(turns):
		if state["winner"] != -1:
			break
		var next: Dictionary = Session.end_turn(state)
		_check(next["valid"],"turn %d" % i)
		state = next["state"]
	return state

func _run() -> void:
	for format in ["","2v2"]:
		var state: Dictionary = _battle(format,15)
		var players: int = Session.Commands.count(state["economy"])
		_check(Limit.valid(state) and Limit.current(state) == 1,"starts in the first round")
		_check(Limit.score(state,0) == Limit.score(state,1),"even at the start")
		_check(Readout.snapshot(state,"",{},true)["title"].contains("RONDA 1/15"),"shown: "+Readout.snapshot(state,"",{},true)["title"])
		# The same on both sides: another round, and another.
		var even: Dictionary = _play(state,16*players)
		_check(even["winner"] == -1 and Limit.current(even) == 17 and not Codec.encode(even).is_empty(),"a draw plays on")
		var ahead: Dictionary = _play(state,3)
		for unit in ahead["units"]:
			if unit["faction"] == 1:
				unit["hp"] -= 1
				break
		var nearly: Dictionary = _play(ahead,15*players-4)
		_check(nearly["winner"] == -1 and Limit.last(nearly),"the last turn is played")
		var over: Dictionary = _play(nearly,1)
		_check(over["winner"] == 0 and over["timed_out"] == 0,"then blue wins by one hit point")
		_check(Codec.decode(Codec.encode(over)) == over and Codec.decode(Codec.encode(nearly)) == nearly,"saved")
		var forged: Dictionary = over.duplicate(true)
		forged["timed_out"] = 1
		forged["winner"] = 1
		_check(Codec.encode(forged).is_empty(),"nobody writes another winner")
		var early: Dictionary = ahead.duplicate(true)
		early["timed_out"] = 0
		early["winner"] = 0
		_check(Codec.encode(early).is_empty(),"nor before time")
		var facts: Dictionary = Results.report(over)
		_check(facts["cause"].contains("puntos") and facts["points"][0] > facts["points"][1],"explained in the results")
		_check(Results.banner(over,0)["victory"] and Results.banner(over,1)["detail"].contains("conserva más"),"to both")
		_check(not Session.end_turn(over)["valid"],"and it is over")
		if format == "":
			var theirs: Dictionary = View.swapped(over)
			_check(theirs["winner"] == 1 and theirs["timed_out"] == 1 and Limit.decided(theirs) == 1,"the other phone reads the same")
	var plain: Dictionary = _play(_battle("",0),40)
	_check(plain["winner"] == -1 and not plain.has("round_limit"),"without the option nothing ends")
	for wrong in [0,16,"15"]:
		var bad: Dictionary = _battle("",15)
		bad["round_limit"] = wrong
		_check(Codec.encode(bad).is_empty(),"limit %s" % str(wrong))
	var free: Dictionary = _battle("",15)
	free.erase("economy")
	_check(not Limit.valid(free),"needs an economy")
	var setup = preload("res://scripts/ui/SkirmishSetup.gd").new()
	root.add_child(setup)
	await process_frame
	setup.apply_defaults()
	_check(not setup.options().has("rounds"),"no limit by default")
	setup.rounds_picker.select(2)
	_check(setup.options()["rounds"] == 25,"chosen")
	setup.format_picker.select(1)
	setup._changed(true)
	_check(not setup.options().has("rounds") and not setup.rounds_picker.get_parent().visible,"not in a free-for-all")
	setup.free()
	var board = preload("res://scripts/ui/TouchBoard.gd").new()
	root.add_child(board)
	board.autosave_enabled = false
	board.round_limit = 15
	board.new_game(0,true,false,false,true,true,true)
	_check(board.state.get("round_limit") == 15 and not Codec.encode(board.state).is_empty(),"reaches the battle")
	board.free()
	print("PASS round limit: %d checks" % checks if failures == 0 and checks > 100 else "FAIL round limit: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)