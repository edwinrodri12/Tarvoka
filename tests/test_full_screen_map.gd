extends SceneTree

# Edwin (S23 Ultra, 20/21-dic): "otro modo de visualización ... con el tablero
# en pantalla completa utilizando toda la pantalla". The board must cover the
# whole screen on every map size and phone shape, with nothing cropped, taps
# still landing on the right cell, and the normal camera restored on leaving.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("full screen map: " + label)

func _screen(view, x: float, z: float) -> Vector2:
	var at: Vector2 = view.camera.unproject_position(Vector3(x, view.GROUND_Y, z))
	return at / Vector2(view.preview.size) * view.holder.size

# The board rectangle, projected, against the visible rectangle.
func _covers(view, label: String, cropped: bool) -> void:
	var half: float = Terrain.CELL * 0.5
	var last: Vector3 = Terrain.world_at(view._dims - Vector2i.ONE)
	var box := Rect2(_screen(view, -half, -half), Vector2.ZERO)
	for c in [Vector2(last.x + half, -half), Vector2(-half, last.z + half), Vector2(last.x + half, last.z + half)]:
		box = box.expand(_screen(view, c.x, c.y))
	var size: Vector2 = view.holder.size
	_check(box.position.x <= 0.5 and box.position.y <= 0.5 and box.end.x >= size.x - 0.5 and box.end.y >= size.y - 0.5, "%s: board %s leaves a margin on %s" % [label, box, size])
	if not cropped:
		_check(box.size.x <= size.x * 1.02 and box.size.y <= size.y * 1.02, "%s: board %s is cropped on %s" % [label, box, size])

func _run() -> void:
	root.size = Vector2i(1544, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	board.ai_enabled = true
	var view
	for extent in [Vector2i(1544, 720), Vector2i(1280, 720), Vector2i(1024, 768)]:
		root.size = extent
		await process_frame
		# 4:3: the tilt limit crops the two ends; dragging reaches them.
		var tablet: bool = extent.x * 3 == extent.y * 4
		for dims in [Vector2i(10, 8), Vector2i(24, 18), Vector2i(40, 30)]:
			var label := "%s on %s" % [dims, extent]
			board.new_game(0, false, true, false, false, true, true, 0, 7, dims)
			main._open_battle_3d()
			view = main.battle_3d_view
			for i in 6:
				await process_frame
			_check(not view.map_only(), label + ": starts with the normal view")
			var before := [view._look_at, view._camera_size, view._yaw, view._auto_fit, view._elevation]
			view.ViewMode.set_full_screen(not view.map_only())
			view.apply_view_options()
			await process_frame
			_check(view.map_only(), label + ": the setting enters")
			_covers(view, label, tablet)
			# The ends of the map may be out of a tablet, never the own army.
			for u in board.state["units"]:
				if int(u["faction"]) == 0:
					var left: Vector2 = _screen(view, Terrain.world_at(u["pos"]).x - Terrain.CELL * 0.5, Terrain.world_at(u["pos"]).z)
					_check(left.x >= -1.0, "%s: %s opens out of the screen (%.0f)" % [label, u["pos"], left.x])
			if not tablet:
				_check(absf(view._look_at.x - Terrain.world_at(dims - Vector2i.ONE).x * 0.5) < 0.001, label + ": a whole map stays in the middle")
			_check(not view.immersive_hud.top_bar.visible and view.immersive_hud.radar_panel.visible == tablet and view.immersive_hud.end_turn_button.is_visible_in_tree(), label + ": the turn button stays and the minimap leaves while the whole board is in view")
			_check(view._three_d_shortcuts.get_node("MenuCompleta").is_visible_in_tree(), label + ": the menu with the settings stays")
			# Every own unit can be tapped where its tile is drawn.
			for u in board.state["units"]:
				if int(u["faction"]) != 0:
					continue
				if tablet:
					view._pan_to(Terrain.world_at(u["pos"]) + Vector3.UP * view.GROUND_Y)
				var w: Vector3 = Terrain.world_at(u["pos"])
				var top: float = Terrain.height_at(view._cells, u["pos"])
				var at: Vector2 = view.camera.unproject_position(Vector3(w.x, top, w.z)) / Vector2(view.preview.size) * view.holder.size
				_check(view.pick_from_preview(at) == u["pos"], "%s: tap on %s picks %s" % [label, u["pos"], view.pick_from_preview(at)])
			# Gestures never leave a margin at the sides nor turn the board.
			view._zoom_anchored(0.5, Vector2(5, 5))
			_check(view._camera_size < view.full_board_size(view.holder.size) or dims.x == 10, label + ": zooms in")
			_check(view.immersive_hud.radar_panel.visible, label + ": the minimap helps when part of the board is out of sight")
			for i in 8:
				view._pan_between(Vector2(500, 300), Vector2(300, 300))
			var edge: float = _screen(view, Terrain.world_at(view._dims).x - Terrain.CELL * 0.5, view._look_at.z).x
			_check(edge >= view.holder.size.x - 0.5, "%s: right margin after dragging (%.1f)" % [label, edge])
			view._zoom_anchored(20.0, view.holder.size * 0.5)
			_covers(view, label + " zoomed out", tablet)
			view._yaw += 0.4
			view._refresh_camera()
			_covers(view, label + " twisted", tablet)
			# A rebuild (every order) keeps the mode and the framing.
			view._refresh_from_board()
			await process_frame
			_check(view.map_only(), label + ": survives a rebuild")
			_covers(view, label + " rebuilt", tablet)
			# Production or 2D and back keeps the choice.
			view.close_view()
			await process_frame
			main._open_battle_3d()
			for i in 3:
				await process_frame
			_check(view.map_only(), label + ": kept when coming back")
			_covers(view, label + " reopened", tablet)
			view.ViewMode.set_full_screen(not view.map_only())
			view.apply_view_options()
			await process_frame
			_check(not view.map_only() and view.immersive_hud.top_bar.visible, label + ": the setting leaves")
			var after := [view._look_at, view._camera_size, view._yaw, view._auto_fit, view._elevation]
			_check(after[0].is_equal_approx(before[0]) and is_equal_approx(after[1], before[1]) and is_equal_approx(after[2], before[2]) and after[3] == before[3] and is_equal_approx(after[4], before[4]), "%s: normal camera restored %s -> %s" % [label, before, after])
			view.close_view(false)
			await process_frame
	# Turning the phone or resizing while full screen reframes the board.
	main._open_battle_3d()
	for i in 4:
		await process_frame
	view.set_map_only(true)
	root.size = Vector2i(1600, 720)
	for i in 6:
		await process_frame
	_covers(view, "after a resize", false)
	main.queue_free()
	await process_frame
	if failures == 0:
		print("PASS full screen map: %d checks" % checks)
	else:
		print("FAIL full screen map: %d of %d" % [failures, checks])
	quit(mini(failures, 1))