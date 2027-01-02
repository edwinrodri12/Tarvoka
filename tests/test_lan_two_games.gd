extends SceneTree

# Two whole games in two separate processes of this computer: one creates the
# match from its menus, the other types the code. Everything travels through
# real sockets. It is not a test between two phones.
const MainScene = preload("res://scenes/Main.tscn")
const Driver = preload("res://tests/support/LanDriver.gd")
const View = preload("res://scripts/lan/LanView.gd")
const SAVE := "user://tarvoka_autosave_v1.json"
const TURNS := 6
var failures := 0
var who := "HOST"

func _check(value: bool, what: String) -> void:
	if not value:
		failures += 1
		push_error("FAIL %s %s" % [who,what])

func _initialize() -> void:
	call_deferred("_run")

func _until(done: Callable, limit: int) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec()-start < limit:
		if done.call():
			return true
		await process_frame
	return done.call()

func _mark(name: String, text: String) -> void:
	var file := FileAccess.open("user://"+name+".tmp",FileAccess.WRITE)
	file.store_string(text)
	file.close()
	DirAccess.rename_absolute("user://"+name+".tmp","user://"+name)

func _run() -> void:
	Engine.time_scale = 8.0
	var args := OS.get_cmdline_user_args()
	var guest := args.size() == 2 and args[0] == "--guest"
	who = "GUEST" if guest else "HOST"
	for name in ["host_end","guest_end"]:
		if not guest and FileAccess.file_exists("user://"+name):
			DirAccess.remove_absolute("user://"+name)
	var main: Control = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	if not guest:
		_check(main.board._write_autosave(),"a battle saved from before")
	var before: Dictionary = main.board.state.duplicate(true)
	var saved := FileAccess.get_file_as_string(SAVE)
	main._show_home_menu()
	var option: Button = main.home_menu.primary_buttons["Online"]
	_check(not option.disabled,"the option is open")
	option.pressed.emit()
	_check(main.lan_screen.visible and main.lan_screen.page == "start","the screen opens")
	var child := -1
	if guest:
		main.lan_screen.code_field.text = "ZZZZZ"
		main.lan_screen.join_button.pressed.emit()
		_check(main.lan_match == null and main.lan_screen.page == "start","a bad code is explained")
		main.lan_screen.code_field.text = args[1]
		main.lan_screen.join_button.pressed.emit()
		_check(await _until(func(): return main.lan_match != null and main.lan_match.arrived,20000),"enters with the code")
	else:
		main.lan_screen.create_button.pressed.emit()
		_check(main.skirmish_setup.visible and not main.skirmish_setup.people_picker.get_parent().visible,"rules for several phones")
		main.skirmish_setup.start_button.pressed.emit()
		_check(main.lan_match != null and main.lan_screen.page == "waiting" and main.lan_screen.code_label.text.length() == 11,"shows its code")
		if main.lan_match != null:
			var screen: Array = ["--headless"] if DisplayServer.get_name() == "headless" else []
			child = OS.create_process(OS.get_executable_path(),screen+["--path",ProjectSettings.globalize_path("res://"),"-s","res://tests/test_lan_two_games.gd","--","--guest",main.lan_screen.code_label.text])
			_check(await _until(func(): return main.lan_match.arrived,60000),"the other game arrives")
	if failures == 0:
		await _play(main,guest)
	var other := "user://"+("host_end" if guest else "guest_end")
	_mark("guest_end" if guest else "host_end",var_to_str(main.board.state if guest else View.guest_state(main.board.state)))
	_check(await _until(func(): return FileAccess.file_exists(other),30000),"the other game finishes")
	if FileAccess.file_exists(other):
		_check(FileAccess.get_file_as_string(other) == FileAccess.get_file_as_string("user://"+("guest_end" if guest else "host_end")),"both end with the same battle")
	if main.lan_match != null:
		main._show_home_menu()
		_check(main.lan_screen.visible and main.lan_screen.page == "playing","the menu asks before leaving")
		main.lan_screen.leave_button.pressed.emit()
	_check(main.lan_match == null and main.board.remote == null and main.board.autosave_enabled,"back to normal")
	_check(not saved.is_empty() and FileAccess.get_file_as_string(SAVE) == saved,"the saved battle was never written over")
	_check(main.board.state == before,"the battle from before returns")
	if not guest:
		await _until(func(): return child < 0 or not OS.is_process_running(child),20000)
		_check(child < 0 or OS.get_process_exit_code(child) == 0,"the other game ends well")
		if child >= 0 and OS.is_process_running(child):
			OS.kill(child)
	if failures == 0:
		print("PASS lan two games %s: menus, code, %d turns, same battle in both and the saved one untouched" % [who,TURNS])
	main.free()
	quit(1 if failures else 0)

func _play(main: Control, guest: bool) -> void:
	var board: Control = main.board
	_check(not main.lan_screen.visible and board.ai_enabled and not board.autosave_enabled,"the battle opens on its own")
	var turns := 0
	var orders := 0
	while turns < TURNS/2 and board.state["winner"] == -1:
		if not await _until(func(): return board.state["winner"] != -1 or (board._may_command() and not board._ai_running),60000):
			_check(false,"turn %d never came: %s" % [turns,main.lan_match.status()])
			return
		var limit := 30
		while limit > 0 and board.state["winner"] == -1 and Driver.decide(board):
			limit -= 1
			orders += 1
			await process_frame
		board.selected_id = ""
		board.finish_turn()
		turns += 1
	_check(orders > 3,"orders %d" % orders)
	# Red opens nothing here: wait for the last turn of the rival, if any.
	await _until(func(): return not main.lan_match.has_step() and not board._ai_running and (guest or board.state["faction"] == 0),30000)