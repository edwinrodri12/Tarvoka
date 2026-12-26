extends SceneTree

# R2 (Edwin, S23 Ultra, 21-dic): confirming an order rebuilds the public 3D
# scene. Unit models nothing has animated are now carried over instead of
# being built again. This checks that a scene with carried models is equal,
# node by node (transforms, visibility, geometry, materials, instances), to
# the same state built from scratch: idle, after real moves and attacks, after
# damage, across viewers and qualities; and that hidden units never survive.
# The buildings and the relays are carried over in the same way.
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Finished = preload("res://scripts/ui/FinishedBuilding3D.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")

var failures := 0
var checks := 0
var view
var board

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("unit model reuse: " + label)

func _q(v: Vector3) -> Vector3:
	return v.snapped(Vector3.ONE * 0.001) + Vector3.ZERO

func _material(m: Material) -> String:
	if m == null:
		return "-"
	if m is BaseMaterial3D:
		return "%s/%.2f/%.2f/%d/%s/%s" % [m.albedo_color.to_html(), m.roughness, m.metallic, m.transparency, m.emission_enabled, m.albedo_texture != null]
	if m is ShaderMaterial:
		return "shader:%s" % str(m.shader.get_rid() if m.shader != null else "")
	return m.get_class()

func _mesh(mesh: Mesh) -> String:
	if mesh == null:
		return "-"
	var box: AABB = mesh.get_aabb()
	var out := "%d %s %s" % [mesh.get_surface_count(), _q(box.position), _q(box.size)]
	for i in mesh.get_surface_count():
		out += " " + _material(mesh.surface_get_material(i))
	return out

func _print_of(n: Node, path: String, out: PackedStringArray) -> void:
	var line := path + " " + n.get_class()
	if n is Node3D:
		var t: Transform3D = n.transform
		line += " %s %s %s %s v%s" % [_q(t.origin), _q(t.basis.x), _q(t.basis.y), _q(t.basis.z), n.visible]
	if n is GeometryInstance3D:
		line += " o:%s +%s s%d t%.2f" % [_material(n.material_override), _material(n.material_overlay), n.cast_shadow, n.transparency]
	if n is MeshInstance3D:
		line += " m:" + _mesh(n.mesh)
		for i in n.get_surface_override_material_count():
			line += " " + _material(n.get_surface_override_material(i))
	if n is MultiMeshInstance3D and n.multimesh != null:
		var mm: MultiMesh = n.multimesh
		line += " mm:%d/%d %s" % [mm.instance_count, mm.visible_instance_count, _mesh(mm.mesh)]
		for i in mm.instance_count:
			line += " %s%s" % [_q(mm.get_instance_transform(i).origin), _q(mm.get_instance_transform(i).basis.x)]
	out.append(line)
	var at := 0
	for c in n.get_children():
		# The engineer's effect holder stays, hidden and empty, once used.
		if str(c.name) == "V17_EfectosCombateInstanciados" and not c.visible:
			continue
		_print_of(c, path + "/%d" % at, out)
		at += 1

func _units(scene: Node3D) -> Dictionary:
	var out := {}
	for c in scene.get_children():
		if str(c.name).begins_with("Unidad3D_"):
			out[str(c.name)] = c
	return out

func _sites(scene: Node3D) -> Dictionary:
	var out := {}
	for c in scene.get_children():
		if str(c.name).begins_with("Instalacion3D_"):
			out[str(c.name)] = c
	return out

# First difference between a live model and the same unit built from scratch.
func _difference(live: Node, fresh: Node) -> String:
	var a := PackedStringArray()
	var b := PackedStringArray()
	_print_of(live, "", a)
	_print_of(fresh, "", b)
	if a.size() != b.size():
		return "%d nodes instead of %d" % [a.size(), b.size()]
	for i in a.size():
		if a[i] != b[i]:
			return "\n  live  %s\n  fresh %s" % [a[i].left(420), b[i].left(420)]
	return ""

func _fresh() -> Node3D:
	var scene: Node3D = Terrain.build(board.state, str(view._scene.get_meta("selected_unit_id")), view._viewing_side, false, false, false, false, false, view._high_quality_live)
	view._public_motion.apply_headings(scene, view._dims, view._viewing_side)
	return scene

