extends SceneTree

# R1 #1857: cached unit model templates must be indistinguishable from a
# fresh Models.build(), independent per instance, and faster.
const TankFX = preload("res://scripts/ui/TankFXV17.gd")
const TankHit = preload("res://scripts/ui/TankHitReactionV30.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 TEMPLATE CACHE: " + label)

func _initialize() -> void:
	preload("res://tests/reduced_models.gd").units()
	Cache.clear()
	# Fourth field: expected to pass the safety guard. G13 keeps only review
	# resources in metadata (shared like meshes); A01 keeps node references
	# and must be refused even if it were ever allowlisted.
	var specs: Array = [["tank",true,31,true],["tank",true,8,true],["tank",false,6,true],["tank",true,13,true],["mobile_aa",true,6,true],["mobile_aa",true,8,true],["mobile_aa",true,13,true]]
	for spec in specs:
		for faction in [0,1]:
			var label := "%s/%d/%s/%d" % [spec[0], faction, str(spec[1]), spec[2]]
			var fresh_a: Node3D = Cache.battle_ready(spec[0], Models.build(spec[0], faction, spec[1], spec[2]))
			var fresh_b: Node3D = Cache.battle_ready(spec[0], Models.build(spec[0], faction, spec[1], spec[2]))
			var sig_a := _signature(fresh_a, fresh_a)
			# Determinism: if builds varied per call, caching would remove
			# visual variety between units. They must be value-identical.
			check(sig_a == _signature(fresh_b, fresh_b), "deterministic build " + label)
			var t0 := Time.get_ticks_usec()
			var first: Node3D = Cache.build(spec[0], faction, spec[1], spec[2])
			var miss_us := Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
			var second: Node3D = Cache.build(spec[0], faction, spec[1], spec[2])
			var hit_us := Time.get_ticks_usec() - t0
			var third: Node3D = Cache.build(spec[0], faction, spec[1], spec[2])
			check(_signature(first, first) == sig_a, "miss result equals fresh " + label)
			check(_signature(second, second) == sig_a, "cached instance equals fresh " + label)
			check(_owners_clear(second), "cached instance has no owner links " + label)
			var cached: bool = Cache._templates.has(Cache.key_for(spec[0], faction, spec[1], spec[2]))
			check(cached == spec[3], "guard decision " + label)
			if spec[3]:
				check(second != third and _first_mesh(second) == _first_mesh(third), "distinct nodes, shared meshes " + label)
			else:
				check(Cache._rejected.has(Cache.key_for(spec[0], faction, spec[1], spec[2])), "refused template recorded " + label)
			_check_independent(second, third, label)
			print("R1_TEMPLATE %s miss_ms=%.2f hit_ms=%.2f" % [label, miss_us / 1000.0, hit_us / 1000.0])
			if spec[0] == "tank" and spec[2] == 31:
				# R1 19-dic: the phone's high-quality tank (FX node tables in
				# metadata) used to be refused and rebuilt on every move.
				check(hit_us * 20 < miss_us, "HQ tank L31 instance at least 20x faster than build " + label)
				# `second` was just edited by _check_independent: pose the untouched
				# cached copy and use the miss result as the bystander.
				_check_fx_refs(fresh_a, third, first, label)
			if spec[0] == "tank" and spec[2] == 8:
				check(hit_us * 3 < miss_us, "tank LOD8 instance at least 3x faster than build " + label)
			for node in [fresh_a, fresh_b, first, second, third]:
				node.free()
	# Roles outside the allowlist always build directly and are never cached.
	var before := Cache.template_count()
	# Patrol animates its ShaderMaterial (`phase`): never cached.
	var patrol: Node3D = Cache.build("patrol", 0, true, 13)
	check(patrol != null and Cache.template_count() == before, "non-allowlisted role is not cached")
	patrol.free()
	# Node references inside the model are re-pointed per instance; anything
	# outside it (would point at the template or another model) is refused.
	var risky := Node3D.new()
	var part := Node3D.new()
	risky.add_child(part)
	risky.set_meta("parts", [part])
	var ref_rows: Array = []
	check(Cache._cacheable(risky, risky, [], ref_rows) and ref_rows.size() == 1, "internal node references are re-pointed per instance")
	var outsider := Node3D.new()
	risky.set_meta("parts", [part, outsider])
	check(not Cache._cacheable(risky, risky, []), "references outside the model are never cached")
	risky.set_meta("parts", {"a": Callable(outsider, "free")})
	check(not Cache._cacheable(risky, risky, []), "callables in metadata are never cached")
	outsider.free()
	risky.set_meta("parts", [StandardMaterial3D.new()])
	check(Cache._cacheable(risky, risky, []), "resource metadata is shared like meshes")
	# A01 (third batch): its node references are internal and re-pointed.
	var drone: Node3D = Models.build("uav_recon", 0, true, 13)
	var drone_refs: Array = []
	check(Cache.supports("uav_recon") and Cache._cacheable(drone, drone, [], drone_refs) and not drone_refs.is_empty(), "A01 internal references are re-pointed")
	drone.free()
	risky.set_meta("parts", ["plain"])
	var rows: Array = []
	check(Cache._cacheable(risky, risky, rows) and rows.size() == 1, "plain container metadata is copied per instance")
	risky.free()
	_check_live_build()
	if failures == 0:
		print("PASS R1 unit model template cache: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 TEMPLATE CACHE: %d of %d checks failed" % [failures, checks])
		quit(1)

