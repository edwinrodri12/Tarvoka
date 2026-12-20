extends SceneTree

# R1 #1857: merging same-material static pieces of battle unit models.
# For every tank variant the battle can build (quality levels, finish,
# factions):
# - posing a copy through every sampled kind/progress/heading changes ONLY
#   nodes named by UnitModelTemplateCache.dynamic_names (the rig's own parts);
# - the merged model keeps its rig, keeps every moving part, and has far
#   fewer surfaces;
# - the rendered image (OpenGL, light and shadow) equals the per-piece
#   original in rest, move, attack, hit and damaged poses;
# Then a real Main battle shows merged tanks and poses them.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Batcher = preload("res://scripts/ui/StaticMeshBatcher.gd")
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")
const G13 = preload("res://scripts/ui/G13MobileAirDefenseV1.gd")
const Contact = preload("res://scripts/ui/InfantryGroundContact.gd")
const EngineerV17 = preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")

var checks := 0
var failures := 0
var view: SubViewport
var camera: Camera3D
const BACKGROUND := Color("#263f50")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 UNIT BATCH: " + label)

func _initialize() -> void:
	call_deferred("_run")

func _surfaces(node: Node) -> int:
	var total := 0
	if node is Node3D and not (node as Node3D).visible:
		return 0
	if node is MeshInstance3D and node.mesh != null:
		total += node.mesh.get_surface_count()
	elif node is GeometryInstance3D:
		total += 1
	for child in node.get_children():
		total += _surfaces(child)
	return total

func _pose(role: String) -> Callable:
	return func(p: Node3D, k: String, t: float, h: Vector2i) -> void: Models.pose_model(role, p, k, t, h)

func _restore(role: String) -> Callable:
	return func(p: Node3D) -> void: Models.restore_model_pose(role, p)

func _render(model: Node3D) -> Image:
	view.add_child(model)
	for i in range(3):
		await process_frame
	var image: Image = view.get_texture().get_image()
	view.remove_child(model)
	return image

func _compare(a: Image, b: Image) -> Array:
	var differing := 0
	var covered := 0
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var ca: Color = a.get_pixel(x, y)
			var cb: Color = b.get_pixel(x, y)
			if maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b))) > 8.0 / 255.0:
				differing += 1
			if absf(ca.r - BACKGROUND.r) + absf(ca.g - BACKGROUND.g) + absf(ca.b - BACKGROUND.b) > 0.06:
				covered += 1
	var n: float = float(a.get_width() * a.get_height())
	return [differing / n, covered / n]

func _variant(role: String, faction: int, finish: bool, level: int, render: bool) -> void:
	var label := "%s f%d %s L%d" % [role, faction, "finish" if finish else "plain", level]
	# Reference: the battle art before merging (head V5 for infantry).
	var original: Node3D = Cache.battle_art(role, Models.build(role, faction, finish, level))
	if original == null:
		check(false, label + " builds")
		return
	var declared: Dictionary = Cache.dynamic_names(role)
	var discovered: Dictionary = Batcher.discover_dynamic(original, _pose(role), _restore(role))
	var outside: Array = []
	for node in discovered:
		if not declared.has(str(node.name)):
			outside.append(str(node.name))
	check(outside.is_empty(), "%s: rig changes only declared parts %s" % [label, str(outside)])
	var batched: Node3D = Cache.battle_ready(role, Models.build(role, faction, finish, level))
	var before := _surfaces(original)
	var after := _surfaces(batched)
	# Battle detail levels must drop clearly; small cache variants just fewer.
	# Tank: >30%. G13 L13: >25% of ALL surfaces (its hidden muzzle flash and
	# smoke cards are counted here but are never merged; visible 138 -> 78).
	var ok_drop: bool = after < before
	if role == "tank" and level in [31, 6]:
		ok_drop = after * 10 < before * 7
	elif role == "mobile_aa" and level == 13:
		ok_drop = after * 4 < before * 3
	check(ok_drop, "%s surfaces %d -> %d" % [label, before, after])
	check(int(batched.get_meta("static_mesh_batches", 0)) > 0, label + " merged")
	if role == "tank":
		check(TankRig.has_rig(batched), label + " rig kept")
	elif role == "mobile_aa":
		check(G13.has_model(batched), label + " G13 identity kept")
	elif role in Cache.INFANTRY_ROLES:
		_check_infantry(role, faction, finish, level, original, batched, label)
	for name in declared:
		if original.find_child(name, true, false) != null:
			check(batched.find_child(name, true, false) != null, "%s keeps %s" % [label, name])
	# Posing the merged model changes the same declared parts and nothing else.
	var after_dynamic: Dictionary = Batcher.discover_dynamic(batched, _pose(role), _restore(role))
	for node in after_dynamic:
		check(declared.has(str(node.name)), "%s merged model: %s changes" % [label, node.name])
	var worst := 0.0
	# A soldier is ~1/3 the size of a vehicle: frame it closer so it fills the
	# image as much as a tank and the pixel comparison stays as demanding.
	var infantry: bool = role in Cache.INFANTRY_ROLES
	camera.size = 2.2 if infantry else 6.0
	# The plain (L6) attack helicopter is a slim silhouette: frame it closer.
	if role == "attack_heli" and level == 6:
		camera.size = 4.0
	camera.look_at_from_position(Vector3(4.6, 4.2, 4.6) * (0.45 if infantry else 1.0) + Vector3(0, 0.55 if infantry else 0.0, 0), Vector3(0, 0.55 if infantry else 0.9, 0))
	if render:
		var poses: Array = [["idle", 0.0], ["move", 0.35], ["attack", 0.42], ["hit_bullet", 0.3], ["hit_explosion", 0.5], ["damaged", 0.4], ["move", 1.0]]
		if role == "mobile_aa":
			poses = [["idle", 0.0], ["move", 0.35], ["attack_air", 0.3], ["attack_air", 0.62], ["move", 1.0]]
		for spec in poses:
			Models.pose_model(role, original, spec[0], spec[1], Vector2i(1, 0))
			Models.pose_model(role, batched, spec[0], spec[1], Vector2i(1, 0))
			var result: Array = _compare(await _render(original), await _render(batched))
			worst = maxf(worst, float(result[0]))
			check(float(result[1]) > 0.04, "%s %s visible in frame (%.1f%%)" % [label, spec[0], float(result[1]) * 100.0])
			check(float(result[0]) < 0.002, "%s %s %.2f renders like the original (%.4f%%)" % [label, spec[0], spec[1], float(result[0]) * 100.0])
	print("R1_UNIT_BATCH %-24s surfaces %4d -> %3d moving=%d worst_diff=%.4f%%" % [label, before, after, discovered.size(), worst * 100.0])
	original.free()
	batched.free()