func _same_as_fresh(label: String) -> void:
	var fresh := _fresh()
	var a := _units(view._scene)
	var b := _units(fresh)
	_check(a.keys().size() == b.keys().size(), "%s: %d units instead of %d" % [label, a.size(), b.size()])
	for id in b:
		if not a.has(id):
			_check(false, label + ": missing " + id)
			continue
		var diff := _difference(a[id], b[id])
		_check(diff.is_empty(), "%s: %s (%s) differs: %s" % [label, id, b[id].get_meta("tarvoka_logical_role"), diff])
		for key in ["cell", "faction", "selected", "tarvoka_logical_role", "visual_layer", "tarvoka_high_quality_requested"]:
			_check(a[id].get_meta(key) == b[id].get_meta(key), "%s: %s meta %s" % [label, id, key])
	var sa: Dictionary = view._scene.get_meta("render_stats")["units"]
	var sb: Dictionary = fresh.get_meta("render_stats")["units"]
	for key in ["visible", "detailed", "native_models", "apc_lod", "g11_lod", "g13_visible", "g13_lod8", "g13_lod13", "family_compatibility_models", "hidden_enemies", "fallback_markers"]:
		_check(sa[key] == sb[key], "%s: counter %s %s instead of %s" % [label, key, sa[key], sb[key]])
	var stands := _sites(view._scene)
	var built := _sites(fresh)
	_check(stands.keys() == built.keys(), label + ": the same buildings, in their order")
	for id in built:
		if not stands.has(id):
			continue
		var diff := _difference(stands[id], built[id])
		_check(diff.is_empty(), "%s: %s differs: %s" % [label, id, diff])
		_check(stands[id].get_meta_list().size() == built[id].get_meta_list().size(), "%s: %s has other marks" % [label, id])
		for key in built[id].get_meta_list():
			_check(stands[id].get_meta(key, null) == built[id].get_meta(key), "%s: %s meta %s" % [label, id, key])
	_check(view._scene.get_meta(Finished.CELLS, {}) == fresh.get_meta(Finished.CELLS, {}), label + ": the tiles with a building")
	fresh.free()

# The buildings that a rebuild had to make again.
func _made_again(label: String) -> Array:
	var before := _sites(view._scene)
	view._refresh_from_board()
	_same_as_fresh(label)
	var made := []
	var after := _sites(view._scene)
	for id in after:
		if not (is_instance_valid(before.get(id)) and before[id] == after[id]):
			made.append(id)
	return made

func _name_of(site: Dictionary) -> String:
	return "Instalacion3D_%s_%d_%d" % [site["kind"], site["pos"].x, site["pos"].y]

func _reused() -> int:
	return int(view._scene.get_meta("render_stats")["units"]["reused_models"])

func _unit(id: String) -> Dictionary:
	for u in board.state["units"]:
		if str(u["id"]) == id:
			return u
	return {}

