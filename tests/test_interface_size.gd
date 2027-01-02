extends SceneTree
# Accessibility: larger texts and buttons, and rivals told apart by shape.
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const Settings = preload("res://scripts/ui/SettingsHomeScreen.gd")
const Minimap = preload("res://scripts/ui/BattleMinimap.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("INTERFACE: "+what)

# Texts and buttons that end outside the screen with no scroll around them.
func _cut(node: Node, area: Rect2) -> Array:
	if node is CanvasItem and not node.visible or node is ScrollContainer or node is Window and node != root or node is SubViewport:
		return []
	var found: Array = []
	if (node is Button or node is Label) and node.text != "" and node.size.x > 0.0 and node.modulate.a > 0.05 and not area.encloses(node.get_global_rect()):
		found.append(node.text.left(30))
	for child in node.get_children():
		found.append_array(_cut(child,area))
	return found

func _run() -> void:
	DirAccess.remove_absolute(Mode.FILE_PATH)
	Mode.reload()
	_check(Mode.interface_size() == 0,"normal at first")
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	for i in range(8):
		await process_frame
	main.board.autosave_enabled = false
	_check(root.content_scale_factor == 1.0,"untouched")
	main._show_home_menu()
	main._open_settings_from_home(0)
	var settings = main.home_settings_menu
	for index in [1,2,0]:
		settings.size_button.pressed.emit()
		_check(is_equal_approx(root.content_scale_factor,Mode.SIZES[index]) and settings.size_button.text.contains(Mode.SIZE_NAMES[index]),"size %d at once" % index)
		Mode.reload()
		_check(Mode.interface_size() == index,"and remembered")
	for index in [1,2]:
		Mode.set_interface_size(index)
		Mode.apply_interface_size(root)
		for screen in [settings,main.home_menu,main.skirmish_setup,main.story_chapter_menu,main.unit_art_gallery]:
			for other in [settings,main.home_menu,main.skirmish_setup,main.story_chapter_menu,main.unit_art_gallery]:
				other.visible = other == screen
			for i in range(8):
				await process_frame
			var cut: Array = _cut(screen,Rect2(Vector2.ZERO,screen.get_viewport_rect().size).grow(2.0))
			_check(cut.is_empty(),"%s at %s: %s" % [screen.get_script().resource_path.get_file(),Mode.SIZE_NAMES[index],str(cut.slice(0,4))])
	var units: Array = Minimap.safe_snapshot(main.board.state,0)["units"]
	_check(units.any(func(unit): return unit["own"]) and units.any(func(unit): return not unit["own"]),"the minimap knows whose they are")
	_check(Minimap.safe_snapshot(main.board.state,1)["units"].filter(func(unit): return unit["own"]).size() == main.board.state["units"].filter(func(unit): return unit["faction"] == 1 and unit["hp"] > 0).size(),"from either side")
	var config := ConfigFile.new()
	config.set_value("view","interface_size","enorme")
	config.save(Mode.FILE_PATH)
	Mode.reload()
	_check(Mode.interface_size() == 0,"a damaged file means normal")
	DirAccess.remove_absolute(Mode.FILE_PATH)
	main.queue_free()
	await process_frame
	print("PASS interface size: %d checks" % checks if failures == 0 and checks >= 21 else "FAIL interface size: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)