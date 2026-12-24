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
# metadata that points at non-resource objects is never cached and is always
# built directly. Exception: metadata whose only objects are nodes of the
# same model (FX lookup tables: TankFXV17 smoke/fire refs, TankHitReactionV30
# hit nodes) is re-pointed at the matching nodes of each instance.
# R1 (#1857, 19-dic): those tables used to reject the high-quality G09 tank,
# the one Android uses, so every confirmed move rebuilt every tank from
# scratch (0.8-2.3 s each on desktop): the reported freeze on move. Resources kept in metadata (before/after review meshes and
# materials) are shared exactly like the meshes themselves.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Batcher = preload("res://scripts/ui/StaticMeshBatcher.gd")
const HeadV5 = preload("res://scripts/ui/InfantryHeadV5.gd")
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")
const EngineerV17 = preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")

# Only roles whose clone was verified identical to a fresh build and whose
# runtime code does not mutate shared resources. Extend with evidence only.
# Second batch (R1, 19-dic): infantry family, G15 electronic warfare,
# destroyer and P06 APC. Their damage, pose and weather code only toggles
# visibility/transforms or assigns NEW per-node override materials
# (APCWeatherFinishV22); tests/test_r1_template_cache_roles.gd plays a real
# Main battle and then proves cached instances still equal fresh builds.
# Third batch (R1, 19-dic, move freeze): attack helicopter, A01 recon drone
# and G16 logistics, at the Android levels too; the A01 node references are
# internal (re-pointed).
# tests/test_r1_template_cache_roles.gd audits them in a real battle with
# the Android high-quality profile.
# Deliberately excluded:
# - patrol: LOD13 smoke animates its ShaderMaterial (`phase` parameter).
# - line (Guard) in battery saver: shares primitives through a per-map pool
#   that must be released with the map, and keeps one material set per
#   instance (tests/test_guard_tactical_primitive_sharing.gd). In high quality
#   it is cached and merged like the rest of the infantry (23-dic): Conquest
#   armies are mostly Guards and each one cost 108 draws plus 108 shadows,
#   74% of a whole 4 v 4 map.
# - infantry_engineer: its LOD8 accessory review and shared index swap meshes
#   after build (looked up by name) and must RELEASE the originals; a template
#   would keep those originals alive (test_engineer_index_battle_rebuild,
#   test_engineer_index_scene_cache, test_engineer_lod8_accessory_review).
const ALLOWED_ROLES: Array[String] = ["tank","mobile_aa",
	"scout","infantry_urban","infantry_defense","infantry_antitank",
	"infantry_sniper","infantry_logistic","infantry_medic","infantry_commando",
	"ew_mobile","destroyer","apc",
	"attack_heli","uav_recon","logistics_mobile","mlrs","line"]
# Cached only with their high-quality model.
const FINISHED_ONLY: Array[String] = ["mlrs", "line"]
# A battle can need ~15 roles x 2 factions x 1-2 levels; past the limit new
# keys are built directly (correct, but slow again). Templates only hold the
# node tree: meshes and materials are shared with the live instances.
const MAX_TEMPLATES := 128

static var _templates: Dictionary = {}
static var _containers: Dictionary = {}
static var _node_refs: Dictionary = {}
static var _rejected: Dictionary = {}
static var hits: int = 0
static var misses: int = 0

static func key_for(role: String, faction: int, finish: bool, level: int) -> String:
	return "%s|%d|%d|%d" % [role, faction, int(finish), level]

static func supports(role: String) -> bool:
	return role in ALLOWED_ROLES

