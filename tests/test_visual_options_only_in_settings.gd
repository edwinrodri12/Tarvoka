extends SceneTree

# Edwin (24-dic): no way to change the game to 2D on any game screen, and what
# only changes how it looks is chosen in the settings, never over the map.
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const FORBIDDEN := ["2D","3D","ISO","VISTA","RADAR","RANGO","ALCANCE","FPS","COMPLETA","MAPA","GIRAR","↻","ZOOM","+","−","ACERCAR"]
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _frames(count: int) -> void:
	for i in count:
		await process_frame

func _buttons(node: Node, found: Array[Button]) -> Array[Button]:
	for child in node.get_children():
		if child is Button and child.is_visible_in_tree():
			found.append(child)
		_buttons(child, found)
	return found

func _only_game_actions(screen: Node, label: String) -> void:
	for button in _buttons(screen, []):
		for word in FORBIDDEN:
			var text: String = button.text.to_upper()
			_check(not (text == word or (word.length() > 1 and text.split(" ").has(word))), "%s: '%s' is over the map" % [label, button.text])

func _wait_3d(main: Control, label: String) -> void:
	for i in 400:
		await process_frame
		if main._live_3d_covers_board():
			break
	_check(main._live_3d_covers_board(), label)

func _run() -> void:
	Mode.reload()
	root.size = Vector2i(1544, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	main._default_live_3d = true
	root.add_child(main)
	await _frames(6)
	var board = main.board
	board.ai_enabled = false
	board.autosave_enabled = false
	board.new_game(0, false, true, false, false, true, false, 0, 0, Vector2i(10, 8))
	main._continue_from_home()
	await _wait_3d(main, "a battle opens in 3D")
	_check(is_zero_approx(main.main_layout.modulate.a) and is_zero_approx(main.battle_hud_overlay.modulate.a), "the flat board is never drawn")
	var view = main.battle_3d_view
	for full in [false, true]:
		Mode.set_full_screen(full)
		view.apply_view_options()
		await _frames(2)
		_check(view.map_only() == full, "full screen follows the setting")
		_only_game_actions(view, "battle, full screen %s" % full)
		if OS.has_environment("SHEET_OUT"):
			await _frames(6)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("SHEET_OUT") + "/batalla_%s.png" % ("completa" if full else "paneles"))
	# Back opens the menu, and closing it returns to 3D.
	main._route_system_back()
	await _frames(3)
	_check(main.command_menu.visible, "Back opens the menu")
	main.command_menu.open_for(board, "Ajustes")
	await _frames(3)
	if OS.has_environment("SHEET_OUT"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHEET_OUT") + "/ajustes_en_batalla.png")
	var options: Dictionary = main.command_menu.settings_buttons
	for key in ["full_screen", "minimap", "ranges", "battery", "fps", "ai_speed"]:
		_check(options.has(key) and options[key].is_visible_in_tree(), "in-battle setting " + key)
	_check(main.command_menu.graphics_buttons.size() == 4, "in-battle graphics options")
	options["ranges"].pressed.emit()
	options["fps"].pressed.emit()
	options["full_screen"].pressed.emit()
	main._close_command_menu()
	await _wait_3d(main, "closing the menu returns to 3D")
	_check(not view.map_only() and not view._ranges_visible and view.city_perf_probe.visible, "the settings changed the view")
	Mode.set_ranges(true)
	Mode.set_fps(false)
	view.apply_view_options()
	_check(view._ranges_visible and not view.city_perf_probe.visible, "and change it back")
	# A finished battle is also looked at in 3D.
	board.state["winner"] = 0
	main._open_results_screen()
	await _frames(3)
	if main.results_panel.visible:
		_check(not main._live_3d_covers_board(), "the report is over the battle")
		main._close_results_screen()
		await _wait_3d(main, "the finished field is shown in 3D")
	main._show_home_menu()
	await _frames(3)
	_check(not main._live_3d_covers_board(), "home closes the battle")
	main.queue_free()
	await _frames(3)
	for chapter in [1, 2, 3, 4, 5, 6, 7, 8, 20, 30, 50]:
		var screen: Control = load("res://scenes/CampaignChapter%02d.tscn" % chapter).instantiate()
		root.add_child(screen)
		await _frames(3)
		_only_game_actions(screen, "chapter %d" % chapter)
		screen.shell.open_settings()
		await _frames(1)
		_check(screen.shell.settings.setting_buttons["full_screen"].is_visible_in_tree(), "chapter %d: view in the settings" % chapter)
		_check(not screen.shell.settings.setting_buttons["ranges"].is_visible_in_tree(), "chapter %d: no skirmish options" % chapter)
		screen.queue_free()
		await _frames(2)
	print("%s visual options only in settings: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(mini(failures, 1))