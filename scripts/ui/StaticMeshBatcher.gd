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
const SHADOW_PREFIX := "SombraEstatica"
# Pose samples used to find what a unit rig moves (see discover_dynamic).
const POSE_KINDS: Array[String] = ["idle", "move", "attack", "attack_air", "hit",
	"hit_bullet", "hit_explosion", "damaged", "resupply"]
const POSE_PROGRESS: Array[float] = [0.0, 0.08, 0.2, 0.3, 0.4, 0.5, 0.6, 0.75, 0.9, 1.0]

# `dynamic`: nodes (keys) that move, toggle or are swapped at runtime. They
# are never merged into an ancestor; a dynamic container is a rigid part and
# its own static contents are merged inside it, so they keep following it.
static func batch(root: Node3D, dynamic: Dictionary = {}) -> Dictionary:
	var stats := {"merged_meshes": 0, "batches": 0, "kept_meshes": 0}
	if root == null:
		return stats
	_batch_part(root, dynamic, stats)
	# Keys are only valid while these material instances are alive.
	_material_keys.clear()
	if int(stats["batches"]) > 0:
		root.set_meta("static_mesh_batches", int(stats["batches"]))
		root.set_meta("static_meshes_merged", int(stats["merged_meshes"]))
	return stats

static func _batch_part(root: Node3D, dynamic: Dictionary, stats: Dictionary) -> void:
	var groups: Dictionary = {}
	var order: Array = []
	var merged: Array[Node] = []
	var parts: Array[Node3D] = []
	_collect(root, root, Transform3D.IDENTITY, groups, order, merged, stats, dynamic, parts)
	if merged.size() >= 2:
		var index := 0
		for key in order:
			var group: Dictionary = groups[key]
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _concat(group))
			mesh.surface_set_material(0, group["material"])
			var batch_node := MeshInstance3D.new()
			batch_node.name = "%s_%02d" % [BATCH_PREFIX, index]
			batch_node.mesh = mesh
			batch_node.cast_shadow = group["cast_shadow"]
			batch_node.layers = group["layers"]
			root.add_child(batch_node)
			group["node"] = batch_node
			index += 1
		_join_shadows(root, groups, order)
		for node in merged:
			node.get_parent().remove_child(node)
			node.free()
		stats["batches"] = int(stats["batches"]) + index
	else:
		stats["kept_meshes"] = int(stats["kept_meshes"]) + merged.size()
	for part in parts:
		_batch_part(part, dynamic, stats)

# A solid shadow does not depend on colour or finish: the batches of one part
# cast it together, as one mesh nobody sees, instead of once per material.
# Same triangles, so the same shadow.
static var _shadow_materials: Dictionary = {}

