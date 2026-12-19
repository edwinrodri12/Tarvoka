extends RefCounted

# R1 (#1857): a move used to rebuild every visible unit model from scratch.
# The G09 tank alone costs ~60 ms per model on desktop CPU (601 meshes), so
# Android froze on every confirmed order. Models.build() is a pure function
# of (role, faction, finish, level); for allowlisted roles the first build is
# packed once and later units are instantiated from it (~2 ms per tank).
#
# Shared by every instance: Mesh and Material resources (as with the
# existing fighter and Guard primitive caches). Per instance: every node,
# transform, visibility flag and metadata container. Runtime code for these
# roles only toggles visibility and transforms (TankDamage3D, TankVisualRig3D,
# BattlePublicMotion3D); it never edits a shared material or mesh in place.
#
# Safety guard, checked once per template: a model with attached scripts or
# metadata that points at nodes or other non-resource objects (which would
# still point at the template after cloning) is never cached and is always
# built directly. Resources kept in metadata (before/after review meshes and
# materials) are shared exactly like the meshes themselves.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Batcher = preload("res://scripts/ui/StaticMeshBatcher.gd")
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")

# Only roles whose clone was verified identical to a fresh build and whose
# runtime code does not mutate shared resources. Extend with evidence only.
# Second batch (R1, 19-dic): infantry family, G15 electronic warfare,
# destroyer and P06 APC. Their damage, pose and weather code only toggles
# visibility/transforms or assigns NEW per-node override materials
# (APCWeatherFinishV22); tests/test_r1_template_cache_roles.gd plays a real
# Main battle and then proves cached instances still equal fresh builds.
# Deliberately excluded:
# - patrol: LOD13 smoke animates its ShaderMaterial (`phase` parameter).
# - infantry_engineer: per-instance damage-flash materials.
# - uav_recon: node references in metadata (also refused by the guard).
# - line (Guard): already shares primitives through a per-map pool that must
#   be released with the map, and keeps one material set per instance
#   (tests/test_guard_tactical_primitive_sharing.gd).
const ALLOWED_ROLES: Array[String] = ["tank","mobile_aa",
	"scout","infantry_urban","infantry_defense","infantry_antitank",
	"infantry_sniper","infantry_logistic","infantry_medic","infantry_commando",
	"ew_mobile","destroyer","apc"]
const MAX_TEMPLATES := 64

static var _templates: Dictionary = {}
static var _containers: Dictionary = {}
static var _rejected: Dictionary = {}
static var hits: int = 0
static var misses: int = 0

static func key_for(role: String, faction: int, finish: bool, level: int) -> String:
	return "%s|%d|%d|%d" % [role, faction, int(finish), level]

static func supports(role: String) -> bool:
	return role in ALLOWED_ROLES

static func build(role: String, faction: int = -1, finish: bool = true, level: int = 10) -> Node3D:
	if not supports(role):
		return Models.build(role, faction, finish, level)
	return cached(key_for(role, faction, finish, level),
		func() -> Node3D: return battle_ready(role, Models.build(role, faction, finish, level)))

# R1 (#1857) draw calls: in roles listed here, static pieces that render with
# the same material are merged (StaticMeshBatcher). The nodes the role's
# battle rig moves, toggles or swaps stay separate nodes; a moving part's own
# static contents merge inside it, so they keep following it.
# The names come from the rig code itself. tests/test_r1_unit_static_batching
# poses every variant through every sampled kind (StaticMeshBatcher
# .discover_dynamic) and fails if anything outside this list changes.
# Damage stages of these roles are applied only in the Studio and Arsenal,
# which build directly with Models.build and never use this cache.
const BATCHED_ROLES: Array[String] = ["tank"]

static func dynamic_names(role: String) -> Dictionary:
	var names: Dictionary = {}
	if role == "tank":
		for name in [TankRig.TURRET_NAME, TankRig.CANNON_NAME, TankRig.HULL_NAME,
				"EfectoFogonazoCanon", "EfectoHumoCanon", "EfectoPolvoOrugas", "EfectoImpactoBlindaje"]:
			names[name] = true
		for side in [-1, 1]:
			for index in range(7):
				for prefix in ["RuedaG09V7", "BujeG09V7"]:
					names["%s_%s_%02d" % [prefix, side, index]] = true
	return names

