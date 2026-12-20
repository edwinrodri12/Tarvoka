extends SceneTree

# R1 instrumentation (#1857). CPU wall time of the real Main + 3D path for
# selection and movement, 10x8 and 40x30, warm scene. Not a frame-time or
# Android measurement: the dummy/headless renderer has no GPU cost.
# godot --headless --script tools/qa/profile_select_move.gd [-- --sizes 10x8,40x30 --repeat 30 --army 20]
# --army N adds N mixed-role units per side (the default opening has six),
# closer to a real mid-game battle where unit model building dominates.
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Orders3D = preload("res://scripts/ui/Battle3DOrders.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const ARMY_ROLES := ["assault","piercer","ifv","apc","tank","ew","sam","logistics","engineer","line","scout","mlrs"]

var report: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _us() -> int:
	return Time.get_ticks_usec()

func _stats(label: String, samples: Array) -> void:
	if samples.is_empty():
		return
	var sorted := samples.duplicate()
	sorted.sort()
	var n := sorted.size()
	var p50: float = sorted[n / 2] / 1000.0
	var p95: float = sorted[mini(n - 1, int(ceil(n * 0.95)) - 1)] / 1000.0
	var top: float = sorted[n - 1] / 1000.0
	var line := "%-34s n=%3d p50=%8.2f ms p95=%8.2f ms max=%8.2f ms" % [label, n, p50, p95, top]
	report.append(line)
	print(line)

func _args() -> Dictionary:
	var out := {"sizes": [Vector2i(10,8), Vector2i(40,30)], "repeat": 30, "army": 0, "hq": "--hq" in OS.get_cmdline_user_args(), "biome": ""}
	var argv := OS.get_cmdline_user_args()
	for i in range(argv.size() - 1):
		if argv[i] == "--army":
			out["army"] = int(argv[i + 1])
		elif argv[i] == "--biome":
			out["biome"] = argv[i + 1]
		elif argv[i] == "--repeat":
			out["repeat"] = int(argv[i + 1])
		elif argv[i] == "--sizes":
			var sizes := []
			for token in argv[i + 1].split(","):
				var parts := token.split("x")
				sizes.append(Vector2i(int(parts[0]), int(parts[1])))
			out["sizes"] = sizes
	return out

func _run() -> void:
	var args := _args()
	# get_current_rendering_method() only exists from Godot 4.4; the project
	# targets 4.3, where a static call would be a parse error at import.
	var renderer: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "?"))
	if RenderingServer.has_method("get_current_rendering_method"):
		renderer = str(RenderingServer.call("get_current_rendering_method"))
	print("engine=", Engine.get_version_info()["string"], " renderer=", renderer, " os=", OS.get_name())
	for size in args["sizes"]:
		await _profile(size, int(args["repeat"]), int(args["army"]), bool(args["hq"]), str(args["biome"]))
	print("DONE profile_select_move")
	quit(0)

