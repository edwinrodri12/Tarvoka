extends SceneTree
# A duel cut short by Android is taken up again from the menus. The first
# game is dropped without a word, as Android does; the rival is a second
# board of this same computer, joined by a real socket.
const MainScene = preload("res://scenes/Main.tscn")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Match = preload("res://scripts/lan/LanMatch.gd")
const View = preload("res://scripts/lan/LanView.gd")
const Driver = preload("res://tests/support/LanDriver.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
var checks := 0
var failures := 0

func _check(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL "+what)

func _initialize() -> void:
	call_deferred("_run")

func _until(done: Callable, limit: int = 30000) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec()-start < limit:
		if done.call():
			return true
		await process_frame
	return done.call()

func _photo(name: String) -> void:
	if OS.get_environment("SHEET_OUT").is_empty() or DisplayServer.get_name() == "headless": return
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHEET_OUT")+"/"+name+".png")

func _open_game() -> Control:
	var main: Control = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main._show_home_menu()
	main.home_menu.primary_buttons["Online"].pressed.emit()
	return main

func _run() -> void:
	Mode.play_as_player()
	Engine.time_scale = 8.0
	var main: Control = await _open_game()
	_check(not main.lan_screen.restore_button.visible,"nothing pending at first")
	_check(main.board._write_autosave(),"a battle of one's own")
	var own := Codec.encode(main.board.state)
	main.lan_screen.create_button.pressed.emit()
	main.skirmish_setup.start_button.pressed.emit()
	_check(main.lan_match != null and main.lan_match.hosting,"a duel is created")
	var code: String = main.lan_match.code
	var place := Match.Code.read(code)
	var rival := Match.new()
	root.add_child(rival)
	rival.join(Match.Code.write("127.0.0.1",place["port"],place["secret"]))
	_check(await _until(func(): return rival.arrived),"the rival arrives")
	var other := Board.new()
	other.size = Vector2(800,600)
	root.add_child(other)
	other.play_remote(rival,rival.view)
	if main.board.state["faction"] == 0:
		_check(await _until(func(): return main.board._may_command()),"this phone opens")
		for i in 4: Driver.decide(main.board)
	var spent := Time.get_ticks_usec()
	main.lan_match._keep()
	print("KEEP ",(Time.get_ticks_usec()-spent)/1000.0," ms")
	var truth := Codec.encode(main.lan_match._state)
	main.lan_match._server.stop()
	main.lan_match._phones[0]["link"].close()
	main.free()
	_check(await _until(func(): return not rival.connected),"the rival notices")

	main = await _open_game()
	_check(Codec.encode(main.board.state) == own,"the battle of one's own is intact")
	_check(main.lan_screen.restore_button.visible,"the pending duel is offered")
	await _photo("lan_pending")
	main.lan_screen.restore_button.pressed.emit()
	_check(main.lan_match != null and main.lan_screen.page == "waiting" and main.lan_match.code == code,"same code")
	_check(Codec.encode(main.board.state) == truth,"the board is where it was")
	await _photo("lan_waiting")
	_check(await _until(func(): return rival.connected and main.lan_match.connected),"the rival comes back alone")
	_check(await _until(func(): return not main.lan_screen.visible),"and the battle opens")
	_check(await _until(func(): return View.guest_state(main.board.state) == other.state),"the same battle in both")
	await _photo("lan_back")
	main._show_home_menu()
	main.lan_screen.leave_button.pressed.emit()
	_check(main.lan_match == null and not main.lan_screen.restore_button.visible,"leaving on purpose ends it")
	_check(Codec.encode(main.board.state) == own,"the battle of one's own returns")
	other.stop_remote()
	rival.leave()
	other.free()
	rival.free()
	main.free()
	print("%s lan restore menu: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)