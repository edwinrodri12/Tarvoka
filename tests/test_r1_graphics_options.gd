extends SceneTree

# R1 #1857: individual graphics options (shadows, 3D resolution, edge
# smoothing, animated rain/snow) requested by Edwin.
# - Defaults reproduce the previous behaviour; values persist in their own
#   versioned file and invalid files fall back to defaults.
# - The real settings screen toggles each option; the live 3D battle applies
#   it without rebuilding (sun shadow, MSAA, native framebuffer, particles).
# - Switching shadows off really removes the extra light pass (OpenGL).
# - Battle state never changes.
const Prefs = preload("res://scripts/ui/GraphicsPreferences.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 GRAPHICS: " + label)

func _initialize() -> void:
	call_deferred("_run")

func _color_draws(view: Control) -> int:
	var rid: RID = view.preview.get_viewport_rid()
	return RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _sun(view: Control) -> DirectionalLight3D:
	var lights: Array = view.preview.find_children("*", "DirectionalLight3D", true, false)
	return lights[0] if not lights.is_empty() else null

func _run() -> void:
	# Isolated user directory: never touch a player's preferences.
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name",
		"tarvoka-test-graphics-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
	var data_dir := OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(data_dir)
	Prefs.reload()
	var path := "user://tarvoka_graphics_preferences_test.cfg"
	check(Prefs.load_config(path) == Prefs.defaults(), "missing file gives defaults")
	for key in Prefs.FIELDS:
		check(Prefs.defaults()[key] == true, "default keeps previous behaviour: " + key)
	var stored := {"shadows": false, "native_resolution": false, "antialiasing": true, "weather_effects": false}
	check(Prefs.save_config(stored, path), "save")
	check(Prefs.load_config(path) == stored, "round trip")
	check(not Prefs.save_config({"shadows": 1, "native_resolution": true, "antialiasing": true, "weather_effects": true}, path), "non-bool refused")
	check(not Prefs.save_config({"shadows": true}, path), "missing field refused")
	check(Prefs.load_config(path) == stored, "refused save keeps file")
	var bad := ConfigFile.new()
	bad.set_value("graphics", "version", "1")
	bad.set_value("graphics", "shadows", false)
	bad.save(path)
	check(Prefs.load_config(path) == Prefs.defaults(), "malformed version gives defaults")
	bad.set_value("graphics", "version", Prefs.VERSION)
	bad.set_value("graphics", "shadows", "no")
	bad.save(path)
	check(Prefs.load_config(path)["shadows"] == true, "non-bool value ignored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.ai_enabled = false
	board.autosave_enabled = false
	board.new_game(1, true, true, false, true, false, false, 0, 0, Vector2i(10, 8), {}, Weather.RAIN, true, Biomes.URBAN)
	var before: Dictionary = board.state.duplicate(true)
	# Same profile as a phone: Main enables high quality on mobile.
	main._default_high_quality_3d = true
	main._continue_from_home()
	main._open_battle_3d()
	await _frames(6)
	var view: Control = main.battle_3d_view
	var sun: DirectionalLight3D = _sun(view)
	var fx = view._climate
	check(view != null and view.visible and sun != null and fx != null, "live 3D battle with rain")
	check(view._high_quality_live, "high-quality profile active")
	check(sun.shadow_enabled, "default: sun shadow on")
	check(view.preview.msaa_3d == Viewport.MSAA_2X, "default: MSAA 2x in high quality")
	check(view._native_framebuffer.active, "default: native framebuffer in high quality")
	fx.advance(0.3, false, true, true)
	check(fx._rain.multimesh.visible_instance_count > 0, "default: rain particles")
	var with_shadow := _color_draws(view)

	main._show_home_menu()
	main.home_menu.primary_buttons["Ajustes"].pressed.emit()
	var settings: Control = main.home_settings_menu
	settings._change_category(1)
	for key in Prefs.FIELDS:
		check(settings.graphics_buttons[key].visible, "option visible in RENDIMIENTO: " + key)
	settings._change_category(0)
	check(not settings.graphics_buttons["shadows"].visible, "options hidden in PANTALLA")
	settings._change_category(1)
	check(settings.setting_buttons.size() == 4, "existing four display settings unchanged")
	check(settings.graphics_buttons["shadows"].text.contains("ACTIVADAS"), "shadow label")
	for key in Prefs.FIELDS:
		settings.graphics_buttons[key].pressed.emit()
		check(not Prefs.enabled(key), "pressed turns off: " + key)
	check(settings.graphics_buttons["shadows"].text.contains("DESACTIVADAS"), "shadow label off")
	check(settings.graphics_buttons["native_resolution"].text.contains("EQUILIBRADA"), "resolution label")
	check(Prefs.load_config() == {"shadows": false, "native_resolution": false, "antialiasing": false, "weather_effects": false}, "persisted")
	settings.close_requested.emit()
	main._continue_from_home()
	if not view.visible:
		main._open_battle_3d()
	await _frames(6)
	sun = _sun(view)
	fx = view._climate
	check(not sun.shadow_enabled, "applied: sun shadow off (and stays off)")
	check(view.preview.msaa_3d == Viewport.MSAA_DISABLED, "applied: MSAA off")
	check(not view._native_framebuffer.active, "applied: native framebuffer off")
	check(view.preview.size.x <= 1280 and view.preview.size.y <= 800, "applied: balanced resolution %s" % str(view.preview.size))
	check(view._high_quality_live, "high-quality models kept")
	fx.advance(0.3, false, Prefs.enabled("shadows"), Prefs.enabled("weather_effects"))
	check(fx._rain.multimesh.visible_instance_count == 0, "applied: rain particles off")
	var without_shadow := _color_draws(view)
	print("R1_GRAPHICS colour-pass draws with shadow %d, without %d" % [with_shadow, without_shadow])
	check(without_shadow * 10 < with_shadow * 7, "no extra light pass without shadow (%d vs %d)" % [without_shadow, with_shadow])
	# Rebuilds keep the options.
	view.open_from_board(board)
	await _frames(4)
	check(not _sun(view).shadow_enabled and view.preview.msaa_3d == Viewport.MSAA_DISABLED and not view._native_framebuffer.active, "rebuild keeps options")
	# Back on: restores the previous behaviour.
	for key in Prefs.FIELDS:
		check(Prefs.set_enabled(key, true), "re-enable " + key)
	view.apply_graphics_preferences()
	await _frames(4)
	check(_sun(view).shadow_enabled and view.preview.msaa_3d == Viewport.MSAA_2X and view._native_framebuffer.active, "re-enabled options restore previous behaviour")
	# The RENDIMIENTO preset still turns shadows and particles off.
	view._climate.advance(0.3, true, true, true)
	check(not _sun(view).shadow_enabled and view._climate._rain.multimesh.visible_instance_count == 0, "battery saver preset still overrides")
	check(board.state == before, "battle state unchanged")
	main.battle_3d_view.close_view(false)
	main.free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.FILE_PATH))
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tarvoka_autosave_v1.json" + suffix))
	Prefs.reload()
	if failures == 0:
		print("PASS R1 graphics options: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 GRAPHICS: %d of %d checks failed" % [failures, checks])
		quit(1)