func _profile(size: Vector2i, repeat: int, army: int = 0, hq: bool = false, biome: String = "") -> void:
	print("--- board ", size)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.require_order_confirmation = true
	# --hq: same 3D profile as a phone (Main enables it on mobile).
	main._default_high_quality_3d = hq
	if biome.is_empty():
		board.new_game(0,false,true,false,false,true,true,0,7,size)
	else:
		board.new_game(0,false,true,false,false,true,true,0,7,size,{},"clear",true,biome)
	print("hq=", hq, " biome=", biome)
	if army > 0:
		_add_army(board.state, army)
	print("units on board: ", (board.state["units"] as Array).size())
	var t := _us()
	main._open_battle_3d()
	_stats("open 3D (first)", [_us() - t])
	var view: Control = main.battle_3d_view
	# Where the first (cold) open goes: build phases and per-role unit cost of
	# the scene the view actually built, before any template existed.
	var first_scene: Node3D = view.get("_scene") as Node3D
	if first_scene != null:
		var first_stats: Dictionary = first_scene.get_meta("render_stats", {})
		var first_phases: Dictionary = first_stats.get("build_timings_us", {})
		for phase in first_phases:
			print("  first Terrain.build/%-18s %8.2f ms" % [str(phase), int(first_phases[phase]) / 1000.0])
		var first_units: Dictionary = first_stats.get("units", {})
		var first_roles: Dictionary = first_units.get("role_build_us", {})
		var first_counts: Dictionary = first_units.get("role_count", {})
		var first_keys := first_roles.keys()
		first_keys.sort_custom(func(a, b): return int(first_roles[a]) > int(first_roles[b]))
		for role in first_keys:
			print("  first role %-16s x%2d total=%8.2f ms" % [role, int(first_counts.get(role, 1)), int(first_roles[role]) / 1000.0])
	await process_frame
	# Steady-state per-frame work without input.
	var idle := []
	for i in range(repeat):
		t = _us()
		main._process(0.016)
		idle.append(_us() - t)
	_stats("Main._process idle", idle)
	var keys := []
	for i in range(repeat):
		t = _us()
		main._battle_summary_key()
		keys.append(_us() - t)
	_stats("_battle_summary_key", keys)
	var side: int = int(board.state["faction"])
	var chosen := {}
	var target := Vector2i(-1,-1)
	for unit in board.state["units"]:
		if unit is Dictionary and int(unit.get("faction",-1)) == side and int(unit.get("hp",0)) > 0:
			var moves: Dictionary = Hints.for_unit(board.state, str(unit["id"]))["moves"]
			if not moves.is_empty():
				chosen = unit
				target = moves.keys()[moves.size() - 1]
				break
	if chosen.is_empty():
		print("no movable unit")
		main.queue_free()
		return
	var hints := []
	for i in range(repeat):
		t = _us()
		Hints.for_unit(board.state, str(chosen["id"]))
		hints.append(_us() - t)
	_stats("TacticalHints.for_unit", hints)
	# Selection: first tap, then repeated select/deselect with the frame.
	var select_tap := []
	var select_frame := []
	for i in range(repeat):
		t = _us()
		view.tap_battle_cell(chosen["pos"])
		select_tap.append(_us() - t)
		t = _us()
		main._process(0.016)
		select_frame.append(_us() - t)
	_stats("select tap (3D)", select_tap)
	_stats("select next frame", select_frame)
	if board.selected_id != str(chosen["id"]):
		view.tap_battle_cell(chosen["pos"])
		main._process(0.016)
	# Breakdown of the selection path and of a full scene rebuild.
	var parts := {"_refresh_ranges": [], "_update_order_ui": [], "inspect_cell": [], "legal_intent": [], "Terrain.build": []}
	var terrain_script: Script = load("res://scripts/ui/BattleTerrain3D.gd")
	for i in range(mini(repeat, 10)):
		t = _us()
		view._refresh_ranges()
		parts["_refresh_ranges"].append(_us() - t)
		t = _us()
		view._update_order_ui()
		parts["_update_order_ui"].append(_us() - t)
		t = _us()
		view.inspect_cell(chosen["pos"], false)
		parts["inspect_cell"].append(_us() - t)
		t = _us()
		Orders3D.legal_intent(board.state, str(chosen["id"]), target)
		parts["legal_intent"].append(_us() - t)
		t = _us()
		var model: Node3D = terrain_script.build(board.state, str(chosen["id"]), side, false, false, false, false, false, view._high_quality_live)
		parts["Terrain.build"].append(_us() - t)
		if model != null:
			var phases: Dictionary = model.get_meta("render_stats", {}).get("build_timings_us", {})
			for phase in phases:
				var key: String = "Terrain.build/" + str(phase)
				if not parts.has(key):
					parts[key] = []
				parts[key].append(int(phases[phase]))
			model.free()
	for key in parts:
		_stats("  part " + key, parts[key])
	var sample: Node3D = terrain_script.build(board.state, str(chosen["id"]), side, false, false, false, false, false, view._high_quality_live)
	if sample != null:
		var unit_stats: Dictionary = sample.get_meta("render_stats", {}).get("units", {})
		var per_role: Dictionary = unit_stats.get("role_build_us", {})
		var counts: Dictionary = unit_stats.get("role_count", {})
		var roles := per_role.keys()
		roles.sort_custom(func(a, b): return int(per_role[a]) > int(per_role[b]))
		for role in roles:
			var line := "  role %-16s x%2d total=%7.2f ms each=%6.2f ms" % [role, int(counts.get(role,1)), per_role[role] / 1000.0, per_role[role] / 1000.0 / maxf(1.0, float(counts.get(role,1)))]
			report.append(line)
			print(line)
		sample.free()
	t = _us()
	view.tap_battle_cell(target)
	_stats("move preview tap", [_us() - t])
	t = _us()
	main._process(0.016)
	_stats("move preview frame", [_us() - t])
	var scene_before: int = view._scene.get_instance_id() if is_instance_valid(view._scene) else 0
	t = _us()
	view.tap_battle_cell(target)
	_stats("move confirm tap (engine)", [_us() - t])
	t = _us()
	main._process(0.016)
	_stats("move confirm frame (sync)", [_us() - t])
	# Real frames after the confirmation, including rendering (needs a
	# rendering driver, not --headless).
	var rendered := []
	for i in range(6):
		t = _us()
		await process_frame
		rendered.append(_us() - t)
	report.append("rendered frames after confirm (ms): " + str(rendered.map(func(v): return snappedf(v / 1000.0, 0.1))))
	print(report.back())
	var rebuilt: bool = is_instance_valid(view._scene) and view._scene.get_instance_id() != scene_before
	report.append("scene rebuilt after move: %s" % rebuilt)
	print("scene rebuilt after move: ", rebuilt)
	var refresh := []
	for i in range(mini(repeat, 10)):
		t = _us()
		view._refresh_from_board(true)
		refresh.append(_us() - t)
	_stats("_refresh_from_board (full)", refresh)
	view.close_view()
	main.queue_free()
	await process_frame

# Extra units on free passable cells: faction 0 from the west edge, faction 1
# from the east edge, so fog and the AI-facing layout stay plausible.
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
				var unit: Dictionary = Roles.make_unit("prof_%d_%d" % [side, added], side, cell, role)
				if unit.is_empty():
					continue
				state["units"].append(unit)
				taken[cell] = true
				added += 1