func _check_independent(a: Node3D, b: Node3D, label: String) -> void:
	var mesh_a := _first_mesh_node(a)
	var mesh_b := _first_mesh_node(b)
	mesh_a.visible = not mesh_a.visible
	mesh_a.position += Vector3(0.5, 0, 0)
	check(mesh_b.visible != mesh_a.visible and mesh_b.position != mesh_a.position, "node state independent " + label)
	var container := _find_container_meta(a)
	if not container.is_empty():
		var node_a: Node = a.get_node(container[0])
		var node_b: Node = b.get_node(container[0])
		var value_a: Variant = node_a.get_meta(container[1])
		var original: Variant = node_b.get_meta(container[1]).duplicate(true)
		if value_a is Array:
			value_a.append("mutated")
		else:
			value_a["mutated"] = true
		check(node_b.get_meta(container[1]) == original, "metadata containers independent " + label)

func _check_live_build() -> void:
	var terrain: Array = []
	for y in range(8):
		var row: Array = []
		row.resize(10)
		row.fill("plain")
		terrain.append(row)
	var army: Array = []
	for i in range(6):
		army.append(Roles.make_unit("T%d" % i, i % 2, Vector2i(i, 2 + i % 2), "tank"))
	army.append(Roles.make_unit("AA", 0, Vector2i(7, 5), "mobile_aa"))
	army.append(Roles.make_unit("L", 1, Vector2i(8, 6), "line"))
	var state: Dictionary = Session.start(army, terrain, 0)
	Cache.clear()
	var signatures: Array = []
	var units_us: Array = []
	for pass_index in range(2):
		var scene: Node3D = Terrain.build(state, "", 0)
		check(scene != null, "terrain build %d" % pass_index)
		var stats: Dictionary = scene.get_meta("render_stats")["units"]
		check(int(stats["visible"]) == army.size() and int(stats["native_models"]) == army.size(), "all units native %d" % pass_index)
		var per_unit: Array = []
		for unit in army:
			var node: Node3D = scene.find_child("Unidad3D_%s" % unit["id"], true, false) as Node3D
			check(node != null, "unit node present %s" % unit["id"])
			if node != null:
				per_unit.append(_signature(node, node))
		signatures.append(per_unit)
		units_us.append(int(scene.get_meta("render_counters", {}).get("build_timings_us", {}).get("units", 0)) if scene.has_meta("render_counters") else 0)
		scene.free()
	check(signatures[0] == signatures[1], "second live build identical to first")
	check(Cache.hits > 0, "second live build reused templates")
	print("R1_TEMPLATE live hits=%d misses=%d templates=%d" % [Cache.hits, Cache.misses, Cache.template_count()])

func _find_container_meta(root: Node) -> Array:
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for meta in node.get_meta_list():
			var value: Variant = node.get_meta(meta)
			if (value is Array or value is Dictionary) and not Cache._points_at_object(value):
				return [root.get_path_to(node), meta]
		stack.append_array(node.get_children())
	return []