static func build(role: String, faction: int = -1, finish: bool = true, level: int = 10) -> Node3D:
	if not supports(role) or (role in FINISHED_ONLY and not (finish and level >= 13)):
		# Uncached models still get the battle art.
		return battle_art(role, Models.build(role, faction, finish, level))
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
# mobile_aa (19-dic): its only battle animation is G13BattleActionsV70, which
# goes through Models.pose_model/restore_model_pose (sampled by the test).
# Infantry (19-dic): besides the rig, runtime code finds some plain pieces BY
# NAME only to read them (InfantryGroundContact reads Bota_+-1/V2_Suela_+-1).
# A merged sole would silently stop feet from following the terrain, so every
# name the infantry scripts look up is kept. Pieces with metadata (engineer
# armor, damage marks) are never merged by the batcher anyway.
const INFANTRY_ROLES: Array[String] = ["line", "scout", "infantry_urban", "infantry_defense",
	"infantry_antitank", "infantry_sniper", "infantry_logistic", "infantry_medic",
	"infantry_commando"]
const BATCHED_ROLES: Array[String] = ["tank", "mobile_aa", "line", "scout", "infantry_urban",
	"infantry_defense", "infantry_antitank", "infantry_sniper", "infantry_logistic",
	"infantry_medic", "infantry_commando", "attack_heli", "ew_mobile", "logistics_mobile",
	"apc", "mlrs"]
# Edwin (S23 Ultra, 23-dic): the P06 carrier and the G11 launcher (and the
# IFV, artillery and SPG built on them) were drawn with their reduced models
# while the shop showed the finished ones. High quality now uses the finished
# sculpts. Only those carry this metadata; the reduced models keep their own
# few batches and are never merged or trimmed.
const FINISHED: Dictionary = {"apc": "tarvoka_apc_sculpt_v1", "mlrs": "tarvoka_g11_finish_v2"}
# Studio-only bookkeeping of the P06: damage layers, repaint records, impact
# cards and its own gun sound (the battle plays the unit sounds itself).
const STUDIO_METAS: Array[String] = ["tarvoka_apc_v3_hit_fx", "tarvoka_apc_v3_cached_fx",
	"tarvoka_apc_audio_player_v8", "tarvoka_apc_damage_v7_nodes", "tarvoka_apc_v13_paint_records"]
