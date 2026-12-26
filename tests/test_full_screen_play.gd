extends SceneTree

# Edwin (S23 Ultra, 23-dic): full screen is "un modo más de visualización [...]
# que se pueda jugar completamente normal". A whole turn is played without
# leaving it, everything the panels say is on screen, and the choice stays.
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("full screen play: " + label)

func _tap(view, cell: Vector2i) -> void:
	var ground := Terrain.world_at(cell)
	var top: float = Terrain.height_at(view._cells, cell)
	var world := Vector3(ground.x, view.GROUND_Y + (top - view.GROUND_Y) * view.relief(), ground.z)
	var at: Vector2 = view.camera.unproject_position(world) / Vector2(view.preview.size) * view.holder.size
	_check(view.pick_from_preview(at) == cell, "tap lands on %s" % cell)
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = at
		touch.pressed = pressed
		view._on_viewport_input(touch)

func _open(extent: Vector2i) -> Control:
	root.content_scale_size = extent
	root.size = extent
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.board.autosave_enabled = false
	main.board.ai_enabled = false
	main.home_menu.hide()
	main.board.new_game(0, false, false, true, false, true, true, 0)
	main._open_battle_3d()
	for i in 6:
		await process_frame
	return main

func _run() -> void:
	Mode.reload()
	for extent in [Vector2i(1544, 720), Vector2i(960, 540)]:
		var main: Control = await _open(extent)
		var board = main.board
		var view = main.battle_3d_view
		var hud = view.immersive_hud
		var label := str(extent)
		_check(view.map_only() == false and view._scene.scale.y == 1.0, label + ": panels first, real heights")
		view.ViewMode.set_full_screen(not view.map_only())
		view.apply_view_options()
		await process_frame
		_check(Mode.full_screen() and view.map_only(), label + ": chosen and remembered")
		_check(is_equal_approx(view._scene.scale.y, view.FULL_SCREEN_RELIEF) and view.hit_feedback.transform == view._scene.transform, label + ": scene and effects share the relief")
		# Everything the panels tell is still told.
		var capsule = view.full_screen_capsule
		_check(capsule.is_visible_in_tree() and capsule.turn.text == hud.turn_label.text and hud.credits_label.text in capsule.second.text and hud.signal_label.text in capsule.second.text and not hud.credits_label.text.is_empty(), label + ": turn, funds and score")
		_check(capsule.mouse_filter == Control.MOUSE_FILTER_IGNORE, label + ": the capsule lets taps through")
		# Every control fits, is a real touch target and none overlaps.
		var boxes: Array[Rect2] = [capsule.get_global_rect(), hud.end_turn_button.get_global_rect()]
		for name in ["CentrarCompleta", "ObjetivosCompleta", "MenuCompleta"]:
			var button: Button = view._three_d_shortcuts.get_node(name)
			_check(button.is_visible_in_tree() and button.size.y >= 44.0, label + ": " + name)
			boxes.append(button.get_global_rect())
		for i in boxes.size():
			_check(Rect2(Vector2.ZERO, extent).encloses(boxes[i]), "%s: control %d inside the screen" % [label, i])
			for k in range(i + 1, boxes.size()):
				_check(not boxes[i].intersects(boxes[k]), "%s: controls %d and %d overlap" % [label, i, k])
		# The flag counts the own units in need, and tells nothing of the enemy.
		var flag: Button = view._three_d_shortcuts.get_node("ObjetivosCompleta")
		_check(flag.text == "⚑", label + ": nobody in need")
		var hurt: Array = board.state["units"].filter(func(unit): return int(unit["faction"]) == 0).slice(0, 2)
		hurt.append(board.state["units"].filter(func(unit): return int(unit["faction"]) == 1)[0])
		var whole: Array = hurt.map(func(unit): return unit["hp"])
		for unit in hurt:
			unit["hp"] = 2
		view._sync_immersive_hud()
		await process_frame
		_check(flag.text == "⚑ 2" and "2 en peligro" in flag.tooltip_text, label + ": two own units in need")
		for other in [capsule, hud.end_turn_button, view._three_d_shortcuts.get_node("CentrarCompleta"), view._three_d_shortcuts.get_node("MenuCompleta")]:
			_check(Rect2(Vector2.ZERO, extent).encloses(other.get_global_rect()) and not other.get_global_rect().intersects(flag.get_global_rect()), label + ": the wider flag covers nothing")
		for i in hurt.size():
			hurt[i]["hp"] = whole[i]
		view._sync_immersive_hud()
		await process_frame
		_check(flag.text == "⚑" and not flag.has_theme_color_override("font_color"), label + ": the flag is quiet again")
		_check(not hud.radar_panel.is_visible_in_tree() and not hud.camera_buttons.visible, label + ": the whole board needs no minimap")
		view._zoom_anchored(0.7, view.holder.size * 0.5)
		_check(hud.radar_panel.is_visible_in_tree(), label + ": minimap as in the settings")
		main._toggle_minimap()
		_check(not hud.radar_panel.is_visible_in_tree(), label + ": minimap closed from the settings")
		main._toggle_minimap()
		_check(not hud.radar_panel.get_global_rect().intersects(boxes[0]), label + ": the minimap leaves the capsule clear")
		view._zoom_anchored(20.0, view.holder.size * 0.5)
		_check(not hud.radar_panel.visible, label + ": the minimap leaves with the whole board")
		# Select, order and confirm with taps only.
		var moved := ""
		for unit in board.state["units"]:
			if int(unit["faction"]) != 0:
				continue
			var moves: Dictionary = Hints.for_unit(board.state, str(unit["id"])).get("moves", {})
			var from: Vector2i = unit["pos"]
			var goal := Vector2i(-1, -1)
			for cell in moves:
				if cell != from and cell.y in range(2, 6):
					goal = cell
			if goal.x < 0:
				continue
			moved = str(unit["id"])
			_tap(view, from)
			_check(board.selected_id == moved and hud.unit_panel.is_visible_in_tree(), label + ": unit selected")
			_tap(view, goal)
			_check(board.pending_order.get("cell") == goal and hud.order_panel.is_visible_in_tree(), label + ": order prepared")
			var notice: Rect2 = hud.order_panel.get_global_rect()
			for box in boxes:
				_check(not notice.intersects(box), label + ": the order notice covers no control")
			_tap(view, goal)
			for i in 3:
				await process_frame
			for after in board.state["units"]:
				if str(after["id"]) == moved:
					_check(after["pos"] == goal, label + ": unit moved")
			break
		_check(not moved.is_empty() and view.map_only(), label + ": still full screen after the order")
		var turn: int = int(board.state["faction"])
		hud.end_turn_button.pressed.emit()
		for i in 3:
			await process_frame
		_check(int(board.state["faction"]) != turn, label + ": turn ended")
		# The command center opens and closing it returns to the same mode.
		if not view.visible:
			main._open_battle_3d()
			await process_frame
		_check(view.map_only() and capsule.turn.text == hud.turn_label.text, label + ": next turn on the same view")
		view._three_d_shortcuts.get_node("MenuCompleta").pressed.emit()
		await process_frame
		_check(main.command_menu.visible and not view.visible, label + ": menu")
		main.command_menu.hide()
		main._open_battle_3d()
		await process_frame
		_check(view.visible and view.map_only(), label + ": back from the menu")
		main.queue_free()
		await process_frame
		# A new session starts as the player left it, and the setting undoes it.
		Mode.reload()
		main = await _open(extent)
		_check(main.battle_3d_view.map_only(), label + ": kept for the next session")
		main.battle_3d_view.close_view()
		main._show_home_menu()
		main.home_menu.primary_buttons["Ajustes"].pressed.emit()
		var option: Button = main.home_settings_menu.setting_buttons["full_screen"]
		_check(option.is_visible_in_tree() and option.text.contains("PANTALLA COMPLETA"), label + ": setting shown")
		option.pressed.emit()
		_check(option.text.contains("CON PANELES") and not Mode.full_screen(), label + ": setting changed")
		main.home_menu.hide()
		main.home_settings_menu.hide()
		main._open_battle_3d()
		await process_frame
		view = main.battle_3d_view
		_check(not view.map_only() and view.immersive_hud.top_bar.visible and not view.full_screen_capsule.visible and view._scene.scale.y == 1.0, label + ": panels again")
		main.queue_free()
		await process_frame
	print("%s full screen play: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(mini(failures, 1))