func _owners_clear(node: Node) -> bool:
	for child in node.get_children():
		if child.owner != null or not _owners_clear(child):
			return false
	return true

func _first_mesh_node(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and node.mesh != null:
		return node
	for child in node.get_children():
		var found := _first_mesh_node(child)
		if found != null:
			return found
	return null

func _first_mesh(node: Node) -> Mesh:
	var found := _first_mesh_node(node)
	return found.mesh if found != null else null

func _material_value(material: Material) -> Variant:
	if material == null:
		return null
	var row: Array = [material.get_class(), material.render_priority]
	if material is BaseMaterial3D:
		row.append_array([material.albedo_color, material.metallic, material.roughness,
			material.emission_enabled, material.emission, material.emission_energy_multiplier,
			material.transparency, material.shading_mode, material.cull_mode,
			material.billboard_mode, material.albedo_texture != null,
			material.normal_enabled, material.vertex_color_use_as_albedo])
	elif material is ShaderMaterial:
		row.append(material.shader)
	return row

func _mesh_value(mesh: Mesh) -> Variant:
	if mesh == null:
		return null
	var row: Array = [mesh.get_class(), mesh.get_surface_count(), mesh.get_aabb()]
	for s in range(mesh.get_surface_count()):
		row.append(_material_value(mesh.surface_get_material(s)))
		if mesh is ArrayMesh:
			row.append(mesh.surface_get_array_len(s))
			row.append(mesh.surface_get_array_index_len(s))
	return row

# Resources kept in metadata are compared by type: two fresh builds always
# create distinct resource objects, and cached instances share them.
func _meta_value(value: Variant) -> Variant:
	if value is Resource:
		return "RES:" + value.get_class()
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(_meta_value(item))
		return out
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _meta_value(value[key])
		return out
	return value

func _signature(root: Node, node: Node) -> Array:
	var row: Array = [str(root.get_path_to(node)), node.get_class(), node.process_mode]
	if node is Node3D:
		row.append_array([node.transform, node.visible, node.top_level])
	if node is GeometryInstance3D:
		row.append_array([node.cast_shadow, node.layers, node.visibility_range_begin,
			node.visibility_range_end, node.lod_bias, node.transparency,
			_material_value(node.material_override)])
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
		# Node references are compared by their path inside the model.
		metas.append([key, Cache._encode_refs(root, value, [true]) if Cache._points_at_object(value) else _meta_value(value)])
	row.append(metas)
	var rows: Array = [row]
	for child in node.get_children():
		rows.append_array(_signature(root, child))
	return rows

# The FX tables of the cached HQ tank address its own nodes: posing impacts,
# smoke and fire gives the same result as on a fresh build, and never touches
# another instance.
func _check_fx_refs(fresh: Node3D, a: Node3D, b: Node3D, label: String) -> void:
	var refs: Array = Cache.referenced_nodes(a)
	check(refs.size() > 20, "HQ tank FX tables present " + label)
	var own := true
	for node in refs:
		if node != a and not a.is_ancestor_of(node):
			own = false
	check(own, "every FX reference points inside its own instance " + label)
	var before_b := _signature(b, b)
	for model in [fresh, a]:
		model.set_meta("tarvoka_visual_damage_stage", 4)
		TankFX.set_quality(model, false)
		TankFX.animate_effects(model, 1.7)
		TankHit.pose(model, TankHit.EXPLOSIVE, 0.45)
	# Setting scale recomposes a transform from the node's cached rotation,
	# which a cloned node recovers by decomposition: ~1e-7 float noise. Only
	# transforms and floats are compared approximately; the rest stays exact.
	check(_same(_signature(a, a), _signature(fresh, fresh)), "posed cached HQ tank equals posed fresh build " + label)
	check(_signature(b, b) == before_b, "posing one instance leaves the other untouched " + label)

func _same(x: Variant, y: Variant) -> bool:
	if x is Array and y is Array:
		if x.size() != y.size():
			return false
		for i in range(x.size()):
			if not _same(x[i], y[i]):
				return false
		return true
	if x is Transform3D and y is Transform3D:
		return x.is_equal_approx(y)
	if x is float and y is float:
		return is_equal_approx(x, y)
	return typeof(x) == typeof(y) and x == y
