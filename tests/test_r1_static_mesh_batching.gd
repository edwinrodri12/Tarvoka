extends SceneTree

# R1 #1857: merging same-material static meshes of live building models.
# For real approved sculpts (infantry barracks, civil city at every LOD):
# - fewer draw surfaces;
# - every named container, its metadata and the root metadata survive;
# - same local bounds;
# - the rendered image (OpenGL, same camera, light and shadow) matches the
#   per-piece original within float rounding.
# Then the live 3D battle uses batched sites, including the runtime city LOD.
const Batcher = preload("res://scripts/ui/StaticMeshBatcher.gd")
const Barracks = preload("res://scripts/ui/InfantryBarracksBattle3D.gd")
const City = preload("res://scripts/ui/CivilianCityBattle3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")

var checks := 0
var failures := 0
var view: SubViewport
var camera: Camera3D

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 STATIC BATCH: " + label)

func _initialize() -> void:
	call_deferred("_run")

func _surfaces(node: Node) -> int:
	var total := 0
	if node is MeshInstance3D and node.visible and node.mesh != null:
		total += node.mesh.get_surface_count()
	for child in node.get_children():
		total += _surfaces(child)
	return total

func _containers(root: Node, node: Node, out: Dictionary) -> void:
	for child in node.get_children():
		if not child is MeshInstance3D:
			var metas := {}
			for key in child.get_meta_list():
				metas[key] = var_to_str(child.get_meta(key))
			out[str(root.get_path_to(child))] = [child.get_class(), metas]
		_containers(root, child, out)

func _bounds(node: Node, xf: Transform3D, box: Array) -> void:
	for child in node.get_children():
		if not child is Node3D or not child.visible:
			continue
		var t: Transform3D = xf * child.transform
		if child is MeshInstance3D and child.mesh != null:
			var aabb: AABB = t * child.mesh.get_aabb()
			box[0] = aabb if box[0] == null else (box[0] as AABB).merge(aabb)
		_bounds(child, t, box)

func _root_meta(node: Node) -> Dictionary:
	var out := {}
	for key in node.get_meta_list():
		if not str(key).begins_with("static_mesh"):
			out[key] = var_to_str(node.get_meta(key))
	return out

func _render(model: Node3D) -> Image:
	view.add_child(model)
	for i in range(4):
		await process_frame
	var image: Image = view.get_texture().get_image()
	view.remove_child(model)
	return image

func _compare(a: Image, b: Image) -> Array:
	var differing := 0
	var total_diff := 0.0
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var ca: Color = a.get_pixel(x, y)
			var cb: Color = b.get_pixel(x, y)
			var d: float = maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
			total_diff += d
			if d > 8.0 / 255.0:
				differing += 1
	var n: int = a.get_width() * a.get_height()
	return [float(differing) / n, total_diff / n]

# Share of pixels that are not the plain background: proves the compared
# frame actually shows the building (an empty frame would compare equal).
func _coverage(image: Image) -> float:
	var background := Color("#263f50")
	var hits := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c: Color = image.get_pixel(x, y)
			if absf(c.r - background.r) + absf(c.g - background.g) + absf(c.b - background.b) > 0.06:
				hits += 1
	return float(hits) / float((image.get_height() / 2) * (image.get_width() / 2))

