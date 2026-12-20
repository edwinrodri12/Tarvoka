extends SceneTree

# U2 #1857: system Back closes exactly one layer and focus returns to the
# control that opened it. Live focus is never stolen, freed controls in the
# history are ignored, and no route changes the game state.
const Storage = preload("res://tests/qa_isolated_user_data.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("U2 BACK FOCUS: " + label)

func _initialize() -> void:
	_run.call_deferred()

func _settle() -> void:
	for i in range(3):
		await process_frame

func _focus() -> Control:
	return root.gui_get_focus_owner()

func _run() -> void:
	if not Storage.begin("u2_back_focus"):
		push_error("u2_back_focus requires an isolated QA profile")
		quit(1)
		return
	var scene: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var board: Control = scene.board
	board.autosave_enabled = false
	board.ai_enabled = true
	board.new_game(0,false,false,false,true,true,true)
	var home: Control = scene.home_menu

	# 1) Home -> settings -> Back: one layer, focus back on "Ajustes".
	scene._show_home_menu()
	await _settle()
	var settings_button: Button = home.primary_buttons["Ajustes"]
	settings_button.grab_focus()
	check(_focus() == settings_button, "settings opener focused")
	settings_button.pressed.emit()
	await _settle()
	check(scene.home_settings_menu.is_visible_in_tree() and not home.is_visible_in_tree(), "settings open over home")
	var inner: Control = null
	for button in scene.home_settings_menu.setting_buttons.values():
		if button is Control and button.is_visible_in_tree():
			inner = button
			break
	if inner != null:
		inner.grab_focus()
	check(inner != null and _focus() == inner, "focus moved into settings")
	var snapshot: Dictionary = board.state.duplicate(true)
	scene._route_system_back()
	await _settle()
	check(home.is_visible_in_tree() and not scene.home_settings_menu.is_visible_in_tree(), "Back closes only settings")
	check(_focus() == settings_button, "focus returns to Ajustes (%s)" % str(_focus()))
	check(board.state == snapshot, "settings Back keeps state")

	# 2) Battle -> command centre -> Back: closes the menu, stays in battle,
	# focus returns to the button that opened it.
	home.primary_buttons["Continuar"].pressed.emit()
	await _settle()
	var opener: Button = null
	for candidate in [scene.command_menu_button, scene.compact_menu_button]:
		if candidate is Button and candidate.is_visible_in_tree() and candidate.focus_mode != Control.FOCUS_NONE:
			opener = candidate
			break
	check(opener != null, "a visible command centre button exists")
	if opener != null:
		opener.grab_focus()
		opener.pressed.emit()
		await _settle()
		var menu: Control = scene.command_menu
		check(menu.is_visible_in_tree(), "command centre open")
		menu.tabs.get_tab_bar().grab_focus()
		check(menu.is_ancestor_of(_focus()), "focus moved into command centre")
		snapshot = board.state.duplicate(true)
		scene._route_system_back()
		await _settle()
		check(not menu.is_visible_in_tree() and not home.is_visible_in_tree(), "Back closes only the command centre")
		check(_focus() == opener, "focus returns to the command centre button (%s)" % str(_focus()))
		check(board.state == snapshot, "command Back keeps state")

	# 3) Live visible focus is never stolen.
	var keeper := Button.new()
	keeper.text = "QA"
	scene.add_child(keeper)
	keeper.grab_focus()
	scene._restore_focus_after_back()
	check(_focus() == keeper, "restore keeps a live visible focus")

	# 4) A freed control in the history is skipped without errors.
	keeper.free()
	await process_frame
	scene._restore_focus_after_back()
	check(_focus() == null or (_focus().is_visible_in_tree() and is_instance_valid(_focus())), "freed history entry is ignored")
	check(scene._focus_history.size() <= scene.FOCUS_HISTORY_LIMIT, "history is bounded")

	if failures == 0:
		print("PASS U2 Back focus: %d checks" % checks)
		quit(0)
	else:
		push_error("U2 BACK FOCUS: %d of %d checks failed" % [failures, checks])
		quit(1)
