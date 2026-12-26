extends SceneTree
# Teams over Wi-Fi from the menus of the first phone: format, table with its
# seats, start, somebody away and the computer in their place. The others are
# boards of this same computer, joined by real sockets.
const MainScene = preload("res://scenes/Main.tscn")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Match = preload("res://scripts/lan/LanMatch.gd")
const LanScreen = preload("res://scripts/ui/LanScreen.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Driver = preload("res://tests/support/LanDriver.gd")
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

func _until(done: Callable, limit: int = 60000) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec()-start < limit:
		if done.call():
			return true
		await process_frame
	return done.call()

func _photo(name: String, frames: int = 20) -> void:
	if OS.get_environment("SHEET_OUT").is_empty() or DisplayServer.get_name() == "headless": return
	for i in frames: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHEET_OUT")+"/"+name+".png")

func _run() -> void:
	Mode.play_as_player()
	Engine.time_scale = 8.0
	var main: Control = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.board._write_autosave()
	var own := Codec.encode(main.board.state)
	main._show_home_menu()
	main.home_menu.primary_buttons["Online"].pressed.emit()
	await _photo("team_0_online")
	main.lan_screen.create_button.pressed.emit()
	var setup: Control = main.skirmish_setup
	setup.select_format("2v2")
	setup._changed(true)
	_check(setup._format == "2v2" and not setup.people_picker.get_parent().visible,"two against two over Wi-Fi")
	_check(setup.summary.text.contains("una persona o la IA"),"the summary tells who plays")
	setup.level_picker.buttons[2].pressed.emit()
	await _photo("team_1_setup")
	setup.start_button.pressed.emit()
	_check(main.lan_match != null and main.lan_screen.page == "lobby","the table opens")
	var place := Match.Code.read(main.lan_match.code)
	var link := Match.new()
	link.phone = "00000000000000aa"
	root.add_child(link)
	link.while_waiting = func(): main.lan_match.tick(Time.get_ticks_msec())
	link.join(Match.Code.write("127.0.0.1",place["port"],place["secret"]))
	_check(await _until(func(): return link.command == 1),"somebody comes in")
	var theirs := LanScreen.new()
	theirs.theme = main.theme
	root.add_child(theirs)
	theirs.show_match("lobby","",link.status())
	theirs.show_seats(link.seats,link.command,false)
	theirs.show()
	_check(theirs.find_child("Puesto3",true,false).text.ends_with("· Veterano") or theirs.find_child("Puesto2",true,false).text.ends_with("· Veterano"),"whoever comes in reads how well the computer plays")
	await _photo("team_2_guest")
	theirs.seat_requested.connect(func(c): link.choose(c))
	theirs.find_child("Puesto2",true,false).pressed.emit()
	_check(await _until(func(): return link.command == 2),"and chooses to be an ally")
	theirs.free()
	await process_frame
	await _photo("team_3_table")
	var mine: Button = main.lan_screen.find_child("Puesto0",true,false)
	_check(mine != null and mine.text.ends_with("Tú") and main.lan_screen.begin_button.is_visible_in_tree(),"one's own seat and the start")
	_check(main.lan_screen.find_child("Puesto1",true,false).text.ends_with("lo llevará la IA · Veterano"),"the computer at the level of the room")
	_check(main.lan_screen.begin_button.get_global_rect().end.y <= root.get_visible_rect().size.y,"the start fits on the screen")
	main.lan_screen.begin_button.pressed.emit()
	_check(await _until(func(): return link.arrived),"the battle begins for both")
	var other := Board.new()
	other.size = Vector2(800,600)
	other.position.x = 4000.0
	root.add_child(other)
	other.play_remote(link,link.view)
	_check(not main.lan_screen.visible and main.board._may_command(),"the first phone opens")
	_check(DisplayServer.get_name() == "headless" or await _until(func(): return is_instance_valid(main.battle_3d_view) and main.battle_3d_view.visible),"in 3D")
	for i in 6:
		Driver.decide(main.board)
		await process_frame
	main.board.selected_id = ""
	await _photo("team_4_battle",150)
	main.board.finish_turn()
	_check(await _until(func(): return other._may_command() and not other._ai_running),"after the computer it is the ally's turn")
	_check(await _until(func(): return main.battle_3d_view.immersive_hud.turn_label.text == "TURNO ALIADO" and main.battle_3d_view.immersive_hud.end_turn_button.disabled,5000),"the screen says whose turn it is: %s" % main.battle_3d_view.immersive_hud.turn_label.text)
	await _photo("team_5_ally")
	link._link.close()
	link.set_process(false)
	_check(await _until(func(): return main._lan_notice.visible and main._lan_relief.visible),"the absence is announced")
	await _photo("team_6_away")
	main._lan_relief.pressed.emit()
	_check(await _until(func(): return main.board._may_command() and not main.board._ai_running),"the computer plays and the turn comes back")
	_check(not main._lan_notice.visible,"nobody is missed any more")
	main._show_home_menu()
	_check(main.lan_screen.visible and main.lan_screen.page == "playing","the match menu")
	_check(main.lan_screen.find_child("Puesto2",true,false).text.contains("juega la IA"),"the table says who covers the absent one")
	await _photo("team_7_menu")
	main.lan_screen.leave_button.pressed.emit()
	_check(main.lan_match == null and Codec.encode(main.board.state) == own,"the battle of one's own returns")
	other.stop_remote()
	link.leave()
	other.free()
	link.free()
	main.free()
	print("%s lan team menu: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)