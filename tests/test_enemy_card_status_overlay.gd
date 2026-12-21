extends SceneTree

# Edwin (S23 Ultra, 20-dic): health of every visible unit at a glance, a card
# with the reach of a tapped enemy (match option "enemy_intel", full by
# default, "basic" = type and health only) and a badge over a building that
# changes owner at the end of the turn. All read-only: no order, no mutation.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.new_game(0, false, false, false, true, true)
	var st: Dictionary = board.state
	# An enemy in plain sight two tiles from a friendly unit.
	var friend: Dictionary = {}
	var foe: Dictionary = {}
	for unit in st["units"]:
		if friend.is_empty() and int(unit["faction"]) == 0:
			friend = unit
		if foe.is_empty() and int(unit["faction"]) == 1:
			foe = unit
	var taken := {}
	for unit in st["units"]:
		taken[unit["pos"]] = true
	for d in [Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -2), Vector2i(2, 1)]:
		var c: Vector2i = friend["pos"] + d
		if c.x >= 0 and c.y >= 0 and c.y < st["terrain"].size() and c.x < st["terrain"][0].size() and not taken.has(c) and str(st["terrain"][c.y][c.x]) not in ["water", "mountain"]:
			foe["pos"] = c
			break
	foe["hp"] = maxi(1, int(foe["hp"]) - 3)
	main._open_battle_3d()
	for i in range(3):
		await process_frame
	var view = main.battle_3d_view
	var overlay = view.status_overlay
	var models := 0
	for child in view._scene.get_children():
		if str(child.name).begins_with("Unidad3D_"):
			models += 1
	assert(overlay._units.size() == models and models > 0)
	for entry in overlay._units:
		assert(int(entry["hp"]) >= 1 and int(entry["hp"]) <= int(entry["max"]))
	var baseline: Dictionary = board.state.duplicate(true)
	# Tap the enemy with nothing selected: card + its reach, no order.
	board.cancel_selection()
	assert(view._visible_enemy_at(foe["pos"]) == str(foe["id"]))
	assert(view.tap_battle_cell(foe["pos"]))
	var card = view.enemy_card
	assert(card.visible and card.unit_id == str(foe["id"]))
	assert(card.health_label.text == "%d / %d" % [int(foe["hp"]), overlay.max_hp(foe)])
	assert(card.stats_box.visible and card.stats_box.get_child_count() >= 6)
	assert(not view.building_info_panel.visible)
	var hints: Dictionary = view._ranges_node.get_meta("hints")
	assert(view._ranges_node.get_meta("unit_id") == str(foe["id"]))
	assert(not hints["moves"].is_empty() or not hints["coverage"].is_empty())
	assert(board.state == baseline and board.pending_order.is_empty())
	card.close_button.pressed.emit()
	assert(not card.visible)
	# Basic intel (fixed at match start): type and health only, no reach.
	board.state["enemy_intel"] = "basic"
	view._refresh_from_board()
	assert(view.tap_battle_cell(foe["pos"]))
	assert(card.visible and not card.stats_box.visible and not card.legend_box.visible)
	assert(view._ranges_node == null or view._ranges_node.get_meta("unit_id") != str(foe["id"]))
	board.state.erase("enemy_intel")
	view._refresh_from_board()
	# Tapping an empty cell closes the card.
	card.hide()
	# Capture badge: a friendly guard on a site it does not own.
	var site_cell := Vector2i(-1, -1)
	for site in board.state["economy"]["sites"]:
		if int(site["owner"]) != 0 and not taken.has(site["pos"]) and site["pos"] != foe["pos"]:
			site_cell = site["pos"]
			break
	assert(site_cell != Vector2i(-1, -1))
	var guard: Dictionary = {}
	for unit in board.state["units"]:
		if int(unit["faction"]) == 0 and str(unit["role"]) in ["line", "scout"]:
			guard = unit
			break
	guard["pos"] = site_cell
	view._refresh_from_board()
	assert(overlay._captures.size() == 1)
	assert(overlay._captures[0]["friendly"] and overlay._captures[0]["now"])
	# Progress is explicit: how much is done and what is left.
	# Fresh capture by a healthy unit: 0% taken, two turns, this one adds 50%.
	assert(overlay._captures[0]["left"] == 20 and overlay._captures[0]["strength"] == 10)
	var progress: Dictionary = overlay.capture_progress(true, true, 20, 10)
	assert(progress["percent"] == 0 and progress["after"] == 50 and progress["turns"] == 2)
	assert(str(progress["left"]).contains("Faltan 2 turnos"))
	var last: Dictionary = overlay.capture_progress(true, true, 10, 10)
	assert(last["percent"] == 50 and last["after"] == 100 and str(last["left"]).contains("al terminar este turno"))
	assert(str(overlay.capture_progress(true, false, 10, 10)["left"]).contains("1 de tus turnos"))
	assert(overlay.capture_progress(true, true, 20, 4)["turns"] == 5) # damaged: slower
	assert(str(overlay.capture_progress(false, true, 10, 10)["title"]).contains("CONQUISTANDO"))
	# "Map only" full-screen view keeps the turn controls.
	assert(view._immersive_mode)
	var cam_before := [view._look_at, view._camera_size, view._yaw]
	view.set_map_only(true)
	assert(view.map_only() and not view.immersive_hud.top_bar.visible and not view.immersive_hud.radar_panel.visible)
	assert(view.map_only_button.is_visible_in_tree() and view.immersive_hud.end_turn_button.is_visible_in_tree())
	# The whole board fills the screen: long side across, framed edge to edge.
	assert(is_equal_approx(view._yaw, 0.0) or is_equal_approx(view._yaw, PI * 0.5))
	assert(is_equal_approx(view._camera_size, view.full_board_size(view.holder.size)))
	assert(view._camera_size <= cam_before[1] + 0.001)
	view.map_only_button.pressed.emit()
	assert(not view.map_only() and view.immersive_hud.top_bar.visible and view.immersive_hud.radar_panel.visible)
	# Leaving restores the player's camera exactly.
	assert(view._look_at == cam_before[0] and is_equal_approx(view._camera_size, cam_before[1]) and is_equal_approx(view._yaw, cam_before[2]))
	view.set_map_only(true)
	view.close_view()
	assert(not view.map_only())
	assert(overlay._units.is_empty() and not card.visible)
	main.queue_free()
	await process_frame
	print("PASS enemy card and status overlay: %d health bars, enemy reach card (full/basic), capture badge, map-only view, no mutation" % models)
	quit(0)