# 19-dic, per-unit draw audit of an HQ battle (52 units): the A01 attack
# helicopter (795 visible pieces), G15 EW (765) and G16 logistics (501) were
# ~60% of every frame's draws, all shadow casting. Their battle animation is
# BattlePublicMotion3D (idle/move/attack/hit through Models.pose_model); the
# names below are every part those poses move (StaticMeshBatcher
# .discover_dynamic over L13 and L6, both factions). Nothing outside their
# factories looks them up except the Studio, which never uses this cache.
const VEHICLE_DYNAMIC: Dictionary = {
	"attack_heli": ["A01_ArmaMorro", "A01_DestelloCanon", "A01_RotorCola", "A01_RotorPrincipal"],
	"ew_mobile": ["G15_ArticulatedSensorMast", "G15_Chassis6x6", "G15_V4_CantedPanel_-1",
		"G15_V4_CantedPanel_1", "G15_V4_HydraulicBarrel", "G15_V4_TelescopicPiston",
		"G15_V5_ArmorImpact_0", "G15_V5_ArmorImpact_1", "G15_V5_ArmorImpact_2", "G15_V5_ArmorImpact_3",
		"G15_Wheel_-1_0", "G15_Wheel_-1_1", "G15_Wheel_-1_2", "G15_Wheel_1_0", "G15_Wheel_1_1", "G15_Wheel_1_2"],
	"logistics_mobile": ["G16_V1_ArticulatedSupplyCrane", "G16_V1_CraneSupplyCrate", "G16_V1_ExtendingBoom",
		"G16_V1_RearLiftgateHinge", "G16_V1_ResupplyVisualOnly", "G16_V1_Stabilizer_-1", "G16_V1_Stabilizer_1",
		"G16_V1_SupplyCampAwningHinge", "G16_V1_TelescopingBoom", "G16_V1_Wheel_-1_0", "G16_V1_Wheel_-1_1",
		"G16_V1_Wheel_-1_2", "G16_V1_Wheel_1_0", "G16_V1_Wheel_1_1", "G16_V1_Wheel_1_2", "G16_V2_ActuatorHead",
		"G16_V2_ChromeRam", "G16_V2_HydraulicSleeve", "G16_V3_AmmoLidHinge_0", "G16_V3_AmmoLidHinge_1",
		"G16_V4_TornRightRearPanel", "G16_V6_ArticulatedSupplyHose", "G16_V6_EquipmentServiceLid"],
}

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
	elif role == "mobile_aa":
		for name in ["G13_TorretaAzimut", "G13_ElevacionCanones", "G13_RadarAzimut",
				"G13_RadarMast", "G13_RadarReceiver", "G13_TiltedRadarDish"]:
			names[name] = true
		for side in [-1, 1]:
			for prefix in ["G13_Autocannon", "G13_MuzzleFlash", "G13_MuzzleSmoke", "G13_RealMuzzle"]:
				names["%s_%d" % [prefix, side]] = true
	elif role == "apc":
		for name in ["BisagraRampaP06", "EstacionRemotaP06", "ArmaEstabilizadaP06", "FogonazoArmaP06",
				"P06V14_BrazoInferior", "P06V14_BrazoSuperior", "P06V14_CamisaAmortiguador",
				"P06V14_ManguetaFreno", "P06V14_ResorteHelicoidalReal", "P06V14_Rotula_P06V14_BrazoInferior",
				"P06V14_Rotula_P06V14_BrazoSuperior", "P06V14_SemiejeTransmision",
				"P06V14_VastagoAmortiguador", "P06V15_CrucetaCardan", "P06V15_TiranteDireccion_-1",
				"P06V15_TiranteDireccion_1"]:
			names[name] = true
		for side in [-1, 1]:
			for axle in range(3):
				names["RuedaMotorizadaP06_%d_%d" % [side, axle]] = true
	elif role == "mlrs":
		for name in ["G11_ElevacionLanzador", "G11_GiroPlataforma", "G11_EfectoFogonazo",
				"G11_EfectoHumoDisparo", "G11_EfectoPolvoMarcha", "G11_ImpactoBalas", "G11_ImpactoExplosivo"]:
			names[name] = true
		for shot in range(12):
			for prefix in ["G11V8_Boca", "G11V8_ChorroMotor", "G11V8_Cohete", "G11V8_Humo", "G11V9_Estela",
					"G11V9_GasesBoca", "G11V9_HumoResidual", "G11V9_Nucleo", "G11V10_AroCaliente"]:
				names["%s_%02d" % [prefix, shot]] = true
		for side in [-1, 1]:
			for prefix in ["G11V4_ArticulacionAlta", "G11V4_CilindroHidraulico", "G11V4_VastagoHidraulico",
					"G11V5_PinionTrasero", "G11V5_TensorDelantero"]:
				names["%s_%d" % [prefix, side]] = true
			for axle in range(6):
				for prefix in ["G11_RuedaPivot", "G11V5_Amortiguador", "G11V5_VastagoSuspension", "G11V22_BisagraInferior"]:
					names["%s_%d_%d" % [prefix, side, axle]] = true
			for hose in range(2):
				for link in range(7):
					names["G11V14_Manguera_%d_%d_%02d" % [side, hose, link]] = true
	elif VEHICLE_DYNAMIC.has(role):
		for name in VEHICLE_DYNAMIC[role]:
			names[name] = true
	elif role in INFANTRY_ROLES:
		for name in ["Infanteria_3D", "CaderaRig", "TorsoRig", "CabezaRig", "ArmamentoRig",
				"V6_BarreraArticuladaRig", "V6_HerramientaArticuladaRig",
				"V2_DestelloDisparo3D", "V2_CasquilloFisico", "DaniosFisicos",
				"V2_FaccionCasco", "V3_IdentidadFrenteCascoMapa", "V3_IdentidadPechoMapa",
				EngineerV17.FRONT, EngineerV17.EFFECT_BATCH]:
			names[name] = true
		for name in EngineerV17.DAMAGE_TARGETS + EngineerV17.DAMAGE_MARKS:
			names[name] = true
		for side in [-1, 1]:
			for prefix in ["BrazoRig", "PiernaRig", "Bota", "V2_Suela", "V2_AntebrazoCerrado",
					"V2_FaccionParcheManga", "V2_MangaCerrada", "V2_PalmaGuante",
					"V3_IdentidadMangaMapa", EngineerV17.SHOULDER,
					"V9_AntebrazoHaciaEmpunadura", "V10_MunecaContactoFusil"]:
				names["%s_%d" % [prefix, side]] = true
	return names

