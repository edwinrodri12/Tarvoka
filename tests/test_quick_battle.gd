extends SceneTree

# The golden button of the cover: a player without a battle gets a whole one
# with one touch, never the bare board the game has behind its menus.
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const AUTO := "user://tarvoka_autosave_v1.json"
var checks := 0
var failed := 0

func _check(right: bool, what: String) -> void:
	checks += 1
	if not right:
		failed += 1
		printerr("QUICK: ",what)

func _initialize() -> void:
	call_deferred("_run")

func _open() -> Control:
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	main._default_live_3d = false # Its drawing is not what is checked here.
	for i in 6:
		await process_frame
	return main

func _close(main: Control) -> void:
	main.queue_free()
	for i in 6:
		await process_frame

func _run() -> void:
	if FileAccess.file_exists(AUTO):
		printerr("QUICK: needs an empty profile")
		quit(1)
		return
	root.size = Vector2i(1544,720)
	# Tests and captures keep what they had.
	var main := await _open()
	_check(main.home_menu.battle_waiting,"scripts go on as before")
	await _close(main)
	ViewMode.play_as_player()
	ViewMode.plain_battle = true
	main = await _open()
	_check(main.home_menu.battle_waiting,"and so does the package of the emulator")
	await _close(main)
	ViewMode.plain_battle = false

	main = await _open()
	main._show_home_menu()
	var button: Button = main.home_menu.primary_buttons["Continuar"]
	_check(not main.home_menu.battle_waiting and button.text == "BATALLA RÁPIDA","nothing to continue in a new game")
	button.pressed.emit()
	for i in 4:
		await process_frame
	var state: Dictionary = main.board.state
	_check(not main.home_menu.visible and not main.skirmish_setup.visible and not main.new_game_dialog.visible,"straight to the battle")
	_check(main.board.modern_roster and state.has("economy"),"with its whole army and buildings")
	_check(state["economy"]["sites"].size() >= 8,"buildings to take")
	_check(Vector2i(state["terrain"][0].size(),state["terrain"].size()) == Vector2i(16,12),"not too big for a quick one")
	_check(state.get("round_limit") == 25,"and with an end in sight")
	_check(main.board.ai_enabled and state["winner"] == -1 and state["faction"] == 0,"the player begins")
	main._show_home_menu()
	_check(main.home_menu.battle_waiting and button.text == "CONTINUAR OPERACIÓN","now there is one to continue")
	var before: int = hash(main.board.state)
	button.pressed.emit()
	for i in 4:
		await process_frame
	_check(hash(main.board.state) == before,"the same battle goes on")
	main.board.state["winner"] = 0
	main._show_home_menu()
	_check(button.text == "BATALLA RÁPIDA","a finished one is not waiting")
	await _close(main)
	if failed == 0:
		print("PASS quick battle: ",checks," checks")
	quit(1 if failed > 0 else 0)