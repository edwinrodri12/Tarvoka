extends RefCounted

# R1 (#1857) draw-call reduction for static building models.
# Approved site sculpts are built from hundreds of separate primitive meshes
# (a civil city at full detail: 278; the infantry barracks: 178). Every
# MeshInstance3D surface is one draw call in the colour pass and another in
# the shadow pass. This merges, INSIDE one site model, every plain static
# mesh that renders with an identical material into a single MeshInstance3D
# whose vertices are pre-transformed into the model's local space.
#
# Pixel-equivalent by construction: same materials, same world-space
# geometry, same shadow and layer settings. Only nodes that nothing can
# address individually are merged: no script, no metadata, no children,
# visible, opaque material, no overlay, no visibility range, no mirrored
# transform. Containers (and their names and metadata) are kept, so code and
# tests that look up a stage by name still find it.

const BATCH_PREFIX := "LoteEstatico"

static func batch(root: Node3D) -> Dictionary:
	var stats := {"merged_meshes": 0, "batches": 0, "kept_meshes": 0}
	if root == null:
		return stats
	var groups: Dictionary = {}
	var order: Array = []
	var merged: Array[Node] = []
	_collect(root, root, Transform3D.IDENTITY, groups, order, merged, stats)
	if merged.size() < 2:
		stats["merged_meshes"] = 0
		return stats
	var index := 0
	for key in order:
		var group: Dictionary = groups[key]
		var arrays: Array = group["arrays"]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, group["material"])
		var batch_node := MeshInstance3D.new()
		batch_node.name = "%s_%02d" % [BATCH_PREFIX, index]
		batch_node.mesh = mesh
		batch_node.cast_shadow = group["cast_shadow"]
		batch_node.layers = group["layers"]
		root.add_child(batch_node)
		index += 1
	for node in merged:
		node.get_parent().remove_child(node)
		node.free()
	stats["batches"] = index
	root.set_meta("static_mesh_batches", index)
	root.set_meta("static_meshes_merged", int(stats["merged_meshes"]))
	return stats

static func _collect(root: Node3D, node: Node, parent_xf: Transform3D, groups: Dictionary,
		order: Array, merged: Array[Node], stats: Dictionary) -> void:
	for child in node.get_children():
		if not child is Node3D:
			continue
		var child3d: Node3D = child
		if not child3d.visible:
			continue
		var xf: Transform3D = parent_xf * child3d.transform
		if child is MeshInstance3D and _mergeable(child):
			var instance: MeshInstance3D = child
			if xf.basis.determinant() > 0.0:
				if _append(instance, xf, groups, order):
					merged.append(instance)
					stats["merged_meshes"] = int(stats["merged_meshes"]) + 1
					continue
			stats["kept_meshes"] = int(stats["kept_meshes"]) + 1
			continue
		if child is MeshInstance3D:
			stats["kept_meshes"] = int(stats["kept_meshes"]) + 1
		# Scripted subtrees may animate or address their own children.
		if child.get_script() == null:
			_collect(root, child, xf, groups, order, merged, stats)

static func _mergeable(node: MeshInstance3D) -> bool:
	if node.mesh == null or node.get_script() != null or node.get_child_count() > 0:
		return false
	if not node.get_meta_list().is_empty():
		return false
	if node.material_overlay != null or node.transparency != 0.0:
		return false
	if node.visibility_range_begin != 0.0 or node.visibility_range_end != 0.0:
		return false
	if node.extra_cull_margin != 0.0 or node.lod_bias != 1.0 or node.skin != null:
		return false
	for s in range(node.mesh.get_surface_count()):
		# Primitive meshes are always triangle lists; anything else must say so.
		if node.mesh is ArrayMesh:
			if (node.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				return false
		elif not node.mesh is PrimitiveMesh:
			return false
		var material: Material = _material(node, s)
		if not material is BaseMaterial3D:
			return false
		var base: BaseMaterial3D = material
		if base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or base.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			return false
	return true

static func _material(node: MeshInstance3D, surface: int) -> Material:
	if node.material_override != null:
		return node.material_override
	var material: Material = node.get_surface_override_material(surface)
	if material == null:
		material = node.mesh.surface_get_material(surface)
	return material

# Materials are grouped by CONTENT: approved stages create equal finishes as
# separate resources. Resource-valued properties (textures) must be the very
# same resource to match.
static func _material_key(material: Material) -> String:
	var row: Array = [material.get_class()]
	for prop in material.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_STORAGE):
			continue
		var name: String = str(prop["name"])
		if name.begins_with("resource_") or name == "script":
			continue
		var value: Variant = material.get(name)
		if value is Object:
			row.append(name + "#" + str(value.get_instance_id() if value != null else 0))
		else:
			row.append(name + "=" + var_to_str(value))
	return str(hash(row)) + ":" + str(row.size())

