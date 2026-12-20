extends SceneTree

# Infantry head V5 (19-dic, Edwin: "all their heads do not look good").
# The battle head pass must only replace MESHES of existing head pieces:
# - every node keeps its name, parent, transform, visibility and material
#   (faction colour included), so poses, damage and identity code still work;
# - replaced pieces are closed, outward-facing and stay where the original was
#   (same centre line, no piece leaves the head);
# - the engineer (own V17 head) is untouched, the pass is idempotent, and
#   cached battle units actually carry it;
# - the head budget stays bounded (triangles) and draw calls do not grow.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const HeadV5 = preload("res://scripts/ui/InfantryHeadV5.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("INFANTRY HEAD V5: " + label)

func _initialize() -> void:
	call_deferred("_run")

func _snapshot(model: Node3D) -> Dictionary:
	var rows: Dictionary = {}
	for node in model.find_children("*", "Node3D", true, false):
		var n3: Node3D = node as Node3D
		var mat: Material = n3.material_override if n3 is MeshInstance3D else null
		rows[str(model.get_path_to(n3))] = [n3.transform, n3.visible, mat, n3.get_class(), n3.get_child_count()]
	return rows

func _meshes(model: Node3D) -> Dictionary:
	var rows: Dictionary = {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		rows[str(model.get_path_to(node))] = (node as MeshInstance3D).mesh
	return rows

func _tris(root: Node) -> int:
	var n := 0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if not (mi as MeshInstance3D).visible or mi.mesh == null:
			continue
		for si in range(mi.mesh.get_surface_count()):
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var idx = arr[Mesh.ARRAY_INDEX]
			n += (idx.size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n

# Closed and outward: signed volume positive (Godot front faces are clockwise)
# and every edge shared by exactly two triangles.
func _closed_outward(mesh: Mesh) -> bool:
	var arr: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx = arr[Mesh.ARRAY_INDEX]
	var order: PackedInt32Array = idx if idx != null else PackedInt32Array(range(verts.size()))
	var volume := 0.0
	var edges: Dictionary = {}
	var keyed: Dictionary = {}
	var ids: PackedInt32Array = PackedInt32Array()
	for i in order:
		var key := verts[i].snappedf(0.00001)
		if not keyed.has(key):
			keyed[key] = keyed.size()
		ids.append(int(keyed[key]))
	for t in range(0, order.size(), 3):
		var a: Vector3 = verts[order[t]]
		var b: Vector3 = verts[order[t + 1]]
		var c: Vector3 = verts[order[t + 2]]
		volume += a.dot(c.cross(b)) / 6.0
		var tri := [ids[t], ids[t + 1], ids[t + 2]]
		if tri[0] == tri[1] or tri[1] == tri[2] or tri[0] == tri[2]:
			continue
		for e in range(3):
			var u: int = tri[e]
			var v: int = tri[(e + 1) % 3]
			if u == v:
				continue
			var edge := Vector2i(mini(u, v), maxi(u, v))
			edges[edge] = int(edges.get(edge, 0)) + 1
	for edge in edges:
		if int(edges[edge]) != 2:
			return false
	return volume > 0.0

func _rel(head: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != head:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _run() -> void:
	# The eight cached specialists plus the Guard ("line", built uncached).
	for role in Cache.INFANTRY_ROLES + ["line"]:
		for level in [6, 8, 13]:
			for faction in [0, 3]:
				var label := "%s f%d L%d" % [role, faction, level]
				var model: Node3D = Models.build(role, faction, true, level)
				check(model != null, label + " builds")
				if model == null:
					continue
				var head: Node3D = model.find_child("CabezaRig", true, false) as Node3D
				var before := _snapshot(model)
				var meshes := _meshes(model)
				var head_box := AABB()
				var first := true
				for mi in head.find_children("*", "MeshInstance3D", true, false):
					if (mi as MeshInstance3D).visible and mi.mesh != null:
						var b: AABB = _rel(head, mi) * mi.mesh.get_aabb()
						head_box = b if first else head_box.merge(b)
						first = false
				var tris_before := _tris(head)
				var changed := HeadV5.apply(model)
				check(changed >= (6 if level >= 8 else 3), "%s replaces the head pieces (%d)" % [label, changed])
				check(_snapshot(model) == before, label + " names, transforms, visibility and materials unchanged")
				check(HeadV5.apply(model) == 0, label + " idempotent")
				var after := _meshes(model)
				for path in after:
					var mesh: Mesh = after[path]
					if mesh == meshes[path]:
						continue
					check(str(path).contains("CabezaRig"), "%s only head meshes change (%s)" % [label, path])
					check(mesh is ArrayMesh and mesh.get_surface_count() == 1, "%s %s single-surface mesh" % [label, path])
					check(_closed_outward(mesh), "%s %s closed and outward" % [label, path])
					var part: MeshInstance3D = model.get_node(NodePath(path)) as MeshInstance3D
					var old: Mesh = meshes[path]
					if old is BoxMesh:
						# Same centre line: front centre stays on the original box.
						var box: AABB = mesh.get_aabb()
						check(absf(box.get_center().x) < 0.002 and absf(box.get_center().y) < 0.002,
							"%s %s keeps its centre line" % [label, path])
						var half: Vector3 = (old as BoxMesh).size * 0.5
						# A curved shell is a little wider at its outer edge than the
						# flat box; 15% bounds it (front width is kept along the arc).
						check(box.size.y <= half.y * 2.3 + 0.001 and box.size.x <= half.x * 2.3 + 0.001,
							"%s %s about the original size" % [label, path])
					if part.visible and not first:
						var placed: AABB = _rel(head, part) * mesh.get_aabb()
						check(head_box.grow(0.03).encloses(placed), "%s %s stays inside the head volume" % [label, path])
				var tris_after := _tris(head)
				check(tris_after <= tris_before + 2200, "%s head triangles bounded (%d -> %d)" % [label, tris_before, tris_after])
				model.free()
	# Engineer: own V17 head, never touched.
	var engineer: Node3D = Models.build("infantry_engineer", 0, true, 8)
	var engineer_meshes := _meshes(engineer)
	check(HeadV5.apply(engineer) == 0 and _meshes(engineer) == engineer_meshes, "engineer head untouched")
	engineer.free()
	# Battle path: cached units carry the new head; draw calls do not grow.
	Cache.clear()
	for role in ["scout", "infantry_defense"]:
		var cached: Node3D = Cache.build(role, 1, true, 13)
		check(bool(cached.get_meta(HeadV5.FLAG, false)), role + " cached battle unit carries head V5")
		# The visor itself is merged by batching; no flat box may survive.
		for node in cached.find_children("V2_VisorOpacoPBR", "MeshInstance3D", true, false):
			check(not ((node as MeshInstance3D).mesh is BoxMesh), role + " battle visor is the curved shell")
		cached.free()
		var plain: Node3D = Models.build(role, 1, true, 13)
		var art: Node3D = Cache.battle_art(role, Models.build(role, 1, true, 13))
		check(plain.find_children("*", "MeshInstance3D", true, false).size() == art.find_children("*", "MeshInstance3D", true, false).size(),
			role + " same number of mesh nodes (no extra draw calls)")
		plain.free()
		art.free()
	# The Guard is not cached; battle builds it through Cache.build all the same.
	var guard: Node3D = Cache.build("line", 0, true, 8)
	check(bool(guard.get_meta(HeadV5.FLAG, false)), "line battle unit carries head V5")
	guard.free()
	Cache.clear()
	if failures == 0:
		print("PASS infantry head V5: %d checks" % checks)
	else:
		print("FAIL infantry head V5: %d of %d checks" % [failures, checks])
	quit(1 if failures > 0 else 0)
