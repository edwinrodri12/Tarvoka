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
const Difficulty = preload("res://scripts/core/Difficulty.gd")
const Strategist = preload("res://scripts/core/AIStrategist.gd")
const Domains = preload("res://scripts/core/Domains.gd")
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
	for level in ["recluta","veterano","estratega"]:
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

# The two highest levels do not leave their money at home: what they buy, and
# what they never do.
func _shopping() -> void:
	for level in ["veterano","estratega"]:
		var figures: Dictionary = Strategist.VETERAN if level == "veterano" else Strategist.STRATEGIST
		var state: Dictionary = _duel(false)
		state.erase("opening")
		var land: Dictionary = Strategist.pieces(state["terrain"])
		_check(land.size() == 16*12,"every tile belongs to a piece")
		state["economy"]["credits"][0] = 900
		var order: Dictionary = Strategist.recruit(state,state,state["units"].filter(func(unit): return unit["faction"] == 1),figures)
		_check(order["valid"] and order["action"] == "produce" and order["state"]["units"].back()["role"] == "line","%s wants guards while there are towns to take" % level)
		_check(order["state"]["economy"]["credits"][0] == 700,"%s pays the usual price" % level)
		state["economy"]["credits"][0] = 90+int(figures["bank"])
		_check(not Strategist.recruit(state,state,[],figures)["valid"],"%s cannot buy what it cannot pay" % level)
	# A patrol boat is of no use against soldiers inland, whatever its price.
	var shore: Array = []
	for y in range(8):
		shore.append(["water","water","plain","plain","plain","plain","plain","plain","plain","plain"])
	var pieces: Dictionary = Strategist.pieces(shore)
	_check(pieces[Vector2i(0,0)] != pieces[Vector2i(5,5)] and pieces[Vector2i(1,7)] == pieces[Vector2i(0,0)],"land and sea apart")
	var far: Dictionary = Roles.make_unit("F",1,Vector2i(8,4),"line")
	var near: Dictionary = Roles.make_unit("N",1,Vector2i(3,4),"line")
	_check(Strategist._use("destroyer",0,[far],{},pieces[Vector2i(0,0)],pieces) == 0.0,"out of the reach of any ship")
	_check(Strategist._use("destroyer",0,[near],{},pieces[Vector2i(0,0)],pieces) > 0.0,"within the reach of a ship")
	_check(Strategist._use("line",0,[far],{},pieces[Vector2i(5,5)],pieces) > 0.0 and Strategist._use("apc",0,[far],{},pieces[Vector2i(0,0)],pieces) == 0.0,"on foot, only on its own land")
	_check(Strategist._use("logistics",0,[near],{},0,pieces) == 0.0,"a truck does not fight")
	var other: Dictionary = Roles.make_unit("P",1,Vector2i(5,4),"fighter")
	_check(Domains.can_attack(Roles.make_unit("A",0,Vector2i.ZERO,"mobile_aa"),other) and Strategist._use("mobile_aa",0,[other],{},pieces[Vector2i(5,5)],pieces) > Strategist._use("mobile_aa",0,[other],{"mobile_aa":4},pieces[Vector2i(5,5)],pieces),"the fifth one is worth less than the first")

# Two guards can defeat a tank in reach between them, and a dear unit does not
# stop where they would.
func _coordination() -> void:
	var terrain: Array = []
	for y in range(8):
		var row: Array = []
		row.resize(10)
		row.fill("plain")
		terrain.append(row)
	var tank: Dictionary = Roles.make_unit("T",0,Vector2i(5,3),"tank")
	tank["hp"] = 5
	var guards: Array = [Roles.make_unit("G",1,Vector2i(5,5),"line"),Roles.make_unit("H",1,Vector2i(7,3),"line")]
	var bait: Dictionary = Roles.make_unit("B",0,Vector2i(2,5),"line")
	var state: Dictionary = Session.start([tank,bait]+guards,terrain,1,false,false,false,true)
	state.erase("opening")
	state["ai_level"] = "estratega"
	for turn in range(6):
		var order: Dictionary = AI.step(state)
		if not order.get("valid",false):
			break
		state = order["state"]
	_check(state["units"].all(func(unit): return unit["id"] != "T" or unit["hp"] <= 0),"both on the tank")
	var table: Dictionary = {}
	var knowledge := {"terrain":terrain,"units":guards+[tank]}
	_check(Strategist.danger(knowledge,tank,Vector2i(5,4),guards,table) == 1.0,"it would not live there")
	_check(Strategist.danger(knowledge,tank,Vector2i(0,0),guards,table) == 0.0,"nobody gets that far")

# One choice for the whole game, kept from one day to the next.
func _remembered() -> void:
	Difficulty.path = "user://test_difficulty.json"
	if FileAccess.file_exists(Difficulty.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Difficulty.path))
	_check(Difficulty.preferred() == "","soldado to begin with")
	_check(Difficulty.prefer("estratega") and Difficulty.preferred() == "estratega","chosen")
	_check(not Difficulty.prefer("imposible") and Difficulty.preferred() == "estratega","only the four")
	Difficulty._read_from = ""
	_check(Difficulty.preferred() == "estratega","read back")
	for broken in ["","{}","{\"level\":7}","{\"level\":\"imposible\"}"]:
		FileAccess.open(Difficulty.path,FileAccess.WRITE).store_string(broken)
		Difficulty._read_from = ""
		_check(Difficulty.preferred() == "","broken file: "+broken)
	for level in Difficulty.ALL:
		_check(not Difficulty.title(level).is_empty() and Difficulty.about(level).length() > 20,"explained")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Difficulty.path))
	Difficulty._read_from = ""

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
	_check(not setup.options().has("level"),"the usual one unless asked")
	_check(setup.level_picker.buttons.size() == 4,"four in sight")
	for i in range(4):
		setup.level_picker.buttons[i].pressed.emit()
		_check(setup.computer_level() == Difficulty.ALL[i] and Difficulty.preferred() == Difficulty.ALL[i],"touch %d" % i)
		_check(setup.level_picker.note.text == Difficulty.about(Difficulty.ALL[i]),"and it says what it means")
		_check(setup.briefing_line.text.contains(Difficulty.title(Difficulty.ALL[i]).to_upper()),"and at the top")
	_check(setup.options()["level"] == "estratega","chosen")
	setup.load_choices(setup.options())
	_check(setup.level_picker.selected == 3,"kept for the next battle")
	setup.apply_defaults()
	_check(setup.level_picker.selected == 3,"and for a new one")
	setup.load_choices({})
	_check(setup.level_picker.selected == 1,"and back")
	setup.level_picker.select(0)
	setup.set_duel(true)
	_check(setup.computer_level() == "" and not setup.level_picker.visible,"two people over Wi-Fi have no computer")
	setup.select_format("2v2")
	setup._changed()
	_check(setup.computer_level() == "recluta" and setup.level_picker.visible,"a room for four may have one")
	setup.set_duel(false)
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
	_shopping()
	_coordination()
	_remembered()
	for level in ["recluta","","veterano","estratega"]:
		for fog in [false,true]:
			_turns(level,fog)
	Difficulty.path = "user://test_difficulty.json"
	await _picker()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Difficulty.path))
	print("PASS computer levels: %d checks" % checks if failures == 0 and checks > 300 else "FAIL computer levels: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)