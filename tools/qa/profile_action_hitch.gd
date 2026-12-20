extends SceneTree

# R1 (#1857, Edwin on the Galaxy S23 Ultra, 19-dic): "the screen freezes for a
# second right when each animation starts". Plays real orders in the 3D view
# (moves of several roles and attacks against an enemy placed in contact) and
# records every rendered frame for a few seconds after each confirmation.
# Needs a rendering driver (OpenGL), not --headless: shader compilation and
# GPU uploads are part of what is being measured.
# godot --rendering-method gl_compatibility --script tools/qa/profile_action_hitch.gd -- --hq --army 20 --biome temperate
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const ARMY_ROLES := ["assault","piercer","ifv","apc","tank","ew","sam","logistics","engineer","line","scout","mlrs"]
const LONG_FRAME_MS := 33.0

func _initialize() -> void:
	call_deferred("_run")

func _us() -> int:
	return Time.get_ticks_usec()

func _args() -> Dictionary:
	var out := {"army": 20, "hq": false, "biome": "", "frames": 180, "size": Vector2i(10, 8)}
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		match args[i]:
			"--army": out["army"] = int(args[i + 1])
			"--hq": out["hq"] = true
			"--biome": out["biome"] = args[i + 1]
			"--frames": out["frames"] = int(args[i + 1])
			"--size":
				var p: PackedStringArray = args[i + 1].split("x")
				out["size"] = Vector2i(int(p[0]), int(p[1]))
	return out

func _run() -> void:
	var a := _args()
	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.require_order_confirmation = true
	main._default_high_quality_3d = a["hq"]
	if str(a["biome"]).is_empty():
		board.new_game(0, false, true, false, false, true, true, 0, 7, a["size"])
	else:
		board.new_game(0, false, true, false, false, true, true, 0, 7, a["size"], {}, "clear", true, a["biome"])
	if int(a["army"]) > 0:
		_add_army(board.state, int(a["army"]))
	var contacts: int = _place_contacts(board.state, 3)
	print("hq=%s biome=%s units=%d contacts=%d" % [a["hq"], a["biome"], (board.state["units"] as Array).size(), contacts])
	var t := _us()
	main._open_battle_3d()
	print("open 3D (first) %.0f ms" % ((_us() - t) / 1000.0))
	var view: Control = main.battle_3d_view
	# Let the opening settle: first frames upload the whole scene.
	var settle := []
	for i in range(90):
		t = _us()
		await process_frame
		settle.append((_us() - t) / 1000.0)
	print("settle frames: first=%s worst_after_10=%.1f ms" % [str(settle.slice(0, 6).map(func(v): return snappedf(v, 0.1))), _max(settle.slice(10))])
	var done_ids := {}
	var actions := 0
	# Attacks first (the contacts may be destroyed by moves later), then moves.
	for kind in ["attack", "move"]:
		for role in ["tank", "line", "engineer", "scout", "sam", "mlrs", "ifv", "assault"]:
			if actions >= 12:
				break
			var pick: Dictionary = _pick(board.state, role, kind, done_ids)
			if pick.is_empty():
				continue
			done_ids[str(pick["id"])] = true
			await _play(main, view, board, pick, kind, int(a["frames"]))
			actions += 1
	view.close_view()
	main.queue_free()
	await process_frame
	quit(0)

func _max(values: Array) -> float:
	var m := 0.0
	for v in values:
		m = maxf(m, float(v))
	return m

func _pick(state: Dictionary, role: String, kind: String, done: Dictionary) -> Dictionary:
	var side: int = int(state["faction"])
	for unit in state["units"]:
		if not unit is Dictionary or int(unit.get("faction", -1)) != side or int(unit.get("hp", 0)) <= 0:
			continue
		if str(unit.get("role", "")) != role or done.has(str(unit["id"])):
			continue
		var hints: Dictionary = Hints.for_unit(state, str(unit["id"]))
		var options: Dictionary = hints["attacks"] if kind == "attack" else hints["moves"]
		if options.is_empty():
			continue
		var keys: Array = options.keys()
		return {"id": str(unit["id"]), "role": role, "pos": unit["pos"], "target": keys[keys.size() - 1]}
	return {}

