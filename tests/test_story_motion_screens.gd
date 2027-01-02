extends "res://tests/test_campaign_levels.gd"

# An order on the screens where it is played: the report of a mission waits for
# the last blow, the first chapter and the Academy tell their rounds as well,
# and the power of a leader is seen on the map in every mode of the game.
const Native = preload("res://scripts/ui/CampaignNativeBoard3D.gd")
const Flash = preload("res://scripts/ui/CommanderFlash.gd")
const Touch = preload("res://scripts/ui/TouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Orders = preload("res://scripts/lan/LanOrders.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Show = preload("res://scripts/ui/CampaignActionShow.gd")

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	load("res://scripts/ui/BattleViewMode.gd").play_as_player()
	root.size = Vector2i(1544,720)
	await _last_blow()
	await _power_of_a_mission()
	await _first_chapter()
	await _academy()
	await _powers()
	await _end_of_turn()
	await _radio()
	print("PASS story motion screens: %d checks" % checks if failures == 0 else "FAIL story motion screens: %d of %d" % [failures,checks])
	quit(0 if failures == 0 else 1)

func _pass(seconds: float) -> void:
	# What is shown never advances more than this in one frame, however long.
	var left: float = seconds
	while left > 0.0:
		await process_frame
		left -= minf(root.get_process_delta_time(),0.05)

# The screen of a mission right before order `index` of its known route.
func _at(number: int, index: int) -> Array:
	var screen: Control = load("res://scenes/CampaignChapter%02d.tscn" % number).instantiate()
	root.add_child(screen)
	await process_frame
	screen.checkpoint_path = "user://tarvoka_campaign_c%02d_prueba_vista.json" % number
	var state: Dictionary = screen.briefing["setup"].call() if screen.briefing.has("setup") else screen.mission_rules.start()
	var path: Array = REINFORCED.get(number,Routes.ROUTES[number] if number >= 30 else _routes().get(number,[]))
	var by: Vector2i = Maps.origin(state)
	if index < 0:
		index += path.size()
	for i in range(index):
		var result: Dictionary = screen.mission_rules.act(state,_shift(path[i],by))
		_check(result["valid"],"C%02d accepts %s" % [number,path[i]])
		state = result["state"]
	screen.board.use_native_3d = true
	screen.mission = state
	screen._refresh()
	if screen.shell.briefing_open():
		screen.shell.toggle_briefing()
	await _pass(0.1)
	return [screen,_shift(path[index],by)]

# The report covers a good part of the map: it waits for the last order.
func _last_blow() -> void:
	for tapped in [false,true]:
		var opened: Array = await _at(13,-1)
		var screen: Control = opened[0]
		var shell: Control = screen.shell
		var native: Native = shell.native
		_check(not native.showing() and not shell.veil.visible and shell.side.modulate.a == 1.0,"a mission that is opened is just there")
		screen._apply(opened[1])
		_check(screen.mission["status"] == "won" and native.showing(),"C13 is won with a shot")
		_check(shell.veil.visible and shell.side.modulate.a == 0.0 and shell.next_button.visible and shell.next_button.modulate.a == 0.0,"its report waits")
		if tapped:
			await _pass(0.2)
			var finger := InputEventMouseButton.new()
			finger.button_index = MOUSE_BUTTON_LEFT
			finger.pressed = true
			shell.veil.gui_input.emit(finger)
			_check(not shell.veil.visible,"a tap brings it at once")
		else:
			var spent := 0.0
			while shell.veil.visible and spent < 9.0:
				await process_frame
				spent += root.get_process_delta_time()
			_check(spent > 0.6 and spent < shell.LONGEST_LOOK+0.3,"it does not wait for long: %.1f" % spent)
			_check(not native.showing() or spent >= shell.LONGEST_LOOK,"everything has been seen")
		await _pass(0.6)
		_check(shell.side.modulate.a == 1.0 and shell.next_button.modulate.a == 1.0,"and there it is")
		screen.queue_free()
		await process_frame
	var opened: Array = await _at(37,-1)
	opened[0]._apply(opened[1])
	_check(opened[0].mission["status"] == "won" and not opened[0].shell.veil.visible and opened[0].shell.side.modulate.a == 1.0,"with nothing to see it does not wait")
	opened[0].queue_free()
	await process_frame

func _card(parent: Node) -> Node:
	return parent.get_node_or_null("CommanderFlash")

# How long the card of a leader stays.
func _card_time(parent: Node) -> float:
	var spent := 0.0
	while _card(parent) != null and spent < 6.0:
		await process_frame
		spent += root.get_process_delta_time()
	return spent

func _power_of_a_mission() -> void:
	var opened: Array = await _at(16,2)
	var screen: Control = opened[0]
	var native: Native = screen.shell.native
	var before: Dictionary = screen.mission.duplicate(true)
	_check(Power.quote(16,before)["ready"],"the leader of C16 can help")
	screen._apply(Power.ORDER)
	var struck: Array = _changed(before,screen.mission)
	_check(not struck.is_empty() and native.actions.combat_effects.size() == struck.size(),"each of those hit is shown: %s" % [struck])
	_check(_card(screen) != null and native.feedback.numbers_now().is_empty(),"first the card")
	var spent: float = await _card_time(screen)
	_check(spent > 1.2 and spent < 2.4,"which is brief: %.1f" % spent)
	await _pass(0.9)
	_check(not native.feedback.numbers_now().is_empty(),"then what it does is read on the map")
	await _pass(3.0)
	_check(not native.showing() and native._leaving.is_empty(),"and it is over")
	_check(screen.store.load(screen.checkpoint_path) == screen.mission and not screen.mission.has("steps"),"nothing of it is in the mission")
	screen.queue_free()
	await process_frame

# Played on the board of a skirmish, whose rival is resolved at once.
func _first_chapter() -> void:
	var screen: Control = load("res://scenes/CampaignChapter01.tscn").instantiate()
	screen.use_native_3d = true
	root.add_child(screen)
	await process_frame
	screen._start_fresh()
	if screen.shell.briefing_open():
		screen.shell.toggle_briefing()
	await _pass(0.1)
	var board: Control = screen.board
	var native: Native = screen.native_board
	_check(not native.showing(),"C01 begins still")
	var before: Dictionary = board.state.duplicate(true)
	screen._finish_turn()
	var walks: Array = board.motion_effects.duplicate()
	_check(board.state["faction"] == 0 and walks.size() > 1 and native.showing(),"the round of the rival is seen: %d" % walks.size())
	var last := 0.0
	for cue in walks:
		_check(cue["elapsed"] <= last and cue["duration"] <= 0.8,"one after another")
		last = cue["elapsed"]
	_check(walks[-1].has("receipt") and walks[-1]["elapsed"] < 0.0,"the sound of the last waits for it")
	for unit in before["units"]:
		var way: Array = walks.filter(func(cue): return cue["id"] == unit["id"])
		if not way.is_empty():
			var now: Array = board.state["units"].filter(func(other): return other["id"] == unit["id"])
			_check(way[0]["from"] == unit["pos"] and (now.is_empty() or way[0]["to"] == now[0]["pos"]),"%s goes from where it was to where it is" % unit["id"])
	await _pass(0.05)
	board._skip_waiting()
	_check(board.motion_effects.all(func(cue): return cue["elapsed"] >= 0.0 and (cue["elapsed"] >= cue["duration"] or not cue.has("receipt"))),"with the next order nobody is waited for")
	board.clear_show()
	native.forget()
	_check(not native.showing() and board.motion_effects.is_empty() and board.unit_headings.is_empty(),"another battle has nothing of this one")
	screen._finish_turn()
	await _pass(5.0)
	_check(not native.showing() and native._leaving.is_empty() and not board.motion_effects.any(func(cue): return cue.has("receipt")),"it ends by itself")
	screen.queue_free()
	await process_frame

func _academy() -> void:
	var screen: Control = load("res://scripts/ui/OrderPractice.gd").new()
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	screen.start(screen,false)
	var board: Control = screen.board
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.lesson = screen.COMBAT
	screen._reset()
	await _pass(0.1)
	_check(not board.ground.showing(),"a lesson begins still")
	for cell in [Vector2i(2,2),Vector2i(3,2)]: # It comes closer, and fires.
		board.cancel_selection()
		board.tap_tactical_cell(board.state["units"][0]["pos"])
		board.tap_tactical_cell(cell)
		board.confirm_pending_order()
		screen._refresh()
		_check(board.ground.showing(),"the order is seen: "+board.message)
		if cell.x == 2:
			await _pass(0.8)
	_check(board.combat_effects.size() == 1 and board.motion_effects.is_empty(),"its shot is seen")
	await _pass(0.45)
	_check(board.ground.feedback.numbers_now().size() == 1,"and what it cost is read")
	screen._reset()
	_check(not board.ground.showing() and board.combat_effects.is_empty() and not board.ground.feedback.busy(),"the lesson starts again without it")
	screen.queue_free()
	await process_frame

# --- the skirmish -------------------------------------------------------------
func _battle(leader: String, side: int, fog: bool, third: String = "apc") -> Control:
	var units := [Roles.make_unit("a",0,Vector2i(3,3),"line"),Roles.make_unit("b",0,Vector2i(3,5),"tank"),Roles.make_unit("c",0,Vector2i(0,0),third),
		Roles.make_unit("x",1,Vector2i(5,3),"line"),Roles.make_unit("y",1,Vector2i(5,5),"tank"),Roles.make_unit("z",1,Vector2i(9,7),"mlrs")]
	for unit in units:
		unit["hp"] -= 3
	var map := []
	for y in range(8):
		var row := []
		row.resize(10)
		row.fill("plain")
		map.append(row)
	var board := Touch.new()
	board.autosave_enabled = false
	root.add_child(board)
	board.set_process(false)
	board.ai_enabled = false
	board.state = Session.start(units,map,side,fog,false,true,true,false,"clear",false,true)
	board.state["visual_factions"] = {str(side):leader,str(1-side):"alianza_norte" if leader != "alianza_norte" else "pacto_escarlata"}
	board.state["economy"]["turn"] = 4+side
	board.state.erase("opening")
	if fog:
		board.state = Vision.update_exploration(board.state)
	return board

# The rival uses its power while this board plays its turn.
func _rival_power(board: Control, slowly: bool) -> Dictionary:
	var before: Dictionary = board.state
	var result: Dictionary = Orders.apply(before,{"kind":"power"})
	_check(result.get("valid",false),"the rival uses its power")
	board.ai_enabled = true
	board._ai_running = true
	board.ai_detailed = slowly
	board.state = result["state"]
	board._present_power(before,result.get("summary",""),true)
	return before

func _told(board: Control) -> Array:
	return (board.combat_effects+board.mend_effects).map(func(cue): return cue.get("target_id",cue.get("id")))

func _powers() -> void:
	for leader in ["legion_ambar","union_verde","sindicato_violeta","orden_onix","confederacion_solar","dominio_turquesa","alianza_norte","pacto_escarlata"]:
		var board: Control = _battle(leader,0,false)
		if leader == "pacto_escarlata": # It gives another order to who has fired.
			board.state["units"][1]["acted"] = true
			board.state["units"][1]["volley_spent"] = true
		var before: Dictionary = board.state.duplicate(true)
		_check(board.develop({"action":"power"}),leader+" uses its power: "+board.message)
		var changed := {}
		for unit in before["units"]:
			for now in board.state["units"]:
				if now["id"] == unit["id"] and now["hp"] != unit["hp"]:
					changed[unit["id"]] = now["hp"]-unit["hp"]
		var told: Array = _told(board)
		told.sort()
		var ids: Array = changed.keys()
		ids.sort()
		_check(told == ids,"%s everybody it touches is shown: %s and not %s" % [leader,told,ids])
		for effect in board.combat_effects:
			_check(effect["damage"] == -changed[effect["target_id"]] and effect["power"] == leader and effect["elapsed"] <= -Flash.BRIEF and not effect["destroyed"],leader+" what it costs, after the card")
		for mend in board.mend_effects:
			_check(mend["amount"] == changed[mend["id"]] and mend["elapsed"] == -Flash.BRIEF,leader+" what it mends, after the card")
		_check(board.mend_effects.filter(func(mend): return mend.has("sound")).size() == int(not board.mend_effects.is_empty()),leader+" is heard mending once")
		_check(not " 0" in board.message and not "+0" in board.message,"%s says nothing that did not happen: %s" % [leader,board.message])
		var spent: float = await _card_time(board)
		_check(spent < 2.4 if not told.is_empty() else spent > 2.4,"%s the card stays %.1f s" % [leader,spent])
		board.set_process(true)
		await _pass(0.9)
		_check(board.combat_effects.is_empty() == told.is_empty() or not told.is_empty(),leader+" goes on")
		await _pass(2.6)
		_check(board.combat_effects.is_empty() and board.mend_effects.is_empty(),leader+" it ends")
		board.free()
	# With fog only what is being watched is told, of either side.
	var board: Control = _battle("legion_ambar",0,true)
	var before: Dictionary = board.state.duplicate(true)
	board.develop({"action":"power"})
	for id in _told(board):
		_check(Vision.is_unit_visible(before,0,id),"%s was being watched" % id)
	_check(not "z" in _told(board),"nobody is hit out of sight")
	board.free()
	for leader in ["legion_ambar","union_verde"]:
		for slowly in [true,false]:
			board = _battle(leader,1,true)
			before = _rival_power(board,slowly)
			var told: Array = _told(board)
			for id in told:
				_check(Vision.is_unit_visible(before,0,id),"%s the rival does nothing out of sight: %s" % [leader,id])
			_check(not told.is_empty() and not "z" in told,"%s what the rival did is seen: %s" % [leader,told])
			for cue in board.combat_effects+board.mend_effects:
				_check(cue["elapsed"] <= -Flash.BRIEF if slowly else cue["elapsed"] > -0.8,leader+" at its pace")
			_check(is_equal_approx(board._power_pause,Flash.BRIEF+1.2 if slowly else 1.2),"%s its next order waits: %.1f" % [leader,board._power_pause])
			_check("rival" in (_card(board).effect as Label).text and not "·" in (_card(board).effect as Label).text,leader+" the card gives nothing away")
			board.free()
	await process_frame

# Without a shot: a craft with no fuel is damaged at the end of its turn.
func _end_of_turn() -> void:
	for left in [6,1]:
		var board: Control = _battle("alianza_norte",0,false,"fighter")
		board.state["units"][2]["fuel"] = 0
		board.state["units"][2]["hp"] = left
		board.ai_enabled = true
		board.set_ai_detailed(true)
		_check(board._carry({"kind":"end_turn"}).get("valid",false),"the turn can end")
		board.finish_turn()
		var told: Array = board.combat_effects
		_check(told.size() == 1 and told[0]["target_id"] == "c" and told[0]["note"] == Show.STRANDED and told[0]["elapsed"] == 0.0,"who has no fuel is seen losing life: %s" % [told])
		_check(told.size() == 1 and told[0]["destroyed"] == (left == 1),"or falling")
		board.free()
	await process_frame

# The first message of each chapter used to cover half of the map, empty.
func _radio() -> void:
	for big in [0,2]:
		load("res://scripts/ui/BattleViewMode.gd").set_interface_size(big)
		var opened: Array = await _at(12,0)
		var shell: Control = opened[0].shell
		for order in _routes()[12]:
			if shell.radio_card.visible:
				break
			opened[0]._apply(_shift(order,Maps.origin(opened[0].mission)))
		_check(shell.radio_card.visible and not shell.radio_text.text.is_empty(),"the radio speaks")
		var lines: int = shell.radio_text.get_line_count()
		var line: float = shell.radio_text.get_line_height()
		_check(shell.radio_card.size.y < (lines+1)*line+40.0 and shell.radio_card.size.y < shell.size.y*0.5,"its card is as tall as what it says: %s for %d lines of %s" % [shell.radio_card.size,lines,line])
		opened[0].queue_free()
		await process_frame
	load("res://scripts/ui/BattleViewMode.gd").set_interface_size(0)
