extends SceneTree

# Edwin (S23 Ultra, 21-dic): "las unidades no giran en las direcciones en las
# que se estan moviendo". Measured with REAL orders (tap unit, tap target,
# confirm) in the live 3D view, frame by frame, for every role:
#  - soldiers walked east/west facing backwards (infantry yaw sign);
#  - the G15 chassis was turned twice (root plus mirrored inner yaw);
#  - ships, drones and the transport helicopter jumped to the destination of
#    any move longer than one cell (their drivers only translate one cell).
# Every role must now visibly travel, face where it travels and land on its
# destination cell.
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Motion = preload("res://scripts/ui/BattlePublicMotion3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")

var failures := 0
# Sampling for CPU renderers: simulate all 200 frames per order and
# explicitly draw a mid-travel frame. Full rendering remains the default.
var sample_gl := "--sample-gl" in OS.get_cmdline_user_args()

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("move heading: " + label)

func _fwd(n: Node3D) -> Vector2:
	var z: Vector3 = -n.global_transform.basis.z
	return Vector2(z.x, z.z).normalized()

func _weight(n: Node) -> float:
	var w := 0.0
	if n is MeshInstance3D and (n as MeshInstance3D).visible and (n as MeshInstance3D).mesh != null:
		var s: Vector3 = (n as MeshInstance3D).get_aabb().size * (n as Node3D).global_transform.basis.get_scale()
		w += absf(s.x * s.y * s.z)
	for c in n.get_children():
		w += _weight(c)
	return w

# The visible hull: walk down while one child holds most of the mesh volume.
func _body(model: Node3D) -> Node3D:
	var node: Node3D = model
	for depth in 3:
		var best: Node3D = null
		var bw := 0.0
		var total := _weight(node)
		for c in node.get_children():
			if c is Node3D:
				var w := _weight(c)
				if w > bw:
					bw = w
					best = c
		if best == null or bw < total * 0.6:
			break
		node = best
	return node

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.new_game(0, false, true, false, false, true, true, 0, 7, Vector2i(24, 18))
	var terrain: Array = board.state["terrain"]
	var rows: int = terrain.size()
	var cols: int = (terrain[0] as Array).size()
	for y in rows:
		for x in cols:
			if str(terrain[y][x]) in ["mountain", "forest", "water", "road"]:
				terrain[y][x] = "plain"
	var sites := {}
	for s in board.state["economy"]["sites"]:
		sites[s["pos"]] = true
	for y in range(2, rows - 2):
		for x in range(cols * 2 / 3, cols - 1):
			if not sites.has(Vector2i(x, y)):
				terrain[y][x] = "water"
	board.state["units"] = []
	board.state.erase("opening")
	board.state["economy"]["next_unit"] = 1000
	var naval := ["patrol", "missile_boat", "corvette", "frigate", "destroyer", "submarine", "landing_ship", "usv"]
	var roles: Array = Motion.ROLES + Motion.HEADING_ONLY
	var land_slot := Vector2i(1, 2)
	var sea_slot := Vector2i(cols * 2 / 3 + 2, 4)
	var ids := {}
	for role in roles:
		var cell: Vector2i
		if role in naval:
			cell = sea_slot
			sea_slot += Vector2i(0, 3)
			if sea_slot.y >= rows - 3:
				sea_slot = Vector2i(sea_slot.x + 3, 4)
		else:
			cell = land_slot
			land_slot += Vector2i(2, 0)
			if land_slot.x >= cols * 2 / 3 - 3:
				land_slot = Vector2i(1, land_slot.y + 3)
		var unit: Dictionary = Roles.make_unit("N%d" % (900 + ids.size()), 0, cell, role)
		_check(not unit.is_empty(), "unit for " + role)
		if unit.is_empty():
			continue
		if bool(board.state["economy"].get("modern", false)):
			Logistics.equip(unit)
		board.state["units"].append(unit)
		ids[role] = str(unit["id"])
	board.state["units"].append(Roles.make_unit("N899", 1, Vector2i(cols - 1, rows - 1), "line"))
	main._open_battle_3d()
	var view = main.battle_3d_view
	for i in 6:
		await process_frame
	var checked := 0
	for role in ids:
		var id: String = ids[role]
		var unit: Dictionary = {}
		for u in board.state["units"]:
			if str(u["id"]) == id:
				unit = u
		var start: Vector2i = unit["pos"]
		# A multi-cell move with an east/west and a north/south component.
		var best := Vector2i(-1, -1)
		var bestd := 0
		for c in Hints.for_unit(board.state, id).get("moves", {}).keys():
			var d: Vector2i = c - start
			if d.x > 0 and d.y != 0 and absi(d.x) <= 3 and absi(d.x) + absi(d.y) > bestd:
				best = c
				bestd = absi(d.x) + absi(d.y)
		_check(best.x >= 0, role + " has an L-shaped move")
		if best.x < 0:
			continue
		view.tap_battle_cell(start)
		view.tap_battle_cell(best)
		view.tap_battle_cell(best)
		var landed := false
		for u in board.state["units"]:
			if str(u["id"]) == id:
				landed = u["pos"] == best
		_check(landed, role + " order confirmed")
		var prev := Vector2(INF, INF)
		var samples := 0
		var bad := 0
		for f in 200:
			await process_frame
			var model: Node3D = view._scene.get_node_or_null("Unidad3D_" + id) if view._scene != null else null
			if model == null:
				continue
			var body := _body(model)
			var p := Vector2(body.global_position.x, body.global_position.z)
			if prev.x != INF and (p - prev).length() > 0.004:
				samples += 1
				if sample_gl and samples==3:
					RenderingServer.force_draw(false)
					var draws:=RenderingServer.viewport_get_render_info(view.preview.get_viewport_rid(),
						RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
					_check(draws>0,role+" mid-travel 3D draw")
					var output:=OS.get_environment("TARVOKA_MOVEMENT_QA_DIR")
					if output!="" and role in ["tank","fighter","patrol"]:
						var frame:Image=view.preview.get_texture().get_image()
						_check(frame!=null and not frame.is_empty() and frame.save_png(output.path_join(role+".png"))==OK,role+" frame readback")
				if rad_to_deg(absf((p - prev).normalized().angle_to(_fwd(body)))) > 35.0:
					bad += 1
			prev = p
		var model_end: Node3D = view._scene.get_node_or_null("Unidad3D_" + id)
		var w: Vector3 = Terrain.world_at(best)
		_check(samples >= 5, "%s visibly travels (%d moving frames)" % [role, samples])
		# Only the frames that turn a corner may point elsewhere.
		_check(bad <= maxi(3, samples / 4), "%s faces where it travels (%d of %d off)" % [role, bad, samples])
		_check(model_end != null and Vector2(model_end.position.x - w.x, model_end.position.z - w.z).length() < 0.01, role + " lands on its destination")
		if sample_gl:
			print("HEADING ",role," samples=",samples," off_axis=",bad)
		board.cancel_selection()
		checked += 1
	_check(checked == roles.size(), "every role checked")
	main.queue_free()
	await process_frame
	if failures == 0:
		print("PASS move heading real orders: %d roles travel, face their route and land on the destination" % checked)
	quit(failures)