# Battle art applied to cached roles before any merging (19-dic, Edwin: the
# infantry heads did not look good). Replaces meshes of existing head pieces
# only: names, transforms, materials and visibility are kept. Studio, Arsenal
# and review factories keep using Models.build directly. Batching tests compare
# battle_ready() against battle_art() so they measure batching alone.
static func battle_art(role: String, model: Node3D) -> Node3D:
	if model != null and role in INFANTRY_ROLES:
		HeadV5.apply(model)
	return model

static func battle_ready(role: String, model: Node3D) -> Node3D:
	model = battle_art(role, model)
	if model == null or not role in BATCHED_ROLES:
		return model
	if FINISHED.has(role) and not bool(model.get_meta(FINISHED[role], false)):
		return model
	var names: Dictionary = dynamic_names(role)
	if FINISHED.has(role):
		_trim_studio(model, names)
	var dynamic: Dictionary = {}
	# Nodes that runtime code reaches through metadata are addressed one by
	# one (FX visibility, pose): never merge them into a static batch.
	for node in referenced_nodes(model):
		if node != model:
			dynamic[node] = true
	var pending: Array[Node] = [model]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node != model and names.has(str(node.name)):
			dynamic[node] = true
		pending.append_array(node.get_children())
	Batcher.batch(model, dynamic)
	return model

# The finished P06 and G11 carry a second set of hidden pieces for the Studio
# (four damage layers, wreck, impact cards). The battle never shows them: they
# only cost memory and copying time. Pieces the rig moves or shows, and
# everything around them, stay.
static func _trim_studio(model: Node3D, names: Dictionary) -> void:
	for meta in STUDIO_METAS:
		if model.has_meta(meta):
			model.remove_meta(meta)
	var keep: Dictionary = {}
	for node in referenced_nodes(model):
		keep[node] = true
	_trim_part(model, names, keep)

static func _trim_part(node: Node, names: Dictionary, keep: Dictionary) -> void:
	for child in node.get_children():
		var used: bool = names.has(str(child.name)) or keep.has(child)
		if not used and (child is AudioStreamPlayer or (child is Node3D and not child.visible and not _holds_used(child, names, keep))):
			node.remove_child(child)
			child.free()
			continue
		# Authoring notes on a plain static piece only stop it from merging.
		if not used and child is MeshInstance3D and child.get_child_count() == 0:
			for meta in child.get_meta_list():
				child.remove_meta(meta)
		_trim_part(child, names, keep)

static func _holds_used(node: Node, names: Dictionary, keep: Dictionary) -> bool:
	for child in node.get_children():
		if names.has(str(child.name)) or keep.has(child) or _holds_used(child, names, keep):
			return true
	return false

