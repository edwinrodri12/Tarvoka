extends SceneTree
# The board, setup screen and 3D battle with several commands (23-dic).
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Setup = preload("res://scripts/ui/SkirmishSetup.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Terrain3D = preload("res://scripts/ui/BattleTerrain3D.gd")
const Readout = preload("res://scripts/ui/BattleTurnReadout.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Minimap = preload("res://scripts/ui/BattleMinimap.gd")
const Sites = preload("res://scripts/ui/SiteInteractionData.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FORMATS: "+what)

func _board(format: String, fog: bool, detailed: bool, dims := Vector2i(24,18)) -> Control:
	var board: Control = Board.new()
	board.autosave_enabled = false
	board.ai_detailed = detailed
	board.size = Vector2(1000,700)
	root.add_child(board)
	board.new_game(0,true,fog,false,true,true,true,0,0,dims,{},"clear",false,"temperate",true,false,false,Board.Session.Relays.DEFAULT_TARGET,format)
	return board

func _play() -> void:
	for format in ["1v2","2v2","coop"]:
		var board: Control = _board(format,true,false)
		_check(Commands.format_of(board.state["economy"]) == format,"start of "+format)
		var people: Array = Commands.FORMATS[format]["human"]
		var number := 0
		for turn in range(5):
			var command: int = Commands.active(board.state["economy"])
			_check(command == people[turn%people.size()],"%s turn %d waits for %d" % [format,turn,command])
			_check(not board._ai_running and board._may_command(),"%s locked on turn %d" % [format,turn])
			var reading: Dictionary = Readout.snapshot(board.state,"",{},true)
			_check(reading["title"] == ("TU TURNO" if people.size() == 1 else "TURNO JUGADOR %d" % (1+turn%2)),"title "+reading["title"])
			var mine: Array = board.state["units"].filter(func(unit): return unit["hp"] > 0 and Commands.of(unit) == command)
			_check(int(reading["total"]) == mine.size(),"%s counts %s units of %d" % [format,reading["total"],mine.size()])
			var ready: Array = Navigation.queues(board.state,0,true)["ready"]
			_check(ready.size() == mine.size(),"%s ready %d of %d" % [format,ready.size(),mine.size()])
			board.finish_turn()
		_check(not Codec.encode(board.state).is_empty(),"save after AI turns "+format)
		board.free()

func _presented() -> void:
	# Step by step: the controls stay locked through every computer command.
	var board: Control = _board("2v2",false,true)
	board.finish_turn()
	_check(board._ai_running,"presentation did not start")
	var seen: Dictionary = {}
	var guard := 0
	while board._ai_running and guard < 4000:
		guard += 1
		var command: int = Commands.active(board.state["economy"])
		if not seen.has(command):
			seen[command] = true
			var title: String = Readout.snapshot(board.state,"",{},true)["title"]
			_check(title == ("TURNO ALIADO" if command == 2 else "TURNO RIVAL"),"title %s of %d" % [title,command])
			_check(not board._may_command() and Navigation.queues(board.state,0,true)["ready"].size() <= 6,"controls open")
		board._process(1.0)
	_check(seen.keys() == [1,2,3],"computer order %s" % [seen.keys()])
	_check(Commands.active(board.state["economy"]) == 0 and board._may_command(),"turn did not come back")
	_check(board.last_economy_report.contains("+160"),"income report "+board.last_economy_report)
	board.free()

func _identity() -> void:
	var board: Control = _board("1v3",false,false,Vector2i(40,30))
	var state: Dictionary = board.state
	var keys: Dictionary = {}
	for command in range(4):
		keys[Identity.key_for(state,Identity.SEAT+command)] = true
	_check(keys.size() == 4 and not keys.has(""),"nations %s" % [keys.keys()])
	_check(Identity.key_for(state,Identity.SEAT) == "alianza_norte" and Identity.key_for(state,Identity.SEAT+1) == "pacto_escarlata","chosen nations")
	var snapshot: Dictionary = Minimap.safe_snapshot(state,0,true)
	_check(snapshot["side_colors"].size() == 6 and snapshot["units"].any(func(unit): return unit["faction"] == 5),"minimap colours")
	var scene: Node3D = Terrain3D.build(state,"",0)
	var arts: Dictionary = {}
	for child in scene.get_children():
		if str(child.name).begins_with("Instalacion3D_factory") and int(child.get_meta("owner_public",-1)) >= 0:
			arts[child.get_meta("public_owner")] = true
	_check(arts.size() == 4,"buildings of %d nations" % arts.size())
	scene.free()
	board.free()
	var pair: Control = _board("2v2",false,false)
	for site in pair.state["economy"]["sites"]:
		if site["kind"] == "factory" and site["owner"] == 0:
			var own: bool = Commands.of(site) == 0
			var info: Dictionary = Sites.describe(pair.state,site["pos"],0)
			_check(bool(info["production"]) == own,"production of command %d" % Commands.of(site))
			pair.selected_factory_pos = site["pos"]
			_check(pair.can_purchase_selected("line") == own,"purchase of command %d" % Commands.of(site))
	pair.free()

func _screen() -> void:
	var setup: Control = Setup.new()
	root.add_child(setup)
	await process_frame
	_check(not setup.options().has("format"),"duel by default")
	setup.apply_preset(0)
	setup.select_format("2v2")
	setup._changed(true)
	var chosen: Dictionary = setup.options()
	_check(chosen.get("format") == "2v2" and chosen["roster"] == Conquest.ROSTER_ID and chosen["size"] == Conquest.best_size("2v2") and chosen["objective"] == 0,"2v2 brings its rules %s" % [chosen])
	_check(setup.faction_summary.text.contains("Rivales: Pacto Escarlata + "),"nations: "+setup.faction_summary.text)
	# One against four through the pickers a player touches.
	setup.allies_picker.select(0)
	setup.rivals_picker.select(3)
	setup._changed(true)
	_check(setup.options()["size"] == Conquest.best_size("1v4") and setup.options()["format"] == "1v4","1v4 on its map %s" % [setup.options()])
	_check(setup.size_picker.is_item_disabled(setup.size_picker.get_item_index(1)) and not setup.size_picker.is_item_disabled(setup.size_picker.get_item_index(5)),"sizes without room are off")
	_check(not setup.people_picker.get_parent().visible,"nobody to share the phone with")
	setup._select_size(0)
	setup._changed(true)
	_check(not setup.options().has("format") and setup.rivals_picker.selected == 0,"small map is a duel")
	# Two people on the same side against three rivals.
	setup.allies_picker.select(1)
	setup.rivals_picker.select(2)
	setup._changed(true)
	_check(setup.people_picker.get_parent().visible and setup.options()["format"] == "2v3","two against three")
	setup.people_picker.select(1)
	setup._changed(true)
	_check(setup.options()["format"] == "2v3+","shared phone")
	for format in Commands.FORMATS:
		setup.select_format(format)
		setup._changed(true)
		_check(setup.options().get("format") == format and not setup.start_button.disabled and not Setup.format_name(format).is_empty(),"%s through the pickers" % format)
		_check(setup.nation_pickers.filter(func(field): return field.get_parent().visible).size() == Commands.FORMATS[format]["sides"].size()-2,"nations of %s" % format)
	# A size kept by the player stays when it has room.
	setup.size_lock.button_pressed = true
	setup._select_size(5)
	setup.select_format("2v2")
	setup._changed(true)
	_check(setup.options()["size"] == 5,"kept size")
	setup.size_lock.button_pressed = false
	setup.select_format("1v2")
	setup._changed(true)
	var kept: Dictionary = setup.options()
	setup.load_choices(kept)
	_check(setup.options().get("format") == "1v2","format remembered")
	# Nations of the ally and of the extra rivals.
	_check(not setup.options().has("nations"),"nations are automatic until chosen")
	setup.select_format("2v2")
	setup._changed(true)
	_check(setup.nation_pickers.filter(func(field): return field.get_parent().visible).size() == 2,"ally and second rival can be chosen")
	var first: OptionButton = setup.nation_pickers[0]
	var free: Array = range(first.item_count).filter(func(i): return not first.is_item_disabled(i) and i != first.selected)
	_check(free.size() == 4 and not free.has(Identity.index_for("alianza_norte")),"free nations %s" % [free])
	first.select(free[0])
	first.item_selected.emit(free[0])
	var wanted: String = str(Setup.Style.FACTIONS[free[0]]["key"])
	var asked: Dictionary = setup.options()
	_check(asked["nations"][2] == wanted and asked["nations"].size() == 4,"chosen ally %s" % [asked["nations"]])
	_check(setup.nation_pickers[1].is_item_disabled(free[0]),"no nation twice")
	setup.load_choices(asked)
	_check(setup.options().get("nations") == asked["nations"],"nations remembered")
	# The ally's nation becomes mine: it takes another one by itself.
	setup.set_factions({"0":wanted,"1":"pacto_escarlata"})
	_check(setup.options()["nations"][0] == wanted and setup.options()["nations"].count(wanted) == 1,"clash solved %s" % [setup.options()["nations"]])
	var board: Control = Board.new()
	board.autosave_enabled = false
	root.add_child(board)
	board.new_game(0,true,true,false,true,true,true,0,0,Vector2i(24,18),asked["factions"],"clear",false,"temperate",true,false,false,Board.Session.Relays.DEFAULT_TARGET,"2v2",asked["nations"])
	_check(Identity.key_for(board.state,Identity.SEAT+2) == wanted,"nation in battle")
	var text: String = Codec.encode(board.state)
	_check(Codec.decode(text) == board.state,"nations saved")
	_check(Codec.decode(text.replace(wanted,"pacto_escarlata")).is_empty(),"repeated nation refused")
	board.free()
	setup.roster_picker.select(2)
	setup._changed(true)
	_check(not setup.options().has("format"),"modern army is a duel")
	_check(not setup.nation_pickers[0].get_parent().visible,"no extra nations in a duel")
	setup.queue_free()

func _run() -> void:
	_play()
	_presented()
	_identity()
	await _screen()
	if failures == 0:
		print("PASS match formats: turns chain through every computer command, own army and money, nations, setup")
	quit(0 if failures == 0 else 1)