func _run() -> void:
	view = SubViewport.new()
	view.size = Vector2i(480, 360)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = BACKGROUND
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#dce8ef")
	env.environment.ambient_light_energy = 0.41
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56, -36, 0)
	sun.light_energy = 1.06
	sun.shadow_enabled = true
	view.add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.0
	view.add_child(camera)
	camera.position = Vector3(4.6, 4.2, 4.6)
	camera.look_at(Vector3(0, 0.9, 0))
	camera.current = true
	# Battle levels: 31 (high quality), 6 (plain); 8 and 13 are cache variants.
	for level in [31, 6, 8, 13]:
		for finish in [true, false]:
			for faction in [0, 1]:
				await _variant("tank", faction, finish, level, faction == 0 or level == 31)
	# Infantry: 8 (Android for scout/urban/antitank/engineer), 13 (Android for
	# the other specialists) and 6 (plain).
	for role in Cache.INFANTRY_ROLES:
		for level in [8, 13, 6]:
			await _variant(role, 0, level != 6, level, level != 6)
	# G13 mobile AA: 13 is the Android high-quality level, 8 and 6 the others.
	for level in [13, 8, 6]:
		for faction in [0, 1]:
			await _variant("mobile_aa", faction, true, level, faction == 0 or level == 13)
	# 19-dic: A01 attack helicopter, G15 EW and G16 logistics (13 = high
	# quality, 6 = plain; both are the battle levels of these roles).
	for role in ["attack_heli", "ew_mobile", "logistics_mobile"]:
		for level in [13, 6]:
			for faction in [0, 1]:
				await _variant(role, faction, level != 6, level, faction == 0 or level == 13)
	await _check_live_battle()
	view.free()
	Cache.clear()
	await process_frame
	if failures == 0:
		print("PASS R1 unit static batching: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 UNIT BATCH: %d of %d checks failed" % [failures, checks])
		quit(1)

func _check_live_battle() -> void:
	Cache.clear()
	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.new_game(0, false, true, false, false, true, true, 0, 7, Vector2i(10, 8))
	main._open_battle_3d()
	for i in range(4):
		await process_frame
	var scene: Node = main.battle_3d_view._scene
	var tanks := 0
	for child in scene.find_children("Unidad3D_*", "Node3D", true, false):
		if TankRig.has_rig(child):
			tanks += 1
			check(int(child.get_meta("static_mesh_batches", 0)) > 0, "live tank %s merged" % child.name)
			for spec in [["move", 0.5], ["attack", 0.4], ["hit_explosion", 0.5]]:
				check(Models.pose_model("tank", child, spec[0], spec[1], Vector2i(0, 1)), "live tank %s poses %s" % [child.name, spec[0]])
			Models.restore_model_pose("tank", child)
	check(tanks > 0, "live battle shows tanks (%d)" % tanks)
	main.battle_3d_view.close_view(false)
	main.free()
	await process_frame

# Infantry: feet still follow a sloped tile exactly like the original (the
# soles are read by name), and the engineer keeps its V17 armor identity.
func _check_infantry(role: String, faction: int, finish: bool, level: int, original: Node3D, batched: Node3D, label: String) -> void:
	check(EngineerV17.has_model(batched) == EngineerV17.has_model(original), label + " engineer armor identity unchanged")
	var slope: Callable = func(x: float, z: float) -> float: return 0.08 * x - 0.05 * z
	var a: Node3D = Cache.battle_art(role, Models.build(role, faction, finish, level))
	var b: Node3D = Cache.battle_ready(role, Models.build(role, faction, finish, level))
	var want: Dictionary = Contact.align_rest(a, Vector3.ZERO, 1.2, slope)
	var got: Dictionary = Contact.align_rest(b, Vector3.ZERO, 1.2, slope)
	check(want.is_empty() == got.is_empty(), "%s ground contact available as before (%s)" % [label, str(not want.is_empty())])
	if not want.is_empty() and not got.is_empty():
		check(is_equal_approx(float(want["correction"]), float(got["correction"])), "%s feet aligned identically %.4f vs %.4f" % [label, float(want["correction"]), float(got["correction"])])
	a.free()
	b.free()