static func _append(node: MeshInstance3D, xf: Transform3D, groups: Dictionary, order: Array) -> bool:
	# All surfaces of one node must be appendable, or the node stays as is.
	var pending: Array = []
	for s in range(node.mesh.get_surface_count()):
		var source: Array = node.mesh.surface_get_arrays(s)
		var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		if vertices.is_empty():
			return false
		var has_normals: bool = source[Mesh.ARRAY_NORMAL] is PackedVector3Array and (source[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == vertices.size()
		var has_tangents: bool = source[Mesh.ARRAY_TANGENT] is PackedFloat32Array and (source[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size() == vertices.size() * 4
		var has_uv: bool = source[Mesh.ARRAY_TEX_UV] is PackedVector2Array and (source[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == vertices.size()
		var has_uv2: bool = source[Mesh.ARRAY_TEX_UV2] is PackedVector2Array and (source[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).size() == vertices.size()
		var has_color: bool = source[Mesh.ARRAY_COLOR] is PackedColorArray and (source[Mesh.ARRAY_COLOR] as PackedColorArray).size() == vertices.size()
		if not has_normals:
			return false
		for unsupported in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			if source[unsupported] != null:
				return false
		var material: Material = _material(node, s)
		var format: String = "%d%d%d%d" % [int(has_tangents), int(has_uv), int(has_uv2), int(has_color)]
		var key: String = "%s|%d|%d|%s" % [_material_key(material), node.cast_shadow, node.layers, format]
		pending.append([key, material, source, has_tangents, has_uv, has_uv2, has_color])
	var normal_basis: Basis = xf.basis.inverse().transposed()
	for item in pending:
		var key: String = item[0]
		if not groups.has(key):
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
			arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
			arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
			if item[3]:
				arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
			if item[4]:
				arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
			if item[5]:
				arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
			if item[6]:
				arrays[Mesh.ARRAY_COLOR] = PackedColorArray()
			groups[key] = {"arrays": arrays, "material": item[1], "cast_shadow": node.cast_shadow, "layers": node.layers}
			order.append(key)
		var target: Array = groups[key]["arrays"]
		var source: Array = item[2]
		var base_index: int = (target[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var vertices: PackedVector3Array = target[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = target[Mesh.ARRAY_NORMAL]
		for v in source[Mesh.ARRAY_VERTEX]:
			vertices.append(xf * v)
		for n in source[Mesh.ARRAY_NORMAL]:
			normals.append((normal_basis * n).normalized())
		target[Mesh.ARRAY_VERTEX] = vertices
		target[Mesh.ARRAY_NORMAL] = normals
		if item[3]:
			var tangents: PackedFloat32Array = target[Mesh.ARRAY_TANGENT]
			var src_t: PackedFloat32Array = source[Mesh.ARRAY_TANGENT]
			for i in range(0, src_t.size(), 4):
				var t: Vector3 = (xf.basis * Vector3(src_t[i], src_t[i + 1], src_t[i + 2])).normalized()
				tangents.append_array([t.x, t.y, t.z, src_t[i + 3]])
			target[Mesh.ARRAY_TANGENT] = tangents
		if item[4]:
			var uv: PackedVector2Array = target[Mesh.ARRAY_TEX_UV]
			uv.append_array(source[Mesh.ARRAY_TEX_UV])
			target[Mesh.ARRAY_TEX_UV] = uv
		if item[5]:
			var uv2: PackedVector2Array = target[Mesh.ARRAY_TEX_UV2]
			uv2.append_array(source[Mesh.ARRAY_TEX_UV2])
			target[Mesh.ARRAY_TEX_UV2] = uv2
		if item[6]:
			var colors: PackedColorArray = target[Mesh.ARRAY_COLOR]
			colors.append_array(source[Mesh.ARRAY_COLOR])
			target[Mesh.ARRAY_COLOR] = colors
		var indices: PackedInt32Array = target[Mesh.ARRAY_INDEX]
		var src_i: Variant = source[Mesh.ARRAY_INDEX]
		if src_i is PackedInt32Array and not (src_i as PackedInt32Array).is_empty():
			for i in src_i:
				indices.append(base_index + i)
		else:
			for i in range((source[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()):
				indices.append(base_index + i)
		target[Mesh.ARRAY_INDEX] = indices
	return true
