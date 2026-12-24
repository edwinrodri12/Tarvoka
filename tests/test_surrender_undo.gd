extends SceneTree
# Giving a battle up and taking back the last move (24-dic).
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Results = preload("res://scripts/ui/ResultsData.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Main = preload("res://scenes/Main.tscn")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SURRENDER/UNDO: "+what)

func _rules() -> void:
	for economy in [false,true]:
		for fog in [false,true]:
			var board = Board.new()
			root.add_child(board)
			board.new_game(0,true,fog,false,economy,economy,economy,0,0,Vector2i(16,12) if economy else Vector2i(10,8))
			var state: Dictionary = board.state
			var given: Dictionary = Session.surrender(state)
			_check(given["valid"] and given["state"]["winner"] == 1-state["faction"],"surrender ends the battle")
			_check(state["winner"] == -1 and not state.has("surrendered"),"the first board is untouched")
			var again: Dictionary = Codec.decode(Codec.encode(given["state"]))
			_check(again == given["state"],"a battle given up can be saved")
			var facts: Dictionary = Results.report(again)
			_check(facts["valid"] and facts["cause"] == "Victoria por rendición","the report says why")
			_check(Results.banner(again,state["faction"])["detail"].begins_with("Te has rendido."),"the loser reads it")
			_check(not Session.surrender(given["state"])["valid"],"only once")
			for lie in [{"surrendered":2},{"surrendered":1-state["faction"]},{"winner":-1}]:
				var forged: Dictionary = given["state"].duplicate(true)
				forged.merge(lie,true)
				_check(Codec.encode(forged).is_empty(),"forged save refused %s" % lie)
			board.queue_free()

func _move_somewhere(board: Control) -> Dictionary:
	for unit in board.state["units"]:
		if unit["faction"] != board.state["faction"] or unit["hp"] <= 0:
			continue
		var moves: Dictionary = Hints.for_unit(board.state,unit["id"])["moves"]
		if moves.is_empty():
			continue
		board.selected_id = unit["id"]
		if board._commit_order({"unit_id":unit["id"],"cell":moves.keys().back(),"kind":"move"}):
			return unit
	return {}

func _undo() -> void:
	var board = Board.new()
	root.add_child(board)
	board.ai_enabled = true
	board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(16,12))
	_check(not board.can_undo_move() and not board.undo_move(),"nothing to take back at the start")
	var before: Dictionary = board.state.duplicate(true)
	var unit: Dictionary = _move_somewhere(board)
	_check(not unit.is_empty() and board.state != before,"a unit moved")
	_check(board.can_undo_move(),"the move can be taken back")
	_check(board.undo_move() and board.state == before,"everything is as it was")
	_check(board.selected_id == unit["id"] and board.motion_effects.is_empty(),"the unit is in hand again, without a ghost")
	_check(not board.can_undo_move() and not board.undo_move(),"only one step")
	_check(Session.move(board.state,unit["id"],Hints.for_unit(board.state,unit["id"])["moves"].keys()[0])["valid"],"it may move again")
	_move_somewhere(board)
	board.cancel_selection()
	board.finish_turn()
	_check(not board.can_undo_move(),"never across a turn")
	board.queue_free()
	# Under fog a step that uncovers ground stays.
	var dark = Board.new()
	root.add_child(dark)
	dark.new_game(0,true,true,false,true,true,true,0,0,Vector2i(16,12))
	var side: int = dark.state["faction"]
	var refused := 0
	for index in range(dark.state["units"].size()):
		var seen: Dictionary = Session.Visibility.visible_cells(dark.state,side)
		var walker: Dictionary = dark.state["units"][index]
		if walker["faction"] != side or walker["hp"] <= 0:
			continue
		var moves: Dictionary = Hints.for_unit(dark.state,walker["id"])["moves"]
		if moves.is_empty():
			continue
		dark.selected_id = walker["id"]
		var cells: Array = moves.keys() # Alternate between an advance and a step back.
		cells.sort_custom(func(a, b): return a.x > b.x)
		if not dark._commit_order({"unit_id":walker["id"],"cell":cells[0] if index%2 == 0 else cells[-1],"kind":"move"}):
			continue
		var fresh: bool = Session.Visibility.visible_cells(dark.state,side).keys().any(func(cell): return not seen.has(cell))
		_check(dark.can_undo_move() != fresh,"fog: %s uncovered ground %s" % [walker["id"],fresh])
		refused += int(fresh)
	_check(refused > 0,"some steps uncover ground")
	dark.queue_free()

func _screen() -> void:
	var main = Main.instantiate()
	root.add_child(main)
	for i in range(8):
		await process_frame
	main.board.autosave_enabled = false
	main.home_menu.hide()
	main.board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(16,12))
	main._open_command_menu()
	await process_frame
	var menu: Control = main.command_menu
	var button: Button = menu.command_buttons["surrender"]
	_check(menu.visible and not button.disabled and not button.text.contains("DISPONIBLE"),"the button works")
	button.pressed.emit()
	await process_frame
	_check(menu.surrender_confirm_dialog.visible,"it asks first")
	menu.surrender_confirm_dialog.get_cancel_button().pressed.emit()
	await process_frame
	menu.surrender_confirm_dialog.confirmed.emit()
	_check(main.board.state["winner"] == -1,"a cancelled question decides nothing")
	button.pressed.emit()
	await process_frame
	menu.surrender_confirm_dialog.get_ok_button().pressed.emit()
	for i in range(6):
		await process_frame
	_check(main.board.state["winner"] == 1 and main.board.state["surrendered"] == 0,"the battle is given up")
	_check(main.results_panel.visible and main.results_panel.cause_label.text.contains("rendición"),"the results open")
	main.queue_free()
	await process_frame

func _run() -> void:
	_rules()
	_undo()
	await _screen()
	print("PASS surrender and undo: %d checks" % checks if failures == 0 and checks > 45 else "FAIL surrender and undo: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)