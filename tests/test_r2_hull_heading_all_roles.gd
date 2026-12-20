extends SceneTree

# Edwin (S23 Ultra, 20-dic): units slid to their new cell still facing their
# old direction. Every non-infantry role whose move is driven by its own
# driver (G11, G13, patrol, A03/A04/A06, M02-M08) or has no move pose must turn
# its hull toward the destination and keep that heading across scene rebuilds.
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Motion = preload("res://scripts/ui/BattlePublicMotion3D.gd")

func _initialize() -> void:
	call_deferred("_run")

func _yaw(step: Vector2i) -> float:
	return atan2(-float(step.x), -float(step.y))

func _same_angle(a: float, b: float) -> bool:
	return absf(wrapf(a - b, -PI, PI)) < 0.001

func _run() -> void:
	root.size = Vector2i(960, 540)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.new_game(0, false, true, false, false, true, true, 0, 7, Vector2i(14, 12))
	var terrain: Array = board.state["terrain"]
	var taken := {}
	for unit in board.state["units"]:
		taken[unit["pos"]] = true
	# A small bay so every naval role has open water (visual test only).
	var rows: int = terrain.size()
	var cols: int = (terrain[0] as Array).size()
	for y in range(rows / 2, rows - 1):
		for x in range(cols / 3, cols - cols / 3):
			if not taken.has(Vector2i(x, y)):
				terrain[y][x] = "water"
	# One friendly unit of every heading-only role, on a free cell of the
	# surface it can stand on (naval roles on water).
	var placed := {}
	var naval := ["patrol", "missile_boat", "corvette", "frigate", "destroyer", "submarine", "landing_ship", "usv"]
	for role in Motion.HEADING_ONLY:
		var wants_water: bool = role in naval
		for y in range(2, terrain.size() - 2):
			if placed.has(role):
				break
			for x in range(2, (terrain[y] as Array).size() - 2):
				var cell := Vector2i(x, y)
				if taken.has(cell) or (str(terrain[y][x]) == "water") != wants_water or str(terrain[y][x]) == "mountain":
					continue
				var unit: Dictionary = Roles.make_unit("hdg_" + role, 0, cell, role)
				if unit.is_empty():
					break
				board.state["units"].append(unit)
				taken[cell] = true
				placed[role] = cell
				break
	main._open_battle_3d()
	var view = main.battle_3d_view
	for i in range(4):
		await process_frame
	var steps := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	var checked := 0
	var expected := {}
	board.motion_effects.clear()
	board.combat_effects.clear()
	var k := 0
	for role in placed:
		var id: String = "hdg_" + role
		var model: Node3D = view._scene.get_node_or_null("Unidad3D_" + id)
		if model == null:
			print("  (no visible model for ", role, ")")
			continue
		var to: Vector2i = placed[role]
		var step: Vector2i = steps[k % steps.size()] * (1 + k % 2)
		k += 1
		board.motion_effects.append({"id": id, "from": to - step, "to": to, "path": [to - step, to],
			"duration": 1.0, "elapsed": 0.3, "viewer": 0, "side": 0, "role": role, "ai": false})
		expected[id] = _yaw(step)
	assert(placed.size() == Motion.HEADING_ONLY.size())
	assert(expected.size() >= 13)
	view._public_motion.step(view._scene, view._cells, board, 0)
	for id in expected:
		var model: Node3D = view._scene.get_node("Unidad3D_" + id)
		assert(_same_angle(model.rotation.y, expected[id]))
		checked += 1
	# A driver that restores its start yaw when it stops must not undo it.
	for id in expected:
		view._scene.get_node("Unidad3D_" + id).rotation.y = 0.0
	board.motion_effects.clear()
	view._public_motion.step(view._scene, view._cells, board, 0)
	for id in expected:
		assert(_same_angle(view._scene.get_node("Unidad3D_" + id).rotation.y, expected[id]))
	# The heading survives the scene rebuild that follows every order.
	view._refresh_from_board()
	for id in expected:
		var rebuilt: Node3D = view._scene.get_node("Unidad3D_" + id)
		assert(_same_angle(rebuilt.rotation.y, expected[id]))
	# Cues of other viewers or mismatched sides never turn a model.
	var some: String = expected.keys()[0]
	var cell0: Vector2i = view._scene.get_node("Unidad3D_" + some).get_meta("cell")
	board.motion_effects.append({"id": some, "from": cell0 + Vector2i(0, 1), "to": cell0, "path": [cell0 + Vector2i(0, 1), cell0],
		"duration": 1.0, "elapsed": 0.3, "viewer": 1, "side": 0, "role": placed.keys()[0], "ai": false})
	board.motion_effects.append({"id": some, "from": cell0 + Vector2i(0, 1), "to": cell0, "path": [cell0 + Vector2i(0, 1), cell0],
		"duration": 1.0, "elapsed": 0.3, "viewer": 0, "side": 1, "role": placed.keys()[0], "ai": false})
	view._public_motion.step(view._scene, view._cells, board, 0)
	assert(_same_angle(view._scene.get_node("Unidad3D_" + some).rotation.y, expected[some]))
	board.motion_effects.clear()
	view.close_view()
	main.queue_free()
	await process_frame
	print("PASS hull heading all roles: %d heading-only roles turn toward the destination, hold it after their driver and keep it across rebuilds" % checked)
	quit(0)