func _idle(frames: int) -> void:
	for i in frames:
		await process_frame

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	board = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	main._default_high_quality_3d = true
	board.new_game(0, false, true, false, false, true, true, 0, 7, Vector2i(24, 18))
	var terrain: Array = board.state["terrain"]
	for y in terrain.size():
		for x in terrain[y].size():
			if str(terrain[y][x]) in ["mountain", "forest", "water", "road"] and x < 20:
				terrain[y][x] = "plain"
	board.state["units"] = []
	board.state.erase("opening")
	board.state["economy"]["next_unit"] = 1000
	var ids := {}
	var slot := Vector2i(1, 1)
	for role in Terrain.UnitTransfer.ROLES + ["fighter", "bomber", "ucav"]:
		var unit: Dictionary = Roles.make_unit("N%d" % (900 + ids.size()), 0, slot, role)
		slot += Vector2i(3, 0)
		if slot.x >= 17:
			slot = Vector2i(1, slot.y + 3)
		if bool(board.state["economy"].get("modern", false)):
			Logistics.equip(unit)
		board.state["units"].append(unit)
		ids[role] = str(unit["id"])
	# One enemy next to the tank to shoot at, one far away in the fog.
	var tank: Dictionary = _unit(ids["tank"])
	board.state["units"].append(Roles.make_unit("N890", 1, tank["pos"] + Vector2i(1, 0), "ifv"))
	board.state["units"].append(Roles.make_unit("N891", 1, Vector2i(23, 17), "line"))
	main._open_battle_3d()
	view = main.battle_3d_view
	await _idle(8)
	_check(_reused() == 0, "the first scene has nothing to reuse")

	# 1. Nothing changed: every reusable model is the same object, unchanged.
	var before := _units(view._scene)
	view._refresh_from_board()
	var after := _units(view._scene)
	_check(_sites(view._scene).size() >= 6, "the buildings of the base are in the scene")
	var kept := 0
	for id in after:
		if before.has(id) and is_instance_valid(before[id]) and before[id] == after[id]:
			kept += 1
	_check(kept == Terrain.UnitTransfer.ROLES.size() + 1, "%d models carried over" % kept)
	_check(_reused() == kept, "reported reuse")
	_same_as_fresh("idle refresh")
	await _idle(40)
	view._refresh_from_board()
	_same_as_fresh("idle refresh after frames")

	# 2. Real moves: the mover is animated, everything else is carried over.
	for role in ids:
		var id: String = ids[role]
		var start: Vector2i = _unit(id)["pos"]
		var target := Vector2i(-1, -1)
		for c in Hints.for_unit(board.state, id).get("moves", {}).keys():
			if c != start and absi(c.x - start.x) + absi(c.y - start.y) <= 2:
				target = c
				if (c - start).x != 0 and (c - start).y != 0:
					break
		_check(target.x >= 0, role + " can move")
		if target.x < 0:
			continue
		view.tap_battle_cell(start)
		view.tap_battle_cell(target)
		view.tap_battle_cell(target)
		_check(_unit(id)["pos"] == target, role + " moved")
		_check(_reused() >= Terrain.UnitTransfer.ROLES.size() - 2, "%s move: only %d carried" % [role, _reused()])
		if role in ["line", "engineer", "scout"]:
			# A soldier whose animation finished is carried over as well.
			for i in 1500:
				await process_frame
				if i > 5 and board.motion_effects.is_empty() and not view._public_motion._active.has(id):
					break
			var walked: Node = _units(view._scene)["Unidad3D_" + id]
			_check(not walked.has_meta(Terrain.TOUCHED), role + " is back at rest")
			view._refresh_from_board()
			_check(_units(view._scene)["Unidad3D_" + id] == walked, role + " carried over after its move")
			_same_as_fresh(role + " after a finished move")
			# Facing used to be forgotten from the second rebuild on.
			var facing: Vector2i = view._public_motion.heading_of(0, id)
			_check(facing != Vector2i.ZERO, role + " remembers its facing after a rebuild")
			view._refresh_from_board()
			view._refresh_from_board()
			_check(view._public_motion.heading_of(0, id) == facing, role + " keeps facing where it went")
			board.cancel_selection()
			continue
		await _idle(6)
		_check(role not in Terrain.UnitTransfer.ROLES or _units(view._scene)["Unidad3D_" + id].has_meta(Terrain.TOUCHED), role + " is marked while it moves")
		# In the middle of the animation: a rebuild never keeps that pose.
		view._refresh_from_board()
		_same_as_fresh(role + " refreshed mid-move")
		await _idle(4)
		board.cancel_selection()

	# 3. A unit leaves the board.
	var foe: Dictionary = _unit("N890")
	board.state["units"].erase(foe)
	view._refresh_from_board()
	_same_as_fresh("an enemy left the board")
	_check(not _units(view._scene).has("Unidad3D_N890"), "a removed unit is gone")
	board.state["units"].append(foe)

	# 4. Damage, selection and viewer changes.
	for role in ["tank", "line", "engineer", "attack_heli"]:
		_unit(ids[role])["hp"] = 1
	view._refresh_from_board()
	_same_as_fresh("damaged units")
	view._viewing_side = 0
	board.ai_enabled = false
	board.state["faction"] = 1
	view._refresh_from_board()
	_check(_reused() == 0, "models never cross to the other player's view")
	_same_as_fresh("other player's view")
	board.state["faction"] = 0
	view._refresh_from_board()
	_check(_reused() == 0, "nor back")
	_same_as_fresh("back to the first player")

	# 5. The buildings stay as long as they look the same.
	_check(_made_again("buildings, nothing new").is_empty(), "no building is made again for nothing")
	board.state["fog_enabled"] = false
	_check(not _made_again("buildings, all in sight").is_empty(), "those that come out of the fog change")
	_check(_made_again("buildings, still in sight").is_empty(), "and only once")
	var sites: Array = board.state["economy"]["sites"]
	for kind in ["city", "factory", "armor_plant", "airbase", "drone_center"]:
		var place: int = sites.find(sites.filter(func(one): return one["kind"] == kind)[0])
		var site: Dictionary = sites[place]
		var was: int = site["owner"]
		site["owner"] = 1 if was != 1 else 0
		_check(_made_again(kind + " taken") == [_name_of(site)], kind + ": only the one that changes hands")
		site["owner"] = was
		_check(_made_again(kind + " taken back") == [_name_of(site)], kind + ": and back")
	var town: Dictionary = sites.filter(func(one): return one["kind"] == "factory")[0]
	town["visual_level"] = 3
	_check(_made_again("another level") == [_name_of(town)], "only the one that goes up a level")
	town["visual_damage_stage"] = 2
	_check(_name_of(town) in _made_again("damaged"), "a damaged one")
	_check(_made_again("still damaged") == [_name_of(town)], "is a stand-in, which nobody keeps")
	town["visual_damage_stage"] = 0
	town.erase("visual_level")
	_check(_made_again("repaired") == [_name_of(town)], "repaired")
	# Relays also change with whoever stands on them.
	board.state["control"] = Relays.create(board.state["terrain"])
	var nodes: Array = board.state["control"].get("nodes", [])
	_check(nodes.size() >= 2, "there are relays")
	_check(_made_again("relays").size() == nodes.size(), "the relays are new")
	_check(_made_again("relays, nothing new").is_empty(), "the relays stay")
	nodes[0]["owner"] = 0
	_check(_made_again("a relay taken") == ["Instalacion3D_relay_%d_%d" % [nodes[0]["pos"].x, nodes[0]["pos"].y]], "only the relay that changes hands")
	var guard: Dictionary = _unit(ids["line"])
	var home: Vector2i = guard["pos"]
	guard["pos"] = nodes[1]["pos"]
	var under: String = "Instalacion3D_relay_%d_%d" % [nodes[1]["pos"].x, nodes[1]["pos"].y]
	_check(_made_again("somebody on a relay") == [under] and _sites(view._scene)[under].get_meta("relay_occupied_public"), "the relay makes room")
	guard["pos"] = home
	_check(_made_again("nobody on a relay") == [under] and not _sites(view._scene)[under].get_meta("relay_occupied_public"), "and is itself again")
	# Out of sight: as dark as its ground, and dark it stays.
	board.state["fog_enabled"] = true
	_check(not _made_again("back into the fog").is_empty(), "those out of sight change")
	_check(_made_again("still in the fog").is_empty(), "and only once, also in the dark")
	board.state.erase("control")
	view._refresh_from_board()

	# 6. Quality change: everything is built for the new profile.
	view._prefer_high_quality = false
	_check(_made_again("another quality").size() == _sites(view._scene).size(), "quality change rebuilds the buildings")
	_check(_reused() == 0, "quality change rebuilds")
	view._refresh_from_board()
	_check(_reused() > 0, "standard quality also carries models")
	_same_as_fresh("standard quality")

	# 7. No leak: nodes freed when the view closes.
	for i in 3:
		view._refresh_from_board()
		await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in 3:
		view._refresh_from_board()
		await process_frame
	_check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= orphans, "orphan nodes left by rebuilds: %d, then %d" % [orphans, int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])
	main.queue_free()
	await process_frame
	if failures == 0:
		print("PASS unit model reuse: %d checks, carried scenes equal fresh ones" % checks)
	else:
		print("FAIL unit model reuse: %d of %d" % [failures, checks])
	quit(mini(failures, 1))