static func _join_shadows(root: Node3D, groups: Dictionary, order: Array) -> void:
	var joint: Dictionary = {}
	for key in order:
		var group: Dictionary = groups[key]
		var material: BaseMaterial3D = group["material"]
		if group["cast_shadow"] != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or material.grow or material.no_depth_test or material.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED:
			continue
		var same: Array = [group["layers"], material.cull_mode]
		if not joint.has(same):
			joint[same] = []
		joint[same].append(group)
	var index := 0
	for same in joint:
		if joint[same].size() < 2:
			continue
		var chunks: Array = []
		for group in joint[same]:
			chunks.append_array(group["chunks"])
			(group["node"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not _shadow_materials.has(same[1]):
			var plain := StandardMaterial3D.new()
			plain.cull_mode = same[1]
			_shadow_materials[same[1]] = plain
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _concat({"chunks": chunks, "flags": [false, false, false, false]}))
		mesh.surface_set_material(0, _shadow_materials[same[1]])
		var caster := MeshInstance3D.new()
		caster.name = "%s_%02d" % [SHADOW_PREFIX, index]
		caster.mesh = mesh
		caster.layers = same[0]
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		root.add_child(caster)
		index += 1

static func _collect(root: Node3D, node: Node, parent_xf: Transform3D, groups: Dictionary,
		order: Array, merged: Array[Node], stats: Dictionary,
		dynamic: Dictionary = {}, parts: Array[Node3D] = []) -> void:
	for child in node.get_children():
		if not child is Node3D:
			continue
		var child3d: Node3D = child
		if dynamic.has(child):
			if child is MeshInstance3D:
				stats["kept_meshes"] = int(stats["kept_meshes"]) + 1
			if child.get_script() == null and child.get_child_count() > 0:
				parts.append(child3d)
			continue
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
			_collect(root, child, xf, groups, order, merged, stats, dynamic, parts)

# Runs `pose` (Callable(probe: Node3D, kind: String, progress: float,
# heading: Vector2i)) over a throwaway copy for every sampled pose and
# returns, as keys, the nodes of `model` whose transform, visibility, mesh,
# material or presence ever differs from rest. `restore` (Callable(probe))
# runs after each kind, like the battle does after an animation.
static func discover_dynamic(model: Node3D, pose: Callable, restore: Callable) -> Dictionary:
	var probe: Node3D = model.duplicate() as Node3D
	var rest: Dictionary = _snapshot(probe)
	var changed: Dictionary = {}
	for heading in [Vector2i(0, -1), Vector2i(1, 0)]:
		for kind in POSE_KINDS:
			for progress in POSE_PROGRESS:
				pose.call(probe, kind, progress, heading)
				_diff(rest, _snapshot(probe), changed)
			restore.call(probe)
			_diff(rest, _snapshot(probe), changed)
	probe.free()
	var result: Dictionary = {}
	for path in changed:
		var node: Node = model.get_node_or_null(NodePath(path))
		if node != null and node != model:
			result[node] = true
	return result

static func _snapshot(root: Node) -> Dictionary:
	var out: Dictionary = {}
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is Node3D:
			var row: Array = [(node as Node3D).transform, (node as Node3D).visible]
			if node is GeometryInstance3D:
				var geo: GeometryInstance3D = node
				row.append_array([geo.material_override, geo.material_overlay, geo.transparency, geo.cast_shadow])
			if node is MeshInstance3D:
				var mi: MeshInstance3D = node
				row.append(mi.mesh)
				if mi.mesh != null:
					for s in range(mi.mesh.get_surface_count()):
						row.append(mi.get_surface_override_material(s))
			out[str(root.get_path_to(node))] = row
		for child in node.get_children():
			pending.append(child)
	return out

static func _diff(rest: Dictionary, now: Dictionary, changed: Dictionary) -> void:
	for path in rest:
		if not now.has(path) or now[path] != rest[path]:
			changed[path] = true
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

static func _tinted(material: BaseMaterial3D) -> BaseMaterial3D:
	var shared: BaseMaterial3D = material.duplicate() as BaseMaterial3D
	shared.albedo_color = Color(1.0, 1.0, 1.0, material.albedo_color.a)
	shared.vertex_color_use_as_albedo = true
	shared.vertex_color_is_srgb = true
	return shared

static func _needs_tangents(material: Material) -> bool:
	if not material is BaseMaterial3D:
		return true
	var base: BaseMaterial3D = material
	return base.normal_enabled or base.heightmap_enabled or base.anisotropy_enabled or base.detail_enabled or base.clearcoat_enabled or base.backlight_enabled or base.refraction_enabled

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
static var _material_keys: Dictionary = {}
static var _class_props: Dictionary = {}

# Materials are grouped by CONTENT: approved art creates equal finishes as
# separate resources. The key is the Array of stored property values; as a
# Dictionary key an Array is hashed and compared by value (in C++). Object
# values (textures) compare by identity: they must be the same resource.
static func _material_key(material: Material, ignore_albedo: bool = false) -> Array:
	var id: int = material.get_instance_id() * 2 + int(ignore_albedo)
	if _material_keys.has(id):
		return _material_keys[id]
	var cls: String = material.get_class()
	if not _class_props.has(cls):
		var names := PackedStringArray()
		for prop in material.get_property_list():
			var name: String = str(prop["name"])
			if (int(prop["usage"]) & PROPERTY_USAGE_STORAGE) and not name.begins_with("resource_") and name != "script":
				names.append(name)
		_class_props[cls] = names
	var row: Array = [cls]
	for name in _class_props[cls]:
		if ignore_albedo and name == "albedo_color":
			continue
		row.append(material.get(name))
	_material_keys[id] = row
	return row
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
		# Tangents are only read by normal/height/anisotropy/detail/clearcoat
		# shading. Without them the shader never reads TANGENT: drop them
		# (transforming them per vertex is the costly part of merging).
		has_tangents = has_tangents and _needs_tangents(material)
		# Colour-only variants: pieces whose materials differ ONLY in albedo_color
		# share one material; each piece keeps its colour as sRGB vertex colour,
		# multiplied by an albedo of white (same shading formula, see _tinted).
		var tint: bool = material is BaseMaterial3D and not (material as BaseMaterial3D).vertex_color_use_as_albedo and not has_color
		var format: String = "%d%d%d%d" % [int(has_tangents), int(has_uv), int(has_uv2), int(has_color)]
		var key: Array = [_material_key(material, tint), node.cast_shadow, node.layers, format, tint]
		pending.append([key, material, source, has_tangents, has_uv, has_uv2, has_color or tint, tint])
	var normal_xf := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
	var tangent_xf := Transform3D(xf.basis, Vector3.ZERO)
	for item in pending:
		var key: Array = item[0]
		if not groups.has(key):
			groups[key] = {"chunks": [], "flags": [item[3], item[4], item[5], item[6]],
				"material": _tinted(item[1]) if item[7] else item[1], "cast_shadow": node.cast_shadow, "layers": node.layers}
			order.append(key)
		var source: Array = item[2]
		# Bulk transforms run in C++. Normal and tangent length does not
		# matter: Godot stores them octahedral-encoded (scale invariant).
		var chunk: Array = [xf * (source[Mesh.ARRAY_VERTEX] as PackedVector3Array),
			normal_xf * (source[Mesh.ARRAY_NORMAL] as PackedVector3Array), null,
			source[Mesh.ARRAY_TEX_UV], source[Mesh.ARRAY_TEX_UV2], source[Mesh.ARRAY_COLOR],
			source[Mesh.ARRAY_INDEX]]
		if item[3]:
			var src_t: PackedFloat32Array = source[Mesh.ARRAY_TANGENT]
			var out_t := PackedFloat32Array()
			out_t.resize(src_t.size())
			for i in range(0, src_t.size(), 4):
				var tv: Vector3 = tangent_xf * Vector3(src_t[i], src_t[i + 1], src_t[i + 2])
				out_t[i] = tv.x
				out_t[i + 1] = tv.y
				out_t[i + 2] = tv.z
				out_t[i + 3] = src_t[i + 3]
			chunk[2] = out_t
		if item[7]:
			var colors := PackedColorArray()
			colors.resize((chunk[0] as PackedVector3Array).size())
			colors.fill((item[1] as BaseMaterial3D).albedo_color)
			chunk[5] = colors
		(groups[key]["chunks"] as Array).append(chunk)
	return true

# One concatenation per merged surface (Packed arrays are copy-on-write:
# growing them inside a Dictionary would copy them on every piece).
static func _concat(group: Dictionary) -> Array:
	var flags: Array = group["flags"]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var colors := PackedColorArray()
	var index_total := 0
	for chunk in group["chunks"]:
		var src_i: Variant = chunk[6]
		index_total += (src_i as PackedInt32Array).size() if src_i is PackedInt32Array and not (src_i as PackedInt32Array).is_empty() else (chunk[0] as PackedVector3Array).size()
	var indices := PackedInt32Array()
	indices.resize(index_total)
	var cursor := 0
	for chunk in group["chunks"]:
		var base: int = vertices.size()
		vertices.append_array(chunk[0])
		normals.append_array(chunk[1])
		if flags[0]:
			tangents.append_array(chunk[2])
		if flags[1]:
			uv.append_array(chunk[3])
		if flags[2]:
			uv2.append_array(chunk[4])
		if flags[3]:
			colors.append_array(chunk[5])
		var src_i: Variant = chunk[6]
		if src_i is PackedInt32Array and not (src_i as PackedInt32Array).is_empty():
			for i in src_i:
				indices[cursor] = base + i
				cursor += 1
		else:
			for i in range((chunk[0] as PackedVector3Array).size()):
				indices[cursor] = base + i
				cursor += 1
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	if flags[0]:
		arrays[Mesh.ARRAY_TANGENT] = tangents
	if flags[1]:
		arrays[Mesh.ARRAY_TEX_UV] = uv
	if flags[2]:
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
	if flags[3]:
		arrays[Mesh.ARRAY_COLOR] = colors
	return arrays