static func battle_ready(role: String, model: Node3D) -> Node3D:
	if model == null or not role in BATCHED_ROLES:
		return model
	var names: Dictionary = dynamic_names(role)
	var dynamic: Dictionary = {}
	var pending: Array[Node] = [model]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node != model and names.has(str(node.name)):
			dynamic[node] = true
		pending.append_array(node.get_children())
	Batcher.batch(model, dynamic)
	return model
# Generic entry for any other pure visual factory (approved site models).
# The caller guarantees `builder` depends only on what `key` encodes and
# that runtime code never edits the model's shared meshes or materials.
static func cached(key: String, builder: Callable) -> Node3D:
	var packed: PackedScene = _templates.get(key) as PackedScene
	if packed != null:
		var instance: Node3D = packed.instantiate() as Node3D
		if instance != null:
			_own_containers(instance, _containers.get(key, []))
			_own_multimeshes(instance)
			hits += 1
			return instance
	misses += 1
	var model: Node3D = builder.call() as Node3D
	if model == null or _rejected.has(key) or _templates.size() >= MAX_TEMPLATES:
		return model
	var containers: Array = []
	if not _cacheable(model, model, containers):
		_rejected[key] = true
		return model
	# Pack a throwaway copy so the returned model keeps owner == null, like
	# every direct factory result.
	var source: Node3D = model.duplicate() as Node3D
	# Node.duplicate() shares resources: the template needs its own instance
	# buffers, or animating the returned model would rewrite the template.
	_own_multimeshes(source)
	_set_owner(source, source)
	var template := PackedScene.new()
	if template.pack(source) == OK:
		_templates[key] = template
		_containers[key] = containers
	else:
		_rejected[key] = true
	source.free()
	return model
# MultiMesh instance buffers are per-vehicle animation state, not static art:
# APC wheels (APCTacticalLOD8.pose) and other rigs rewrite instance transforms
# while moving. Each model gets its own MultiMesh; the instanced Mesh and its
# materials stay shared (shallow duplicate), so the saving is kept.
static func _own_multimeshes(node: Node) -> void:
	if node is MultiMeshInstance3D and node.multimesh != null:
		node.multimesh = node.multimesh.duplicate()
	for child in node.get_children():
		_own_multimeshes(child)

static func clear() -> void:
	_templates.clear()
	_containers.clear()
	_rejected.clear()
	hits = 0
	misses = 0

static func template_count() -> int:
	return _templates.size()

static func _set_owner(root: Node, node: Node) -> void:
	for child in node.get_children():
		child.owner = root
		_set_owner(root, child)

# Collect metadata containers (Array/Dictionary) so each instance gets its
# own deep copy instead of sharing the packed value.
static func _cacheable(root: Node, node: Node, containers: Array) -> bool:
	if node.get_script() != null:
		return false
	for meta in node.get_meta_list():
		var value: Variant = node.get_meta(meta)
		if _points_at_object(value):
			return false
		if value is Array or value is Dictionary:
			containers.append([root.get_path_to(node), meta])
	for child in node.get_children():
		if not _cacheable(root, child, containers):
			return false
	return true

static func _points_at_object(value: Variant) -> bool:
	if value is Resource:
		return false
	if value is Object or value is NodePath or value is RID or value is Callable or value is Signal:
		return true
	if value is Array:
		for item in value:
			if _points_at_object(item):
				return true
	elif value is Dictionary:
		for item in value:
			if _points_at_object(item) or _points_at_object(value[item]):
				return true
	return false

static func _own_containers(instance: Node, containers: Array) -> void:
	for row in containers:
		var node: Node = instance.get_node_or_null(row[0])
		if node != null and node.has_meta(row[1]):
			var value: Variant = node.get_meta(row[1])
			node.set_meta(row[1], value.duplicate(true))
	# Instances come back owned by their root; direct builds have no owner.
	_clear_owner(instance)

static func _clear_owner(node: Node) -> void:
	for child in node.get_children():
		child.owner = null
		_clear_owner(child)