func _case(label: String, builder: Callable) -> void:
	var original: Node3D = builder.call()
	var batched: Node3D = builder.call()
	check(original != null and batched != null, label + " builds")
	if original == null or batched == null:
		return
	var before_meta := _root_meta(batched)
	var before_containers := {}
	_containers(batched, batched, before_containers)
	var before_box: Array = [null]
	_bounds(batched, Transform3D.IDENTITY, before_box)
	var stats: Dictionary = Batcher.batch(batched)
	var after_containers := {}
	_containers(batched, batched, after_containers)
	var after_box: Array = [null]
	_bounds(batched, Transform3D.IDENTITY, after_box)
	var s_before := _surfaces(original)
	var s_after := _surfaces(batched)
	check(s_after * 2 < s_before, "%s surfaces %d -> %d" % [label, s_before, s_after])
	var kept_all := true
	for path in before_containers:
		if not after_containers.has(path) or after_containers[path] != before_containers[path]:
			kept_all = false
	check(kept_all, label + " named containers and their metadata kept")
	check(_root_meta(batched) == before_meta, label + " root metadata unchanged")
	check(before_box[0] != null and after_box[0] != null and (before_box[0] as AABB).position.is_equal_approx((after_box[0] as AABB).position) and (before_box[0] as AABB).size.is_equal_approx((after_box[0] as AABB).size), label + " same bounds")
	var frame_a: Image = await _render(original)
	var frame_b: Image = await _render(batched)
	var diff: Array = _compare(frame_a, frame_b)
	var covered: float = _coverage(frame_a)
	check(covered > 0.03, "%s model visible in the comparison frame (%.1f%%)" % [label, covered * 100.0])
	print("R1_STATIC_BATCH %-26s surfaces %4d -> %3d merged=%d batches=%d coverage=%.1f%% differing=%.4f%% mean=%.5f" % [label, s_before, s_after, int(stats["merged_meshes"]), int(stats["batches"]), covered * 100.0, float(diff[0]) * 100.0, diff[1]])
	check(float(diff[0]) < 0.002 and float(diff[1]) < 0.002, label + " renders like the per-piece original")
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
	env.environment.background_color = Color("#263f50")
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
	camera.size = 3.2
	view.add_child(camera)
	camera.position = Vector3(2.4, 2.6, 2.4)
	camera.look_at(Vector3(0, 0.35, 0))
	camera.current = true
	for level in [1, 2, 3]:
		for damage in [0, 2, 4]:
			await _case("barracks L%d D%d" % [level, damage], func() -> Node3D: return Barracks.build(level, 2, damage))
	for lod in [0, 2]:
		for tier in [1, 3]:
			for damage in [0, 3]:
				await _case("city T%d D%d LOD%d" % [tier, damage, lod], func() -> Node3D: return City.build(tier, 1, damage, lod))
	await _check_live_battle()
	view.free()
	Cache.clear()
	await process_frame
	if failures == 0:
		print("PASS R1 static mesh batching: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 STATIC BATCH: %d of %d checks failed" % [failures, checks])
		quit(1)

func _check_live_battle() -> void:
	# The stand-ins: the finished buildings of an ordinary battle are one mesh.
	preload("res://tests/reduced_models.gd").buildings()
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
	var batched_sites := 0
	var cities: Array = []
	for child in scene.get_children():
		if str(child.name).begins_with("Instalacion3D_factory") or str(child.name).begins_with("Instalacion3D_city"):
			var holder: Node = child
			for node in [child] + child.find_children("*", "Node3D", true, false):
				if int(node.get_meta("static_mesh_batches", 0)) > 0:
					batched_sites += 1
					if str(node.get_meta("site_kind", "")) == "city":
						cities.append(node)
					break
	check(batched_sites >= 2, "live battle sites are batched (%d)" % batched_sites)
	# Runtime city LOD swap keeps batching and the approved art count.
	if not cities.is_empty():
		var city: Node3D = cities[0]
		var art: int = int(city.get_meta("actual_3d_meshes", 0))
		check(City.set_runtime_detail(city, 0), "runtime LOD 0 swap")
		check(int(city.get_meta("static_mesh_batches", 0)) > 0, "runtime LOD keeps batching")
		check(int(city.get_meta("actual_3d_meshes", 0)) > art, "art count reflects full detail")
		check(_surfaces(city) * 3 < int(city.get_meta("actual_3d_meshes", 0)), "full detail drawn with far fewer surfaces")
	main.battle_3d_view.close_view(false)
	main.free()
	await process_frame
