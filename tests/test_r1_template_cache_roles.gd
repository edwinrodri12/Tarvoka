extends SceneTree

# R1 #1857, second cache batch. Every newly allowlisted role must:
# 1. give cached instances identical to a fresh Models.build() at the battle
#    detail levels (LOD6 plain and LOD8 finished), comparing every stored
#    property of meshes and materials, and share meshes between instances;
# 2. survive a real Main battle with the 3D view open (both sides acting,
#    damage and losses, scene rebuilds) without any runtime code mutating a
#    shared mesh or material: afterwards a cached instance must still equal a
#    fresh build. A mutation would leak visually to every other unit.
# The first battle is played with the reduced models, built by pieces. In the
# second one they come ready-made from their files (UnitArtShelf.gd): there the
# same battle must leave what they share as it was read.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Shelf = preload("res://scripts/ui/UnitArtShelf.gd")
const Reduced = preload("res://tests/reduced_models.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const APCTactical = preload("res://scripts/ui/APCTacticalLOD8.gd")

const NEW_ROLES: Array[String] = ["scout","infantry_urban","infantry_defense",
	"infantry_antitank","infantry_sniper","infantry_logistic","infantry_medic",
	"infantry_commando","ew_mobile","destroyer","apc",
	# Third batch (move freeze, 19-dic).
	"attack_heli","uav_recon","logistics_mobile",
	# The Guard, only with its high-quality model (23-dic).
	"line"]
const LEVELS: Array = [[false, 6], [true, 8]]
# The battle audit also covers the first batch (tank, mobile AA).
const AUDIT_ROLES: Array[String] = ["tank", "mobile_aa"]

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 TEMPLATE ROLES: " + label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for role in NEW_ROLES:
		check(Cache.supports(role), "allowlisted " + role)
	for role in ["patrol", "infantry_engineer"]:
		check(not Cache.supports(role), "deliberately excluded " + role)
	Cache.clear()
	var keys: Array = _check_equality()
	_check_animated_buffers()
	await _check_battle(keys, false)
	# Same audit with the Android high-quality profile (L13/L31 models).
	await _check_battle(keys, true)
	if failures == 0:
		print("PASS R1 template cache roles: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 TEMPLATE ROLES: %d of %d checks failed" % [failures, checks])
		quit(1)

func _check_equality() -> Array:
	var keys: Array = []
	var miss_total := 0
	var hit_total := 0
	for role in NEW_ROLES:
		# Plus the level the Android high-quality profile actually uses.
		var specs: Array = LEVELS.duplicate()
		var phone_level: int = Terrain.tactical_quality_level(role)
		if not [true, phone_level] in specs:
			specs.append([true, phone_level])
		if role in Cache.FINISHED_ONLY:
			specs = [[true, phone_level]]
			var plain: Node3D = Cache.build(role, 0, false, 6)
			check(not Cache._templates.has(Cache.key_for(role, 0, false, 6)), "battery saver model not cached " + role)
			plain.free()
		for spec in specs:
			for faction in [0, 5]:
				var label := "%s/%d/%s/%d" % [role, faction, str(spec[0]), spec[1]]
				var fresh: Node3D = Cache.battle_ready(role, Models.build(role, faction, spec[0], spec[1]))
				var expected := _signature(fresh, fresh)
				var t0 := Time.get_ticks_usec()
				var first: Node3D = Cache.build(role, faction, spec[0], spec[1])
				var miss_us := Time.get_ticks_usec() - t0
				t0 = Time.get_ticks_usec()
				var second: Node3D = Cache.build(role, faction, spec[0], spec[1])
				var hit_us := Time.get_ticks_usec() - t0
				var third: Node3D = Cache.build(role, faction, spec[0], spec[1])
				var key := Cache.key_for(role, faction, spec[0], spec[1])
				check(Cache._templates.has(key), "template stored " + label)
				check(_signature(first, first) == expected, "miss equals fresh " + label)
				check(_signature(second, second) == expected, "hit equals fresh " + label)
				check(_signature(third, third) == expected, "second hit equals fresh " + label)
				var mesh_a := _first_mesh(second)
				check(second != third and mesh_a != null and mesh_a == _first_mesh(third), "distinct nodes, shared meshes " + label)
				check(_owners_clear(second), "no owner links " + label)
				miss_total += miss_us
				hit_total += hit_us
				keys.append([role, faction, spec[0], spec[1]])
				for node in [fresh, first, second, third]:
					node.free()
	print("R1_TEMPLATE_ROLES miss_total_ms=%.2f hit_total_ms=%.2f" % [miss_total / 1000.0, hit_total / 1000.0])
	check(hit_total * 3 < miss_total, "hits at least 3x faster than builds overall")
	return keys

# Real Main battle with the 3D view open. Faction 1 is the board's own AI
# (its real presentation path); faction 0 is driven by the same BasicAI
# through Session state changes, which the 3D view picks up by rebuilding.
# Wheel/track rigs animate MultiMesh instance transforms. Every cached model
# must own its MultiMesh (meshes stay shared), or moving one APC would turn
# the wheels of every APC of that faction and leave the template posed.
func _check_animated_buffers() -> void:
	var pristine: Node3D = Models.build("apc", 2, false, 8)
	var expected := _signature(pristine, pristine)
	var first: Node3D = Cache.build("apc", 2, false, 8)
	var second: Node3D = Cache.build("apc", 2, false, 8)
	var a: Array = _multimeshes(first)
	var b: Array = _multimeshes(second)
	check(a.size() >= 2 and a.size() == b.size(), "APC has instanced wheel batches")
	var separate := true
	var shared_mesh := true
	for i in range(mini(a.size(), b.size())):
		separate = separate and a[i] != b[i]
		shared_mesh = shared_mesh and a[i].mesh == b[i].mesh
	check(separate, "each cached APC owns its MultiMesh buffers")
	check(shared_mesh, "instanced wheel meshes stay shared")
	check(APCTactical.has_model(first) and APCTactical.pose(first, "move", 0.4), "real APC move pose")
	check(_signature(first, first) != expected, "move pose changes the posed APC")
	check(_signature(second, second) == expected, "other cached APC keeps its wheels")
	var third: Node3D = Cache.build("apc", 2, false, 8)
	check(_signature(third, third) == expected, "template not posed by an instance")
	for node in [pristine, first, second, third]:
		node.free()

func _multimeshes(node: Node) -> Array:
	var out: Array = []
	if node is MultiMeshInstance3D and node.multimesh != null:
		out.append(node.multimesh)
	for child in node.get_children():
		out.append_array(_multimeshes(child))
	return out

func _check_battle(keys: Array, hq: bool) -> void:
	if hq:
		Reduced.none()
	else:
		Reduced.units()
	var logical: Array = []
	for role in Roles.PROFILES.keys() + Arsenal.PROFILES.keys():
		var art: String = Terrain.tactical_art_role(str(role))
		if (art in NEW_ROLES or art in AUDIT_ROLES) and not str(role) in logical:
			logical.append(str(role))
	logical.sort()
	check(logical.size() >= 6, "battle covers several logical roles: %s" % str(logical))
	print("R1_TEMPLATE_ROLES battle roles: ", logical)
	var tiles: Array = []
	for y in range(8):
		var row: Array = []
		for x in range(10):
			row.append("water" if y == 0 else "plain")
		tiles.append(row)
	var army: Array = []
	var land := [Vector2i(1, 2), Vector2i(2, 3), Vector2i(1, 4), Vector2i(2, 5), Vector2i(1, 6), Vector2i(3, 4), Vector2i(3, 2), Vector2i(3, 6), Vector2i(2, 7), Vector2i(1, 1), Vector2i(1, 3), Vector2i(1, 5), Vector2i(1, 7), Vector2i(2, 1), Vector2i(3, 3), Vector2i(3, 5)]
	var sea := [Vector2i(0, 0), Vector2i(2, 0)]
	for side in [0, 1]:
		var land_i := 0
		var sea_i := 0
		for role in logical:
			var unit: Dictionary = Roles.make_unit("%s_%d" % [role, side], side, Vector2i.ZERO, role)
			var spots: Array = sea if Domains.domain(unit) == Domains.NAVAL else land
			var index: int = sea_i if Domains.domain(unit) == Domains.NAVAL else land_i
			if index >= spots.size():
				continue
			var at: Vector2i = spots[index]
			unit["pos"] = Vector2i(9 - at.x, at.y) if side == 1 else at
			if Domains.domain(unit) == Domains.NAVAL:
				sea_i += 1
			else:
				land_i += 1
			army.append(unit)
	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.autosave_enabled = false
	main._default_high_quality_3d = hq
	board.require_order_confirmation = true
	board.ai_enabled = true
	board.ai_detailed = true
	# Modern roles (assault, IFV, APC, EW, destroyer) need the modern ruleset.
	board.state = Session.start(army, tiles, 0, false, false, false, true)
	board.pending_order.clear()
	board.selected_id = ""
	main._process(0.0)
	main._open_battle_3d()
	var view: Control = main.battle_3d_view
	check(is_instance_valid(view) and view.visible, "Main 3D view opens")
	var hits_before: int = Cache.hits
	var ready := {}
	if hq:
		for role in logical:
			for nation in 2:
				ready[[role, nation]] = _shelf_signature(role, nation)
	var reads: int = Shelf.reads
	var made := 0
	var pieced := 0
	var rebuilds := 0
	var profile_ok := 0
	var actions := 0
	var start_hp := _total_hp(board.state)
	for round_index in range(6):
		if int(board.state.get("winner", -1)) != -1:
			break
		# Faction 0: same AI, applied as authoritative Session states.
		for i in range(40):
			var result: Dictionary = AI.step(board.state)
			if not result.get("valid", false) or int(board.state.get("faction", -1)) != 0:
				break
			var scene_before: Node = view.get("_scene")
			board.state = result["state"]
			main._process(0.0)
			await process_frame
			actions += 1
			if view.get("_scene") != scene_before:
				rebuilds += 1
				profile_ok += int(bool(view.get("_high_quality_live")) == hq)
				for unit in view.get("_scene").get_children():
					if str(unit.name).begins_with("Unidad3D_"):
						made += int(unit.has_meta(Shelf.MARK))
						pieced += int(not unit.has_meta(Shelf.MARK))
		if int(board.state.get("winner", -1)) != -1:
			break
		board.state = Session.end_turn(board.state)["state"]
		main._process(0.0)
		await process_frame
		# Faction 1: the board's real AI turn and presentation receipts.
		if bool(board.call("_begin_ai_turn")):
			while bool(board.call("_advance_ai_action")):
				var scene_before: Node = view.get("_scene")
				main._process(0.0)
				for f in range(3):
					await process_frame
				actions += 1
				if view.get("_scene") != scene_before:
					rebuilds += 1
					# Sampled while the battle is live (the view closes at the end).
					profile_ok += int(bool(view.get("_high_quality_live")) == hq)
			board.call("_complete_ai_turn")
		if int(board.state.get("faction", -1)) == 1 and int(board.state.get("winner", -1)) == -1:
			board.state = Session.end_turn(board.state)["state"]
		main._process(0.0)
		await process_frame
	var end_hp := _total_hp(board.state)
	print("R1_TEMPLATE_ROLES battle hq=%s actions=%d rebuilds=%d hp %d->%d hits=%d" % [hq, actions, rebuilds, start_hp, end_hp, Cache.hits - hits_before])
	check(rebuilds > 0 and profile_ok == rebuilds, "quality profile hq=%s live on every rebuild (%d/%d)" % [hq, profile_ok, rebuilds])
	check(actions >= 10, "battle played real actions")
	check(rebuilds >= 5, "3D scene rebuilt from cached templates")
	check(end_hp < start_hp, "battle dealt real damage")
	if hq:
		check(made > 0 and pieced == 0, "every unit comes from its file (%d, %d by pieces)" % [made, pieced])
		# The kinds that are not in the battle are read ahead, and the camps.
		check(Shelf.reads - reads <= Shelf.KINDS.size() + Shelf.CAMPS.size() - logical.size(), "no file is read twice")
	else:
		check(Cache.hits > hits_before, "battle reused templates")
		check(made == 0, "every unit is built by pieces")
	view.close_view(false)
	main.free()
	await process_frame
	for key in ready:
		var now: Array = _shelf_signature(key[0], key[1])
		check(now == ready[key], "ready-made %s of nation %d unchanged%s" % [key[0], key[1], _first_diff(now, ready[key])])
	# After the battle every template must still produce fresh-equal models.
	for key in keys:
		var label := "after battle %s/%d/%s/%d" % key
		var fresh: Node3D = Cache.battle_ready(key[0], Models.build(key[0], key[1], key[2], key[3]))
		var cached: Node3D = Cache.build(key[0], key[1], key[2], key[3])
		var got_a: Array = _signature(cached, cached)
		var want_a: Array = _signature(fresh, fresh)
		check(got_a == want_a, label + _first_diff(got_a, want_a))
		fresh.free()
		cached.free()
	# Templates created during the battle itself (battle factions/levels).
	for key in Cache._templates.keys():
		var parts: PackedStringArray = str(key).split("|")
		if parts.size() != 4 or not (parts[0] in NEW_ROLES or parts[0] in AUDIT_ROLES):
			continue
		var role := parts[0]
		var faction := int(parts[1])
		var finish := parts[2] == "1"
		var level := int(parts[3])
		var fresh2: Node3D = Cache.battle_ready(role, Models.build(role, faction, finish, level))
		var cached2: Node3D = Cache.build(role, faction, finish, level)
		var got: Array = _signature(cached2, cached2)
		var want: Array = _signature(fresh2, fresh2)
		check(got == want, "battle template unchanged " + str(key) + _first_diff(got, want))
		fresh2.free()
		cached2.free()

func _shelf_signature(role: String, nation: int) -> Array:
	var model: Node3D = Shelf.take(role, nation)
	var out: Array = _signature(model, model)
	model.free()
	return out

func _first_diff(got: Array, want: Array) -> String:
	if got == want:
		return ""
	for i in range(mini(got.size(), want.size())):
		if got[i] != want[i]:
			var row_got: Array = got[i]
			var row_want: Array = want[i]
			for j in range(mini(row_got.size(), row_want.size())):
				if row_got[j] != row_want[j]:
					return " first diff at %s field %d: got %s want %s" % [str(row_got[0]), j, str(row_got[j]).left(600), str(row_want[j]).left(600)]
			return " row %d differs in length" % i
	return " node count %d vs %d" % [got.size(), want.size()]

func _total_hp(state: Dictionary) -> int:
	var total := 0
	for unit in state.get("units", []):
		total += maxi(0, int(unit.get("hp", 0)))
	return total

func _owners_clear(node: Node) -> bool:
	for child in node.get_children():
		if child.owner != null or not _owners_clear(child):
			return false
	return true

func _first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for child in node.get_children():
		var found := _first_mesh(child)
		if found != null:
			return found
	return null

# Every stored property, recursively for nested materials, so a runtime
# change to any shared parameter (colour, roughness, shader uniform...) is
# detected, not only the handful of fields a visual review looks at.
func _resource_value(res: Resource, depth: int = 0) -> Variant:
	if res == null:
		return null
	if depth > 3:
		return res.get_class()
	if res is Texture2D:
		return [res.get_class(), res.get_width(), res.get_height(), res.resource_path]
	if res is TextureLayered:
		# Its stored list is made of new images each time: compare what they show.
		var layers: Array = [res.get_class(), res.get_width(), res.get_height(), res.get_format()]
		for layer in range(res.get_layers()):
			layers.append(hash(res.get_layer_data(layer).get_data()))
		return layers
	if res is Shader:
		return ["Shader", hash(res.code)]
	if res is ArrayMesh:
		var row: Array = ["ArrayMesh", res.get_surface_count(), res.get_aabb(), res.blend_shape_mode]
		for s in range(res.get_surface_count()):
			row.append(hash(res.surface_get_arrays(s)))
			row.append(res.surface_get_primitive_type(s))
			row.append(_resource_value(res.surface_get_material(s), depth + 1))
		return row
	var row: Array = [res.get_class()]
	for prop in res.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_STORAGE):
			continue
		var name: String = str(prop["name"])
		if name in ["resource_local_to_scene", "resource_name", "resource_path", "script"]:
			continue
		var value: Variant = res.get(name)
		if value is Resource:
			row.append([name, _resource_value(value, depth + 1)])
		elif value is Object:
			row.append([name, "OBJ"])
		else:
			row.append([name, hash(value)])
	if res is ShaderMaterial:
		for prop in res.get_property_list():
			var pname: String = str(prop["name"])
			if pname.begins_with("shader_parameter/"):
				var pv: Variant = res.get(pname)
				row.append([pname, _resource_value(pv, depth + 1) if pv is Resource else hash(pv)])
	return row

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
			_resource_value(node.material_override), _resource_value(node.material_overlay)])
	if node is MeshInstance3D:
		row.append(_resource_value(node.mesh))
		for s in range(node.get_surface_override_material_count()):
			row.append(_resource_value(node.get_surface_override_material(s)))
	if node is MultiMeshInstance3D:
		var mm: MultiMesh = node.multimesh
		row.append([mm.instance_count, hash(mm.buffer), _resource_value(mm.mesh)] if mm != null else null)
	var metas: Array = []
	for key in node.get_meta_list():
		var value: Variant = node.get_meta(key)
		# Node references (A01) are compared by their path inside the model.
		metas.append([key, Cache._encode_refs(root, value, [true]) if Cache._points_at_object(value) else _meta_value(value)])
	row.append(metas)
	var rows: Array = [row]
	for child in node.get_children():
		rows.append_array(_signature(root, child))
	return rows
