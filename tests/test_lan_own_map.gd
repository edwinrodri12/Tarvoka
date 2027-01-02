extends SceneTree
# A Wi-Fi duel on a map drawn by its player, from the menus. The rival is a
# second board of this same computer, joined by a real socket: it is not a
# test between two phones.
const MainScene = preload("res://scenes/Main.tscn")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Match = preload("res://scripts/lan/LanMatch.gd")
const View = preload("res://scripts/lan/LanView.gd")
const Driver = preload("res://tests/support/LanDriver.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Map = preload("res://scripts/community/PlayerMap.gd")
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
	for i in 120: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHEET_OUT")+"/"+name+".png")

func _draw(tool: RefCounted, format: String, fog: bool) -> void:
	tool.open(Map.blank(Vector2i(24,18)))
	tool.set_match(format)
	_check(tool.random_ground(777,"desert") and tool.automatic_bases(),"a map to play")
	tool.data["title"] = "Paso del halcón"
	tool.data["fog"] = fog
	if format.is_empty():
		var free: Array = []
		for y in range(18):
			for x in range(24):
				if tool.data["terrain"][y][x] == "plain" and tool.site_at(Vector2i(x,y)).is_empty() and tool.units_at(Vector2i(x,y)).is_empty():
					free.append(Vector2i(x,y))
		tool.data["signals"] = [{"x":free[free.size()/2].x,"y":free[free.size()/2].y}]

func _run() -> void:
	Mode.play_as_player()
	Engine.time_scale = 8.0
	var main: Control = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	_check(main.board._write_autosave(),"a battle of one's own")
	var own := Codec.encode(main.board.state)
	for fog in [false,true]:
		main._show_home_menu()
		main.home_menu.primary_buttons["Online"].pressed.emit()
		main.lan_screen.create_button.pressed.emit()
		var setup: Control = main.skirmish_setup
		_check(setup.editor_button.is_visible_in_tree() and setup.editor_button.text == "JUGAR EN UN MAPA PROPIO","the own map is offered")
		setup.editor_button.pressed.emit()
		var tool: Control = setup.map_editor
		_check(tool != null and tool.is_visible_in_tree(),"the editor opens")
		_draw(tool.editor,"2v2",fog)
		tool.play_button.pressed.emit()
		_check(main.lan_match != null and main.lan_screen.page == "lobby" and main.lan_match.seats.size() == 4,"four commands open a table with four seats")
		main.lan_screen.leave_button.pressed.emit()
		_check(main.lan_match == null and Codec.encode(main.board.state) == own,"cancelling brings back the battle of one's own")
		main.lan_screen.create_button.pressed.emit()
		setup.editor_button.pressed.emit()
		tool = setup.map_editor
		_draw(tool.editor,"",fog)
		await _photo("lan_own_editor")
		tool.play_button.pressed.emit()
		_check(main.lan_match != null and main.lan_match.hosting and main.lan_screen.page == "waiting","the duel waits with its code: %s" % tool._status.text if is_instance_valid(tool) else "")
		if main.lan_match == null:
			break
		await process_frame
		_check(main.board.state["terrain"].size() == 18 and main.board.state["control"]["nodes"].size() == 1 and main.board.state.has("camp_rules"),"the map with its antenna and camps")
		var place := Match.Code.read(main.lan_match.code)
		var rival := Match.new()
		root.add_child(rival)
		rival.while_waiting = func(): main.lan_match.tick(Time.get_ticks_msec())
		rival.join(Match.Code.write("127.0.0.1",place["port"],place["secret"]))
		_check(await _until(func(): return rival.arrived),"the rival arrives")
		var other := Board.new()
		other.size = Vector2(800,600)
		other.position.x = 4000.0 # Out of the picture: it is the other phone.
		root.add_child(other)
		other.play_remote(rival,rival.view)
		_check(other.state["terrain"] == main.board.state["terrain"] and other.state["control"]["nodes"].size() == 1,"the rival receives the same map")
		_check(await _until(func(): return not main.lan_screen.visible),"the battle opens")
		await _photo("lan_own_battle")
		for turn in 6:
			# The real battle says whose turn it is: the board shows it a little later.
			var side: int = main.lan_match._state["faction"]
			var mine: Control = main.board if side == 0 else other
			if not await _until(func(): return mine._may_command() and not mine._ai_running):
				_check(false,"turn %d never came" % turn)
				break
			for i in 12:
				if not Driver.decide(mine): break
				await process_frame
			mine.selected_id = ""
			mine.finish_turn()
			_check(await _until(func(): return main.lan_match._state["winner"] != -1 or main.lan_match._state["faction"] != side),"turn %d passes" % turn)
			_check(await _until(func(): return View.guest_state(main.lan_match._state) == other.state and Codec.encode(main.lan_match._state) == Codec.encode(main.board.state)),"the same battle in both, turn %d" % turn)
		main._show_home_menu()
		main.lan_screen.leave_button.pressed.emit()
		_check(main.lan_match == null and Codec.encode(main.board.state) == own and main.board.autosave_enabled,"the battle of one's own returns")
		other.stop_remote()
		rival.leave()
		other.free()
		rival.free()
	main._close_lan_screen()
	main._prepare_skirmish()
	_check(main.skirmish_setup.editor_button.text == "CREA TU PROPIO MAPA EN 3D","the skirmish keeps its words")
	main.free()
	print("%s lan own map: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)