# Generic entry for any other pure visual factory (approved site models).
# The caller guarantees `builder` depends only on what `key` encodes and
# that runtime code never edits the model's shared meshes or materials.
static func cached(key: String, builder: Callable) -> Node3D:
	var packed: PackedScene = _templates.get(key) as PackedScene
	if packed != null:
		var instance: Node3D = packed.instantiate() as Node3D
		if instance != null:
			_own_containers(instance, _containers.get(key, []))
			_restore_node_refs(instance, _node_refs.get(key, []))
			_own_multimeshes(instance)
			hits += 1
			return instance
	misses += 1
	var model: Node3D = builder.call() as Node3D
	if model == null or _rejected.has(key) or _templates.size() >= MAX_TEMPLATES:
		return model
	var containers: Array = []
	var refs: Array = []
	if not _cacheable(model, model, containers, refs):
		_rejected[key] = true
		return model
	# Pack a throwaway copy so the returned model keeps owner == null, like
	# every direct factory result.
	var source: Node3D = model.duplicate() as Node3D
	# Node.duplicate() shares resources: the template needs its own instance
	# buffers, or animating the returned model would rewrite the template.
	_own_multimeshes(source)
	# Node references cannot be packed; each instance gets its own below.
	for row in refs:
		source.get_node(row[0]).remove_meta(row[1])
	_set_owner(source, source)
	var template := PackedScene.new()
	if template.pack(source) == OK:
		_templates[key] = template
		_containers[key] = containers
		_node_refs[key] = refs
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
	_node_refs.clear()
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
static func _cacheable(root: Node, node: Node, containers: Array, refs: Array = []) -> bool:
	if node.get_script() != null:
		return false
	for meta in node.get_meta_list():
		var value: Variant = node.get_meta(meta)
		if _points_at_object(value):
			var ok: Array = [true]
			var encoded: Variant = _encode_refs(root, value, ok)
			if not ok[0]:
				return false
			refs.append([root.get_path_to(node), meta, encoded, node.get_meta_list()])
			continue
		if value is Array or value is Dictionary:
			containers.append([root.get_path_to(node), meta])
	for child in node.get_children():
		if not _cacheable(root, child, containers, refs):
			return false
	return true

# Node -> NodePath relative to the model root. Only nodes inside the model
# are accepted; any other object (or a NodePath, RID, Callable...) fails.
static func _encode_refs(root: Node, value: Variant, ok: Array) -> Variant:
	if value is Node:
		if is_instance_valid(value) and (value == root or root.is_ancestor_of(value)):
			return root.get_path_to(value)
		ok[0] = false
		return null
	if value is Array:
		var items: Array = []
		for item in value:
			items.append(_encode_refs(root, item, ok))
		return items
	if value is Dictionary:
		var table: Dictionary = {}
		for item in value:
			table[_encode_refs(root, item, ok)] = _encode_refs(root, value[item], ok)
		return table
	if _points_at_object(value):
		ok[0] = false
	return value

static func _decode_refs(instance: Node, value: Variant) -> Variant:
	if value is NodePath:
		return instance.get_node_or_null(value)
	if value is Array:
		var items: Array = []
		for item in value:
			items.append(_decode_refs(instance, item))
		return items
	if value is Dictionary:
		var table: Dictionary = {}
		for item in value:
			table[_decode_refs(instance, item)] = _decode_refs(instance, value[item])
		return table
	return value

static func _restore_node_refs(instance: Node, refs: Array) -> void:
	var reordered: Dictionary = {}
	for row in refs:
		var node: Node = instance.get_node_or_null(row[0])
		if node != null:
			node.set_meta(row[1], _decode_refs(instance, row[2]))
			reordered[node] = row[3]
	# Same metadata order as a direct build (re-added keys go last).
	for node in reordered:
		for meta in reordered[node]:
			if node.has_meta(meta):
				var value: Variant = node.get_meta(meta)
				node.remove_meta(meta)
				node.set_meta(meta, value)

# Every node that any metadata of the model points at.
static func referenced_nodes(model: Node) -> Array[Node]:
	var found: Array[Node] = []
	var pending: Array[Node] = [model]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		for meta in node.get_meta_list():
			_collect_nodes(node.get_meta(meta), found)
		pending.append_array(node.get_children())
	return found

static func _collect_nodes(value: Variant, found: Array[Node]) -> void:
	if value is Node:
		if is_instance_valid(value) and not found.has(value):
			found.append(value)
	elif value is Array:
		for item in value:
			_collect_nodes(item, found)
	elif value is Dictionary:
		for item in value:
			_collect_nodes(item, found)
			_collect_nodes(value[item], found)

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