func _play(main: Control, view: Control, board: Control, pick: Dictionary, kind: String, frames: int) -> void:
	view.tap_battle_cell(pick["pos"])
	await process_frame
	view.tap_battle_cell(pick["target"])
	await process_frame
	await process_frame
	var t := _us()
	view.tap_battle_cell(pick["target"])
	var confirm_ms: float = (_us() - t) / 1000.0
	var trace := []
	var detail := []
	for i in range(frames):
		t = _us()
		await process_frame
		trace.append((_us() - t) / 1000.0)
		if i < 6:
			# Wall frame vs script/physics CPU vs what the renderer drew.
			detail.append("f%d wall=%.0f proc=%.0f obj=%d draws=%d vmem=%.1fMB" % [i, trace[i],
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	var long := []
	var long_total := 0.0
	for i in range(trace.size()):
		if float(trace[i]) >= LONG_FRAME_MS:
			long.append("%d:%.0f" % [i, float(trace[i])])
			long_total += float(trace[i])
	print("ACTION %-6s %-9s confirm=%6.1f ms worst_frame=%6.1f ms long_frames(>=%dms)=%d sum=%6.0f ms at %s" % [
		kind, pick["role"], confirm_ms, _max(trace), int(LONG_FRAME_MS), long.size(), long_total, str(long.slice(0, 10))])
	print("   " + " | ".join(detail))
	board.selected_id = ""
	board.pending_order.clear()
	await process_frame

# Put a few enemy units next to friendly ones so real attack orders exist.
func _place_contacts(state: Dictionary, wanted: int) -> int:
	var terrain: Array = state["terrain"]
	var dims := Rules.map_size(terrain)
	var taken := {}
	for unit in state["units"]:
		taken[unit["pos"]] = true
	var placed := 0
	var enemy_pool: Array = []
	for unit in state["units"]:
		if int(unit.get("faction", -1)) == 1:
			enemy_pool.append(unit)
	for unit in state["units"]:
		if placed >= wanted or enemy_pool.is_empty():
			break
		if int(unit.get("faction", -1)) != 0 or not str(unit.get("role", "")) in ["tank", "line", "engineer", "scout"]:
			continue
		var p: Vector2i = unit["pos"]
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1)]:
			var c: Vector2i = p + d
			if c.x < 0 or c.y < 0 or c.x >= dims.x or c.y >= dims.y or taken.has(c):
				continue
			if str(terrain[c.y][c.x]) in ["water", "mountain"]:
				continue
			var enemy: Dictionary = enemy_pool.pop_back()
			taken.erase(enemy["pos"])
			enemy["pos"] = c
			taken[c] = true
			placed += 1
			break
	return placed

func _add_army(state: Dictionary, per_side: int) -> void:
	var terrain: Array = state["terrain"]
	var dims := Rules.map_size(terrain)
	var taken := {}
	for unit in state["units"]:
		taken[unit["pos"]] = true
	for side in [0, 1]:
		var added := 0
		for x_step in range(dims.x / 2):
			var x: int = x_step if side == 0 else dims.x - 1 - x_step
			for y in range(dims.y):
				if added >= per_side:
					break
				var cell := Vector2i(x, y)
				if taken.has(cell) or str(terrain[y][x]) in ["water", "mountain"]:
					continue
				var role: String = ARMY_ROLES[added % ARMY_ROLES.size()]
				var unit: Dictionary = Roles.make_unit("hitch_%d_%d" % [side, added], side, cell, role)
				if unit.is_empty():
					continue
				state["units"].append(unit)
				taken[cell] = true
				added += 1
