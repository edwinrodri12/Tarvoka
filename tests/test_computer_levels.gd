extends SceneTree
# Difficulty: the computer plays better or worse, with the same means.
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Strike = preload("res://scripts/core/AIStrike.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("LEVELS: "+what)

func _duel(fog: bool) -> Dictionary:
	var terrain: Array = Scenarios.selected_terrain(0,Vector2i(16,12),7,"temperate")
	var opening: Dictionary = Conquest.deploy(0,terrain,7)
	Session.Progression.enable(opening["economy"])
	var state: Dictionary = Session.start(opening["units"],terrain,0,fog,false,true,true,true)
	Session.adopt_economy(state,opening["economy"])
	return state

func _saved() -> void:
	var state: Dictionary = _duel(false)
	_check(not Codec.encode(state).contains("ai_level"),"the usual level is not written")
	for level in ["recluta","veterano"]:
		state["ai_level"] = level
		_check(Codec.decode(Codec.encode(state)) == state,"%s survives saving" % level)
	for wrong in ["","normal",3,null]:
		var bad: Dictionary = JSON.parse_string(Codec.encode(state))
		bad["ai_level"] = wrong
		_check(Codec.decode(JSON.stringify(bad)).is_empty(),"unknown level %s" % str(wrong))

# It is the rival who changes, never the ally of the player.
func _rivals_only() -> void:
	var state: Dictionary = _duel(false)
	state["ai_level"] = "veterano"
	_check(AI._level(state) == "","side of the player")
	state["faction"] = 1
	_check(AI._level(state) == "veterano","side of the rival")

func _turns(level: String, fog: bool) -> void:
	var state: Dictionary = _duel(fog)
	if level != "":
		state["ai_level"] = level
	var kinds: Dictionary = {}
	for half in range(16):
		if state["winner"] != -1:
			break
		var side: int = state["faction"]
		var orders := 0
		while orders < 200:
			var before: int = state["economy"]["credits"][side]
			var order: Dictionary = AI.step(state)
			if not order.get("valid",false):
				break
			orders += 1
			_check(order["state"]["economy"]["credits"][side] <= before,"%s earns nothing by giving orders" % level)
			if order.get("action") == "attack":
				_check(Visibility.is_unit_visible(state,side,order.get("defender_id","")) or not fog,"%s only shoots at what it sees" % level)
			kinds[order.get("action","")] = true
			state = order["state"]
		_check(orders < 200,"%s ends its turn" % level)
		if state["winner"] == -1:
			state = Session.end_turn(state)["state"]
	_check(kinds.has("move") and kinds.has("produce"),"%s plays: %s" % [level,str(kinds.keys())])
	_check(not Codec.encode(state).is_empty(),"%s leaves a legal battle" % level)

func _investing() -> void:
	var state: Dictionary = _duel(false)
	state.erase("opening")
	state["economy"]["turn"] = 4
	state["faction"] = 1
	state["economy"]["credits"][1] = 1200
	for site in state["economy"]["sites"]:
		if site["kind"] == "city":
			site["owner"] = 1
	var friends: Array = state["units"].filter(func(unit): return unit["faction"] == 1)
	AI._plans = true
	_check(AI._invest(state,friends,[],AI.INVESTMENT_RESERVE).is_empty(),"towns wait for the army")
	state["economy"]["credits"][1] = 1600
	var works: Dictionary = AI._invest(state,friends,[],AI.INVESTMENT_RESERVE)
	var improved: Array = works.get("state",state)["economy"]["sites"].filter(func(site): return site.has("facility_tier"))
	_check(improved.size() == 1 and improved[0]["kind"] == "armor_plant","the armour workshop comes first")
	state["economy"]["credits"][1] = 1200
	for site in state["economy"]["sites"]:
		if site["kind"] in ["city","armor_plant"]:
			site["owner"] = -1
	_check(AI._invest(state,friends,[],AI.INVESTMENT_RESERVE).is_empty(),"the army comes before other bases")
	_check(AI._invest(state,friends,[],AI.HASTY_RESERVE).get("valid",false),"a recruit cannot wait")
	state["economy"]["credits"][1] = 2600
	_check(AI._invest(state,friends,[],AI.INVESTMENT_RESERVE).get("valid",false),"with money to spare it does improve")

# A tank in reach of a rocket launcher and of a sound tank picks the launcher,
# which cannot answer, and does not attack uphill for nothing.
func _judgement() -> void:
	var terrain: Array = []
	for y in range(8):
		var row: Array = []
		row.resize(10)
		row.fill("plain")
		terrain.append(row)
	var units: Array = [Roles.make_unit("T",1,Vector2i(5,3),"tank"),Roles.make_unit("R",0,Vector2i(2,3),"mlrs"),Roles.make_unit("L",0,Vector2i(5,6),"line")]
	var state: Dictionary = Session.start(units,terrain,1,false,false,false,true)
	state.erase("opening")
	state["ai_level"] = "veterano"
	var first: Dictionary = AI.step(state)
	_check(first["valid"] and first.get("unit_id",first.get("attacker_id","")) == "T","it acts")
	var next: Dictionary = AI.step(first["state"]) if first.get("action") == "move" else first
	_check(next.get("action") == "attack" and next.get("defender_id","") == "R","at the launcher: %s" % str(next.get("defender_id","")))
	_check(Strike.plan({"terrain":terrain,"units":units},[],units,func(_unit): return []).get("score") == 0.0,"nobody, nothing")

func _picker() -> void:
	var setup = preload("res://scripts/ui/SkirmishSetup.gd").new()
	root.add_child(setup)
	await process_frame
	setup.apply_defaults()
	_check(not setup.options().has("level"),"normal unless asked")
	setup.level_picker.select(2)
	_check(setup.options()["level"] == "veterano","chosen")
	setup.load_choices(setup.options())
	_check(setup.level_picker.selected == 2,"kept for the next battle")
	setup.load_choices({})
	_check(setup.level_picker.selected == 1,"and back")
	setup.level_picker.select(0)
	setup.set_duel(true)
	_check(setup.computer_level() == "" and not setup.level_picker.get_parent().visible,"not over Wi-Fi")
	setup.free()
	var board = preload("res://scripts/ui/TouchBoard.gd").new()
	root.add_child(board)
	board.autosave_enabled = false
	board.computer_level = "recluta"
	board.new_game(0,true,false,false,true,true,true)
	_check(board.state.get("ai_level") == "recluta","reaches the battle")
	board.computer_level = ""
	board.new_game(0,true,false,false,true,true,true)
	_check(not board.state.has("ai_level"),"and only that one")
	board.free()

func _run() -> void:
	_saved()
	_rivals_only()
	_investing()
	_judgement()
	for level in ["recluta","","veterano"]:
		for fog in [false,true]:
			_turns(level,fog)
	await _picker()
	print("PASS computer levels: %d checks" % checks if failures == 0 and checks > 300 else "FAIL computer levels: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)