extends SceneTree

# R1 #1857: cached terrain sectors must be identical, vertex by vertex, to a
# from-scratch build, including after a move that changes fog in some of them.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Context = preload("res://scripts/ui/G11BattleContextV25.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 CHUNK CACHE: " + label)

func _initialize() -> void:
	var biomes: Array = [Biomes.TEMPERATE, Biomes.WINTER, Biomes.DESERT, Biomes.URBAN, Biomes.CANYON, Biomes.COASTAL]
	for biome in biomes:
		for fog in [false, true]:
			for quality in [false, true]:
				var state: Dictionary = Context.make_state(0, biome)
				check(not state.is_empty(), "context state %s" % biome)
				if state.is_empty():
					continue
				if fog:
					state["fog_enabled"] = true
					state["explored"] = {"0": [], "1": []}
					state["contacts"] = {"0": {}, "1": {}}
				_compare(state, "%s fog=%s hq=%s" % [biome, str(fog), str(quality)], quality)
	_check_move_with_fog()
	if failures == 0:
		print("PASS R1 terrain chunk cache: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 CHUNK CACHE: %d of %d checks failed" % [failures, checks])
		quit(1)

# Build from an empty cache (reference), then twice more (cached); every
# sector and every public counter must match the reference exactly.
func _compare(state: Dictionary, label: String, quality: bool) -> void:
	Terrain.clear_chunk_cache()
	var reference: Node3D = Terrain.build(state, "", 0, false, false, false, false, false, quality)
	check(reference != null, "reference build " + label)
	if reference == null:
		return
	var ref_sig := _sectors(reference)
	var ref_stats := _public_stats(reference)
	reference.free()
	var hits_before := Terrain.chunk_cache_hits
	for i in range(2):
		var cached: Node3D = Terrain.build(state, "", 0, false, false, false, false, false, quality)
		check(_sectors(cached) == ref_sig, "cached sectors identical %s pass %d" % [label, i])
		check(_public_stats(cached) == ref_stats, "public counters identical %s pass %d" % [label, i])
		cached.free()
	check(Terrain.chunk_cache_hits > hits_before, "cache actually reused " + label)

func _check_move_with_fog() -> void:
	var terrain: Array = []
	for y in range(18):
		var row: Array = []
		row.resize(24)
		for x in range(24):
			row[x] = "road" if y == 8 else ("forest" if (x * 7 + y * 3) % 11 == 0 else ("water" if x < 2 else "plain"))
		terrain.append(row)
	var army: Array = [Roles.make_unit("S", 0, Vector2i(3, 8), "scout"), Roles.make_unit("E", 1, Vector2i(22, 16), "line")]
	var state: Dictionary = Session.start(army, terrain, 0, true)
	check(not state.is_empty(), "fog move state starts")
	if state.is_empty():
		return
	Terrain.clear_chunk_cache()
	var first: Node3D = Terrain.build(state, "S", 0)
	check(first != null, "fog move first build")
	if first == null:
		return
	first.free()
	var moved: Dictionary = Session.move(state, "S", Vector2i(7, 8))
	check(moved.get("valid", false), "scout moves along the road under fog")
	if not moved.get("valid", false):
		return
	var after: Dictionary = moved["state"]
	var hits_before := Terrain.chunk_cache_hits
	var cached: Node3D = Terrain.build(after, "S", 0)
	var cached_sig := _sectors(cached)
	var cached_stats := _public_stats(cached)
	cached.free()
	check(Terrain.chunk_cache_hits > hits_before, "unchanged sectors reused after move")
	check(Terrain.chunk_cache_misses > 0, "sectors whose fog changed were rebuilt")
	Terrain.clear_chunk_cache()
	var fresh: Node3D = Terrain.build(after, "S", 0)
	check(_sectors(fresh) == cached_sig, "post-move cached scene equals from-scratch scene")
	check(_public_stats(fresh) == cached_stats, "post-move counters equal from-scratch")
	fresh.free()

func _public_stats(scene: Node3D) -> Dictionary:
	var stats: Dictionary = (scene.get_meta("render_stats", {}) as Dictionary).duplicate(true)
	_strip_timings(stats)
	return stats

func _strip_timings(value: Variant) -> void:
	if value is Dictionary:
		for key in value.keys():
			if str(key).ends_with("_us"):
				value.erase(key)
			else:
				_strip_timings(value[key])

func _sectors(scene: Node3D) -> Array:
	var rows: Array = []
	for child in scene.get_children():
		if str(child.name).begins_with("Sector3D_"):
			rows.append(_node_sig(child, child))
	return rows

func _node_sig(root: Node, node: Node) -> Array:
	var row: Array = [str(root.get_path_to(node)), node.get_class(), node.get_meta_list()]
	for key in node.get_meta_list():
		row.append(node.get_meta(key))
	if node is Node3D:
		row.append_array([node.transform, node.visible])
	if node is MeshInstance3D:
		var mesh: Mesh = node.mesh
		row.append(mesh.get_surface_count() if mesh != null else -1)
		if mesh != null:
			for s in range(mesh.get_surface_count()):
				row.append(mesh.surface_get_arrays(s))
		var mat: Material = node.material_override
		if mat is BaseMaterial3D:
			row.append_array([mat.albedo_color, mat.roughness, mat.metallic, mat.cull_mode,
				mat.shading_mode, mat.vertex_color_use_as_albedo, mat.albedo_texture,
				mat.normal_enabled, mat.normal_texture, mat.uv1_scale])
		else:
			row.append(mat)
	var children: Array = []
	for child in node.get_children():
		children.append(_node_sig(root, child))
	row.append(children)
	return row
