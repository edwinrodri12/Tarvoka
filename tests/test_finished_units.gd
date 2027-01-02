extends SceneTree

# The ready-made units and camps (assets/units/finished,
# scripts/ui/UnitArtShelf.gd) are what the factories make: the same pieces and
# paint as when they were baked, the same places in everything the battle can do
# with them, one mesh that follows, colours of its own for each unit that is
# damaged, no paint that the loading screen has not shown to the driver, and a
# reading that never holds the battle.
# Without a window the engine keeps no copies of a MultiMesh, and what needs
# them cannot be made: that part is checked only with one.
# ALL=1 looks at the eight nations and at every moment of each action.
const Bench = preload("res://tools/unit_art_bench.gd")
const Print = preload("res://tools/unit_art_print.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Shelf = preload("res://scripts/ui/UnitArtShelf.gd")
const Body = preload("res://scripts/ui/UnitBody3D.gd")
const Warmup = preload("res://scripts/ui/BattleWarmup3D.gd")
const CampActions = preload("res://scripts/ui/CampBattleActions3D.gd")
const Reduced = preload("res://tests/reduced_models.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const SHIPS := ["patrol","corvette","frigate","destroyer","missile_boat","submarine","landing_ship","usv"]
const COPIED := ["mobile_aa","sam","bomber"]
var failures := 0
var checks := 0
var host: Node3D
var blind := DisplayServer.get_name() == "headless"
var thorough := OS.get_environment("ALL") == "1"
var warmed := {}

func _initialize() -> void:
	_go.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 40:
			push_error("finished units: "+label)

func _go() -> void:
	host = Node3D.new()
	root.add_child(host)
	await process_frame
	_check(Shelf.KINDS.size() == 36,"the 36 units of the game")
	var empty := Node3D.new()
	for speck in Warmup.specks(empty):
		for need in Warmup.needs(speck):
			warmed[need] = true
		speck.free()
	empty.free()
	for i in Shelf.KINDS.size():
		var role: String = Shelf.KINDS[i]
		_check(Shelf.has(role),role+" has its file")
		if not Shelf.has(role):
			continue
		if not blind or role not in COPIED:
			_as_made(role,range(8) if thorough else [0,1+i%7])
			_same_rig(role)
		_alone(role)
		await process_frame
	_check(Shelf.CAMPS.size() == 12,"the four camps, whole and damaged")
	for i in Shelf.CAMPS.size():
		var camp: String = Shelf.CAMPS[i]
		_check(Shelf.has(camp),camp+" has its file")
		if Shelf.has(camp):
			_as_made(camp,range(8) if thorough else [0,1+i%7])
			_same_rig(camp)
		await process_frame
	await _camps()
	_every_quality()
	await _reading()
	host.free()
	if failures == 0:
		print("PASS finished units: %d checks" % checks)
	quit(mini(failures,1))

func _as_made(role: String, nations: Array) -> void:
	var prints: Array = load(Shelf.path_of(role)).get_meta("prints")
	for nation in nations:
		var model: Node3D = Terrain.finished_model(role,nation)
		_check(model != null and Print.differs(Print.new().of(model),prints[nation]) < 0,
			"%s has changed since it was baked (nation %d): run tools/bake_unit_art.gd" % [role,nation])
		if model != null:
			model.free()

static func _far(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) > 0.0005 or a.basis.x.distance_to(b.basis.x) > 0.001 or a.basis.y.distance_to(b.basis.y) > 0.001 or a.basis.z.distance_to(b.basis.z) > 0.001

# How a piece is painted: only its colour counts in those without light.
static func _look(node: Node) -> Array:
	var out := []
	for where in Bench._slots(node):
		var coat: Material = node.get(where)
		if coat is StandardMaterial3D:
			out.append([coat.albedo_color] if coat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED else [coat.albedo_color,coat.metallic,coat.roughness,
				Color(coat.emission*coat.emission_energy_multiplier,1.0) if coat.emission_enabled else Color.BLACK])
		elif coat is ShaderMaterial and coat.shader != null:
			out.append(coat.shader.get_shader_uniform_list().map(func(number): return coat.get_shader_parameter(number.name)))
	return out

# The shape that it has now: some change it for another one.
static func _shape(node: Node) -> AABB:
	return node.mesh.get_aabb() if node is MeshInstance3D and node.mesh != null else AABB()

# What about a paint may change from one moment to the next.
static func _switched(paint: Material) -> Variant:
	return [paint,paint.emission_enabled,paint.transparency] if paint is BaseMaterial3D else paint

# What the driver has to write to draw the loose pieces that are seen now, the
# ones that the code has just made included.
func _new_paints(model: Node3D, body: Body, told: Dictionary) -> Array:
	var out := []
	for piece: GeometryInstance3D in model.find_children("*","GeometryInstance3D",true,false):
		if piece == body or piece.get_parent() == body or piece.layers == 0 or not Bench._draws(piece) or not Bench.shown(model,piece):
			continue
		var key: Array = [piece.cast_shadow,piece is MultiMeshInstance3D]+Warmup.paints(piece).map(_switched)
		if not told.has(key):
			Warmup.forget()
			told[key] = Warmup.needs(piece).filter(func(need): return not warmed.has(need))
		if not told[key].is_empty():
			out.append(piece)
	return out

static func _alike(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		for k in a[i].size():
			if not (a[i][k].is_equal_approx(b[i][k]) if a[i][k] is Color else is_equal_approx(float(a[i][k]),float(b[i][k]))):
				return false
	return true

static func _spread(node: Node) -> int:
	return hash(node.multimesh.buffer) if node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.instance_count > 0 else 0

# Node by node, in everything the battle can make a unit do; and where the
# single mesh puts each of its parts, and in which colours.
func _same_rig(role: String) -> void:
	var bench := Bench.new(host,role)
	if not blind:
		bench._watch(Bench.QUICK)
		_check(bench.watched() == load(Shelf.path_of(role)).get_meta("watched"),
			role+" does with its pieces something it did not do when it was baked: run tools/bake_unit_art.gd")
	# The second one is a copy of the first, like nearly all in a battle.
	bench.fresh(0).free()
	var raw := bench.fresh(0)
	var ready := _standing(role,0)
	var art: Resource = load(Shelf.path_of(role))
	var body := _body(ready)
	var nodes: Array = Bench.every(ready).filter(func(node): return node != body and node.get_parent() != body)
	var twins: Array = Array(art.get_meta("twins")).map(func(where): return Bench.at_address(raw,where))
	_check(nodes.size() == twins.size(),role+" has the nodes of its rig")
	if nodes.size() != twins.size():
		return
	ready.set_meta("tarvoka_model_touched",true)
	body._process(0.0)
	var twin_of := {}
	var coated := []
	for i in nodes.size():
		twin_of[nodes[i]] = twins[i]
		var says: Array = Bench._slots(nodes[i]) if nodes[i] is GeometryInstance3D else []
		if Bench._draws(nodes[i]) or says.any(func(where): return nodes[i].get(where) != null and nodes[i].get(where).resource_local_to_scene):
			coated.append(i)
	var parts: Array = body._nodes.map(func(node): return twin_of[node])
	var anchor: Node3D = twin_of[body._anchor]
	var resting := {}
	var replaced := {}
	for row in body._standins:
		resting[row[1]-1] = true
		replaced[row[0]] = true
	var times: Array = Bench.TIMES if thorough else Bench.QUICK
	var steps := []
	bench.play(raw,func(stage,kind,t):
		var now := []
		for node in twins:
			now.append([node.transform,node.visible,_spread(node),null,_shape(node)] if node is Node3D else [])
		for i in coated:
			now[i][3] = _look(twins[i])
		var home: Transform3D = anchor.global_transform.affine_inverse()
		var places := []
		for i in parts.size():
			var place: Transform3D = parts[i].global_transform
			if body._copies.has(i):
				place *= parts[i].multimesh.get_instance_transform(body._copies[i])
			places.append(home*place*body._rests[i] if Bench.shown(raw,parts[i]) and not resting.has(i) else null)
		steps.append([now,places,Bench.shown(raw,anchor),"%s %s %.2f" % [stage,kind,t]]),times)
	var turn := [0]
	var wrong := {}
	var told := {}
	bench.play(ready,func(_stage,kind,_t):
		var due: Array = steps[turn[0]]
		turn[0] += 1
		if kind != "arsenal":
			for piece in _new_paints(ready,body,told):
				wrong["a paint that the loading screen does not show (%s)" % piece.name] = due[3]
		for i in range(1,nodes.size()):
			var node: Node = nodes[i]
			if not node is Node3D:
				continue
			var twin: Array = due[0][i]
			var why := ""
			if _far(node.transform,twin[0]):
				why = "place"
			elif node.visible != twin[1] and not replaced.has(node) and not (node is MultiMeshInstance3D and not node.visible and not Bench.shown(raw,twins[i])):
				why = "seen or not"
			elif not blind and node is MultiMeshInstance3D and node.multimesh != null and _spread(node) != twin[2]:
				why = "copies"
			elif twin[3] != null and not _alike(_look(node),twin[3]):
				why = "paint"
			elif node is MeshInstance3D and node.mesh != null and not _shape(node).is_equal_approx(twin[4]):
				why = "shape"
			if why != "":
				wrong["%s of %s" % [why,ready.get_path_to(node)]] = due[3]
		body._process(0.0)
		if Bench.shown(ready,body) != due[2]:
			wrong["the mesh, seen or not"] = due[3]
		if not Bench.shown(ready,body):
			return
		if body.transform != Transform3D.IDENTITY:
			wrong["place of the mesh"] = due[3]
		var paint: ShaderMaterial = body.material_override
		if body._shade != null and body._shade.material_override != paint:
			wrong["paint of the shadow"] = due[3]
		var moved: bool = paint.get_shader_parameter("moves") != null and paint.get_shader_parameter("still") == false
		var rows: PackedVector4Array = paint.get_shader_parameter("moves") if moved else PackedVector4Array()
		for i in parts.size():
			var here := Transform3D.IDENTITY
			if moved:
				var a := rows[i*3]
				var b := rows[i*3+1]
				var c := rows[i*3+2]
				here = Transform3D(Vector3(a.x,b.x,c.x),Vector3(a.y,b.y,c.y),Vector3(a.z,b.z,c.z),Vector3(a.w,b.w,c.w))
			var there: Variant = due[1][i]
			if there == null and here.basis.x != Vector3.ZERO or there != null and _far(here,there):
				wrong["part %s of the mesh" % body._nodes[i].name] = due[3]
		var paints: PackedColorArray = paint.get_shader_parameter("paints")
		for row in body._coats:
			if not paints[row[2]-1].is_equal_approx(row[0].albedo_color) or row[3] > 0 and not paints[row[3]-1].is_equal_approx(row[0].emission):
				wrong["colour of the mesh"] = due[3]
			for n in row[1]:
				if not is_equal_approx(paint.get_shader_parameter("finishes")[n].y,row[0].roughness) or row[3] > 0 and not is_equal_approx(paint.get_shader_parameter("extras")[n].z,Body._light(row[0])):
					wrong["shine of the mesh"] = due[3]
		,times)
	checks += turn[0]
	_check(turn[0] == steps.size() and wrong.is_empty(),"%s does not move as its pieces: %s" % [role,str(wrong).left(400)])
	raw.free()
	ready.free()

func _standing(role: String, nation: int) -> Node3D:
	var model: Node3D = Shelf.take(role,nation)
	Terrain.condition(model,role,99)
	host.add_child(model)
	if Bench.Models.InfantryFamily.supports(Terrain.tactical_art_role(role)):
		Bench.Models.pose_model(Terrain.tactical_art_role(role),model,"idle",0.0,Vector2i(0,-1))
	return model

static func _body(model: Node3D) -> Body:
	return Bench.every(model).filter(func(node): return node is Body)[0]

static func _paint_of(body: Body) -> Array:
	return ["finishes","extras","paints"].map(func(what): return body.material_override.get_shader_parameter(what).duplicate())

# What happens to a unit stays with it: neither its sisters nor the paint they
# share change, and it goes back to that paint once it is well again.
func _alone(role: String) -> void:
	var hurt := _standing(role,2)
	var well := _standing(role,2)
	var other := _standing(role,5)
	for model in [hurt,well,other]:
		_body(model)._process(0.0)
	_framed(role,_body(well))
	_check(_body(hurt).mesh == _body(other).mesh,role+": one mesh for all nations")
	_check(_paint_of(_body(well))[2] != _paint_of(_body(other))[2],role+": each nation in its colours")
	var before := [_paint_of(_body(well)),_paint_of(_body(other))]
	var shared: Material = _body(hurt)._paint
	var of_nation := ["finishes","extras","paints"].map(func(what): return shared.get_shader_parameter(what).duplicate())
	_check(_body(hurt)._paint == _body(well)._paint and _body(well)._paint != _body(other)._paint,role+": one paint for each nation")
	Terrain.condition(hurt,role,1)
	hurt.set_meta("tarvoka_model_touched",true)
	Bench.Models.pose_model(Terrain.tactical_art_role(role),hurt,"attack",0.5,Vector2i(1,0)) if role not in Bench.STAGED else null
	for model in [hurt,well,other]:
		_body(model)._process(0.0)
	_check([_paint_of(_body(well)),_paint_of(_body(other))] == before,role+": its damage is not of the others")
	_check(["finishes","extras","paints"].map(func(what): return shared.get_shader_parameter(what)) == of_nation,role+": the shared paint does not change")
	_check(_body(hurt)._own == null or _body(hurt)._own != _body(well)._own,role+": a paint of its own")
	var visible: Array = Bench.every(well).filter(func(node): return node is GeometryInstance3D and node.layers != 0 and node.is_visible_in_tree() and Bench._draws(node))
	_check(visible.size() <= 14,"%s at rest is %d drawings" % [role,visible.size()])
	for model in [hurt,well,other]:
		model.free()

# The previews frame a unit with a few points of each part: next to nothing of
# the mesh is left out, and no room is wasted.
func _framed(role: String, body: Body) -> void:
	var arrays := body.mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return
	for turn in [0.0,0.73,2.1,-2.39]:
		var view := Transform3D(Basis(Vector3.UP,turn)*Basis(Vector3.RIGHT,-0.42),Vector3.ZERO).affine_inverse()
		var whole := AABB()
		for point in (view*body.global_transform)*(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			whole = whole.expand(point) if whole != AABB() else AABB(point,Vector3.ZERO)
		var box := body.outline(view)
		var slack: float = 0.015*whole.size.length()
		_check(box.grow(slack).encloses(whole) and whole.grow(slack).encloses(box),"%s seen from %.2f: %s instead of %s" % [role,turn,box,whole])

# One drawing for each camp in every quality, exactly where it stood by pieces,
# and moving while it is put up.
func _camps() -> void:
	var land := []
	for y in 12:
		land.append([])
		for x in 16:
			land[y].append("plain")
	var state := {"terrain":land,"units":[Roles.make_unit("u",0,Vector2i(3,2),"line")],"economy":{},"faction":0,"camps":[]}
	for i in 12:
		var kind: String = Shelf.CAMPS[i].get_slice("_",1)
		state["camps"].append({"kind":kind,"pos":Vector2i(1+i,2),"owner":i%2,"hp":[10,6,2][i%3],"max_hp":10,"vision":5 if kind == "reconocimiento" else 0})
	var ready := [true,false].map(func(high): return Terrain.build(state,"",0,false,false,false,false,false,high))
	Reduced.units()
	var pieces := Terrain.build(state,"",0,false,false,false,false,false,true)
	Reduced.none()
	host.add_child(ready[0])
	await process_frame
	await process_frame
	for i in 12:
		var camp: Dictionary = state["camps"][i]
		var name := "CampamentoTactico_%s_%d_2" % [camp["kind"],1+i]
		var one: Node3D = ready[0].get_node(name)
		var other: Node3D = pieces.get_node(name)
		_check(one.get_meta(Shelf.MARK,"") == Shelf.CAMPS[i] and ready[1].get_node(name).get_meta(Shelf.MARK,"") == Shelf.CAMPS[i],name+" is ready-made in every quality")
		_check(not other.has_meta(Shelf.MARK),name+" by pieces")
		_check(one.transform.is_equal_approx(other.transform) and one.transform.is_equal_approx(ready[1].get_node(name).transform),"%s stands in its place: %s, %s" % [name,one.transform,other.transform])
		for meta in other.get_meta_list():
			_check(str(one.get_meta(meta,"")) == str(other.get_meta(meta)),"%s says the same: %s" % [name,meta])
		_check(Warmup.drawn(one).size() == 2,"%s is one drawing and its shadow" % name)
		_check(_body(one)._own == null,name+" does not move once it stands")
	var before := state.duplicate(true)
	before["camps"] = []
	for i in [0,3,6,9]:
		var camp: Dictionary = state["camps"][i]
		var actions := CampActions.new()
		ready[0].add_child(actions)
		var after := state.duplicate(true)
		after["camps"] = [camp]
		before["faction"] = camp["owner"]
		_check(actions.play_committed("deploy_camp",before,{"valid":true,"state":after,"camp_pos":camp["pos"],"camp_kind":camp["kind"]},0),camp["kind"]+" is put up")
		var body := _body(ready[0].get_node("CampamentoTactico_%s_%d_2" % [camp["kind"],1+i]))
		body._process(0.0)
		var folded: PackedVector4Array = body._rows.duplicate()
		actions.advance(CampActions.DEPLOY_TIME*0.6)
		body._process(0.0)
		_check(body._own != null and body._rows != folded,camp["kind"]+": its mesh is put up piece by piece")
		actions.advance(CampActions.DEPLOY_TIME)
		body._process(0.0)
		_check(body._own == null and not body._model.has_meta(Body.TOUCHED),camp["kind"]+": and rests again")
		actions.free()
	for scene in ready+[pieces]:
		scene.free()

# The same units in the same places whatever the quality of the picture: they
# cost less than any reduced one.
func _every_quality() -> void:
	var land := []
	for y in 12:
		land.append([])
		for x in 16:
			land[y].append("water" if y > 7 else "plain")
	var state := {"terrain":land,"units":[],"economy":{}}
	for i in Shelf.KINDS.size():
		state["units"].append(Roles.make_unit("u%d" % i,i%2,Vector2i(i%16,(8 if Shelf.KINDS[i] in SHIPS else 0)+i/16),Shelf.KINDS[i]))
	var scenes := [true,false].map(func(high): return Terrain.build(state,"",0,false,false,false,false,false,high))
	for scene in scenes:
		host.add_child(scene)
	for unit in state["units"]:
		var pair := scenes.map(func(scene): return scene.get_node_or_null("Unidad3D_"+unit["id"]))
		_check(pair[0] != null and pair[1] != null,unit["role"]+" is in both")
		if pair[0] == null or pair[1] == null:
			continue
		_check(pair.all(func(model): return model.get_meta(Shelf.MARK,"") == unit["role"]),unit["role"]+" ready-made in every quality")
		_check(pair[0].transform == pair[1].transform,unit["role"]+" stands at the same place: %s, %s" % [pair[0].transform,pair[1].transform])
	for scene in scenes:
		scene.free()

# Read ahead, one after another, in an order that says nothing; whoever needs
# one of them before its turn gets it at once.
func _reading() -> void:
	Shelf.clear()
	var before := Shelf.reads
	Shelf.ask(Shelf.KINDS)
	Shelf.ask(Shelf.KINDS)
	_check(Shelf._queue.size() == 36,"each one is asked for once: %d" % Shelf._queue.size())
	_check(Shelf.tick() and Shelf._reading == Shelf.path_of(Shelf.KINDS[0]),"one by one, in order")
	var last: String = Shelf.KINDS.back()
	var model: Node3D = Shelf.take(last,3)
	_check(model != null and Shelf.reads == before+1,"one out of turn does not wait for the others")
	model.free()
	model = Shelf.take(Shelf.KINDS[0],1)
	_check(model != null and Shelf.at_hand(Shelf.KINDS[0]),"nor does the one that is on its way")
	model.free()
	var frames := 0
	while Shelf.tick() and frames < 3000:
		frames += 1
		await process_frame
	_check(Shelf.reads == before+36,"all of them read once: %d" % (Shelf.reads-before))
	var reads := Shelf.reads
	for role in Shelf.KINDS:
		Shelf.take(role,6).free()
	_check(Shelf.reads == reads,"and never again")
	_check(Shelf.take("tank",8) == null and Shelf.take("tank",-1) == null and Shelf.take("carroza",0) == null,"nothing for whom there is nothing")
	Shelf.clear()
	Shelf.ask(Shelf.KINDS)
	Shelf.tick()
	Shelf.forget_the_rest()
	frames = 0
	while Shelf.tick() and frames < 600:
		frames += 1
		await process_frame
	_check(Shelf._read.size() == 1,"leaving the battle leaves the rest unread: %d" % Shelf._read.size())