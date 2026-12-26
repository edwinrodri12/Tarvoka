extends SceneTree

# R1 #1857: cached site models (civil city, command HQ, infantry barracks)
# must equal a fresh build by value, stay independent per instance and
# keep the city's runtime LOD swap working.
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const City = preload("res://scripts/ui/CivilianCityBattle3D.gd")
const HQ = preload("res://scripts/ui/HeadquartersBattle3D.gd")
const Barracks = preload("res://scripts/ui/InfantryBarracksBattle3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 SITE CACHE: " + label)

func _initialize() -> void:
	Cache.clear()
	var specs: Array = []
	for faction in [-1, 0, 3, 7]:
		for damage in [0, 2, 4]:
			specs.append(["city", [1, faction, damage, 2], func(): return City.build(1, faction, damage, 2)])
			specs.append(["city0", [2, faction, damage, 0], func(): return City.build(2, faction, damage, 0)])
			specs.append(["hq", [1, faction, damage], func(): return HQ.build(1, faction, damage)])
			specs.append(["barracks", [1, faction, damage], func(): return Barracks.build(1, faction, damage)])
	var timing := {}
	for spec in specs:
		var label := "%s %s" % [spec[0], str(spec[1])]
		var builder: Callable = spec[2]
		var a: Node3D = builder.call()
		var b: Node3D = builder.call()
		if a == null:
			check(b == null, "consistent null " + label)
			continue
		var sig := _signature(a, a)
		check(sig == _signature(b, b), "deterministic " + label)
		var key := "test_%s|%s" % [spec[0], str(spec[1])]
		var t0 := Time.get_ticks_usec()
		var miss: Node3D = Cache.cached(key, builder)
		var miss_us := Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
		var hit: Node3D = Cache.cached(key, builder)
		var hit_us := Time.get_ticks_usec() - t0
		check(_signature(miss, miss) == sig, "miss equals fresh " + label)
		check(_signature(hit, hit) == sig, "cached equals fresh " + label)
		check(Cache._templates.has(key), "passes guard " + label)
		var row: Array = timing.get(spec[0], [0, 0, 0])
		timing[spec[0]] = [row[0] + miss_us, row[1] + hit_us, row[2] + 1]
		for node in [a, b, miss, hit]:
			node.free()
	for kind in timing:
		var row: Array = timing[kind]
		print("R1_SITE %s avg_miss_ms=%.2f avg_hit_ms=%.2f" % [kind, row[0] / 1000.0 / row[2], row[1] / 1000.0 / row[2]])
	_check_city_lod_independent()
	_check_live_scene()
	if failures == 0:
		print("PASS R1 site template cache: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 SITE CACHE: %d of %d checks failed" % [failures, checks])
		quit(1)

func _check_city_lod_independent() -> void:
	var state := _economy_state()
	var city_site: Dictionary = {}
	for site in state["economy"]["sites"]:
		if site["kind"] == "city" and int(site.get("owner", -1)) == -1:
			city_site = site
	check(not city_site.is_empty(), "neutral city present")
	if city_site.is_empty():
		return
	var first: Node3D = City.build_site(state, city_site, -1, 2)
	var second: Node3D = City.build_site(state, city_site, -1, 2)
	var second_sig := _signature(second, second)
	check(City.set_runtime_detail(first, 0), "cached city swaps to detailed LOD")
	check(int(first.get_meta("city_lod", -1)) == 0, "LOD recorded on the swapped instance")
	check(_signature(second, second) == second_sig, "other instance untouched by LOD swap")
	var fresh: Node3D = City.build(int(first.get_meta("visual_level", 1)), int(first.get_meta("visual_faction", -1)), int(first.get_meta("visual_damage_stage", 0)), 0)
	check(fresh != null, "fresh detailed city")
	first.free()
	second.free()
	if fresh != null:
		fresh.free()

func _check_live_scene() -> void:
	# The stand-ins: an ordinary battle does not make them any more.
	preload("res://tests/reduced_models.gd").buildings()
	var state := _economy_state()
	Cache.clear()
	Terrain.clear_chunk_cache()
	var reference: Node3D = Terrain.build(state, "", 0)
	var ref_sig := _sites(reference)
	check(ref_sig.size() >= 4, "live scene draws sites")
	reference.free()
	var hits_before := Cache.hits
	var cached: Node3D = Terrain.build(state, "", 0)
	check(_sites(cached) == ref_sig, "second live scene sites equal first")
	check(Cache.hits > hits_before, "live scene reused site templates")
	cached.free()

func _economy_state() -> Dictionary:
	var terrain: Array = []
	for y in range(8):
		var row: Array = []
		row.resize(10)
		row.fill("plain")
		terrain.append(row)
	var army: Array = [Roles.make_unit("A", 0, Vector2i(1, 1), "line"), Roles.make_unit("B", 1, Vector2i(8, 6), "line")]
	return Session.start(army, terrain, 0, false, true, true)

func _sites(scene: Node3D) -> Array:
	var rows: Array = []
	for child in scene.get_children():
		if str(child.name).begins_with("Instalacion3D_"):
			rows.append(_signature(child, child))
	return rows

func _meta_value(value: Variant) -> Variant:
	if value is Resource:
		return "RES:" + value.get_class()
	if value is Array:
		return value.map(func(item): return _meta_value(item))
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _meta_value(value[key])
		return out
	return value

func _material_value(material: Material) -> Variant:
	if material == null:
		return null
	var row: Array = [material.get_class()]
	if material is BaseMaterial3D:
		row.append_array([material.albedo_color, material.metallic, material.roughness,
			material.emission_enabled, material.emission, material.transparency,
			material.shading_mode, material.cull_mode, material.albedo_texture != null,
			material.vertex_color_use_as_albedo])
	return row

func _mesh_value(mesh: Mesh) -> Variant:
	if mesh == null:
		return null
	var row: Array = [mesh.get_class(), mesh.get_surface_count(), mesh.get_aabb()]
	for s in range(mesh.get_surface_count()):
		row.append(_material_value(mesh.surface_get_material(s)))
		if mesh is ArrayMesh:
			row.append(mesh.surface_get_array_len(s))
	return row

# Unnamed nodes get engine names like "@Node3D@12" that differ between any
# two builds, and packing stores them as "_Node3D_12"; nothing can address
# them by name, so compare the structure, not that counter.
var _auto_name := RegEx.create_from_string("[@_](Node3D|Node|MeshInstance3D|MultiMeshInstance3D)[@_]\\d+")

func _signature(root: Node, node: Node) -> Array:
	var row: Array = [_auto_name.sub(str(root.get_path_to(node)), "@$1@", true), node.get_class()]
	if node is Node3D:
		row.append_array([node.transform, node.visible])
	if node is GeometryInstance3D:
		row.append_array([node.cast_shadow, node.visibility_range_end, _material_value(node.material_override)])
	if node is MeshInstance3D:
		row.append(_mesh_value(node.mesh))
		for s in range(node.get_surface_override_material_count()):
			row.append(_material_value(node.get_surface_override_material(s)))
	if node is MultiMeshInstance3D:
		var mm: MultiMesh = node.multimesh
		row.append([mm.instance_count, _mesh_value(mm.mesh)] if mm != null else null)
	var metas: Array = []
	for key in node.get_meta_list():
		var value: Variant = node.get_meta(key)
		metas.append([key, "OBJ" if Cache._points_at_object(value) else _meta_value(value)])
	row.append(metas)
	var rows: Array = [row]
	for child in node.get_children():
		rows.append_array(_signature(root, child))
	return rows
