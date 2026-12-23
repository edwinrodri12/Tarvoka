extends Node3D

# Edwin (S23 Ultra, 23-dic): "salen las animaciones de que una unidad hizo un
# ataque pero no veo las otras unidades con sus animaciones de que están
# recibiendo dicho daño". This node shows the receiving side of every public
# exchange, for all 35 roles: the shot arriving, the blast on the target, its
# recoil, the damage number, the health bar going down, the answer of the
# defender, the wreck, and smoke or fire on units left badly damaged.
#
# It only reads the presentation cues TouchBoard already filtered by fog. It
# lives beside the battle scene, not inside it: the scene is rebuilt right
# after each order, exactly when the hit has to be seen.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Timing = preload("res://scripts/ui/HitTiming.gd")
const Sfx = preload("res://scripts/audio/SfxPlayerV1.gd")

const REACT := 0.45
const STRIKE_LEAD := 0.30
const STRIKE := 0.55
const NUMBER := 1.35
const DRAIN := 0.40
const WRECK := 1.7
const INFANTRY := ["line","scout","assault","piercer","engineer"]
# These bring their own wreck (see TouchBoard.claim_native_wreck).
const OWN_WRECK := ["corvette","landing_ship","patrol","fighter","bomber","missile_boat",
	"submarine","usv","ucav","frigate","transport_heli","loitering"]
const MAX_PARTICLES := 224
const STRIDE := 20

var _clock := 0.0
var _board_id := 0
var _last_serial := 0
var _hits: Array[Dictionary] = []
var _strikes: Array[Dictionary] = []
var _numbers: Array[Dictionary] = []
var _drains := {}
var _wrecks := {}
var _bursts: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _wounded: Array = []
var _rng := RandomNumberGenerator.new()
var _mesh: MultiMesh
var _buffer := PackedFloat32Array()
static var _burnt: StandardMaterial3D
static var _shader: Shader

func _init() -> void:
	name = "ImpactosDeCombate3D"
	_rng.seed = 7
	_buffer.resize(MAX_PARTICLES * STRIDE)
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.use_colors = true
	_mesh.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_mesh.mesh = quad
	_mesh.instance_count = MAX_PARTICLES
	# One fully transparent quad is always drawn, so this shader is compiled
	# behind the loading screen and not at the first shot of the battle.
	_mesh.visible_instance_count = 1
	_mesh.buffer = _buffer
	var draw := MultiMeshInstance3D.new()
	draw.name = "Particulas"
	draw.multimesh = _mesh
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.custom_aabb = AABB(Vector3(-500,-50,-500),Vector3(1000,100,1000))
	var material := ShaderMaterial.new()
	material.shader = _particle_shader()
	material.render_priority = 4
	draw.material_override = material
	add_child(draw)

# Everything in one draw call. Premultiplied alpha lets the same quad batch
# hold glowing fire (custom.y = 1) and dark smoke (custom.y = 0).
static func _particle_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying flat vec4 tint;
varying flat vec4 kind;
void vertex() {
	tint = COLOR;
	kind = INSTANCE_CUSTOM;
	float size = length(MODEL_MATRIX[0].xyz);
	float c = cos(kind.x), s = sin(kind.x);
	vec2 p = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	VERTEX = vec3(p, 0.0);
	if (kind.z < 1.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
		// Drawn in front of the body it hits. The camera is orthographic, so
		// this changes the depth test and not the place on screen.
		MODELVIEW_MATRIX[3].z += 1.7;
	} else {
		VERTEX = vec3(p.x, 0.0, p.y);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(size,0.0,0.0,0.0), vec4(0.0,size,0.0,0.0), vec4(0.0,0.0,size,0.0), MODEL_MATRIX[3]);
	}
}
void fragment() {
	vec2 d = (UV - 0.5) * 2.0;
	float r = length(d);
	float lump = 0.10 * sin(atan(d.y, d.x) * 5.0 + kind.x * 3.0);
	float a;
	if (kind.z < 0.5) {
		a = 1.0 - smoothstep(0.52 + lump, 0.92 + lump * 0.8, r);
	} else if (kind.z < 1.5) {
		a = pow(max(0.0, 1.0 - r), 1.6);
	} else {
		a = smoothstep(0.62, 0.80, r) * (1.0 - smoothstep(0.86, 1.0, r));
	}
	a *= tint.a;
	vec3 light = tint.rgb * mix(1.0 - 0.28 * smoothstep(-0.4, 0.9, d.y), 1.0, kind.y);
	ALBEDO = light * a;
	ALPHA = a * (1.0 - kind.y);
}
"""
	return _shader

static func burnt_material() -> StandardMaterial3D:
	if _burnt == null:
		_burnt = StandardMaterial3D.new()
		_burnt.albedo_color = Color("#3d3733")
		_burnt.roughness = 0.95
	return _burnt

func reset() -> void:
	_hits.clear()
	_strikes.clear()
	_numbers.clear()
	_drains.clear()
	_bursts.clear()
	_particles.clear()
	_wounded = []
	for id in _wrecks:
		if is_instance_valid(_wrecks[id].model):
			_wrecks[id].model.queue_free()
	_wrecks.clear()
	_board_id = 0
	_mesh.visible_instance_count = 1
	_buffer.fill(0.0)
	_mesh.buffer = _buffer

func busy() -> bool:
	return not (_hits.is_empty() and _strikes.is_empty() and _numbers.is_empty() and _wrecks.is_empty() and _bursts.is_empty() and _particles.is_empty())

static func _domain(role: String) -> String:
	return Domains.domain(Roles.PROFILES.get(role,{}) if Roles.PROFILES.has(role) else Roles.Arsenal.profile(role))

static func _air(role: String) -> bool:
	return _domain(role) == Domains.AIR

static func _naval(role: String) -> bool:
	return _domain(role) == Domains.NAVAL

# Where a unit of this role stands, with or without a model on the tile.
static func anchor(cells: Dictionary, cell: Vector2i, role: String) -> Vector3:
	var lift: float = 2.55 if _air(role) else (0.75 if role in INFANTRY else 0.95)
	return Terrain.world_at(cell) + Vector3.UP * (Terrain.model_surface_y(cells,cell) + lift)

# Called every frame before the units are posed.
func advance(delta: float, board: Control, viewer: int, scene: Node3D, cells: Dictionary) -> void:
	if not is_instance_valid(board):
		return
	if _board_id != board.get_instance_id():
		reset()
		_board_id = board.get_instance_id()
	_ingest(board,viewer,scene,cells)
	_clock += clampf(delta,0.0,Timing.MAX_STEP)
	for list in [_hits,_strikes,_numbers]:
		for i in range(list.size()-1,-1,-1):
			if _clock >= float(list[i]["end"]):
				list.remove_at(i)
	for id in _drains.keys():
		if _clock >= float(_drains[id]["start"]) + DRAIN * 2.0:
			_drains.erase(id)
	_step_wrecks()
	_step_particles(clampf(delta,0.0,Timing.MAX_STEP),bool(board.get("battery_saver")))

func _ingest(board: Control, viewer: int, scene: Node3D, cells: Dictionary) -> void:
	for effect in board.combat_effects:
		var serial: int = int(effect.get("serial",0))
		if serial <= _last_serial:
			continue
		_last_serial = serial
		if effect.get("viewer",viewer) != viewer or not cells.has(effect["target"]):
			continue
		var origin: Vector2i = effect.get("origin",Vector2i(-1,-1))
		var target: Vector2i = effect["target"]
		var attacker: String = str(effect.get("attacker_role",""))
		var defender: String = str(effect.get("defender_role",""))
		var structure: bool = bool(effect.get("structure",false))
		var seen_from: bool = origin.x >= 0 and cells.has(origin)
		var impact: float = _clock + Timing.impact_at(attacker if seen_from else "")
		var blast: bool = Sfx.public_impact_cue(effect).begins_with("explosion")
		if seen_from and not bool(effect.get("consumed",false)):
			_shot(anchor(cells,origin,attacker),anchor(cells,target,defender),impact,blast,attacker)
		_receive({"id":str(effect.get("target_id","")),"cell":target,"role":defender,"from":origin,
			"damage":int(effect.get("damage",0)),"destroyed":bool(effect.get("destroyed",false)),
			"blast":blast,"structure":structure},impact,cells)
		if bool(effect.get("consumed",false)) and seen_from and _wrecks.has(str(effect.get("actor_id",""))):
			# A kamikaze drone flies into its target instead of vanishing.
			var dive: Dictionary = _wrecks[str(effect["actor_id"])]
			dive["dive_to"] = anchor(cells,target,defender)
			dive["start"] = impact
			dive["from_clock"] = _clock
		var counter: int = int(effect.get("counter_damage",0))
		if seen_from and counter > 0:
			var back: float = impact + Timing.COUNTER_AFTER
			var counter_blast: bool = Sfx.public_impact_cue({"origin":target,"attacker_role":defender,"defender_role":attacker}).begins_with("explosion")
			_strikes.append({"id":str(effect.get("target_id","")),"cell":target,"role":defender,
				"heading":origin-target,"start":back-STRIKE_LEAD,"end":back-STRIKE_LEAD+STRIKE})
			_shot(anchor(cells,target,defender),anchor(cells,origin,attacker),back,counter_blast,defender)
			_receive({"id":str(effect.get("actor_id","")),"cell":origin,"role":attacker,"from":target,
				"damage":counter,"destroyed":bool(effect.get("counter_destroyed",false)),
				"blast":counter_blast,"structure":false},back,cells)

func _receive(hit: Dictionary, at: float, cells: Dictionary) -> void:
	var center: Vector3 = anchor(cells,hit["cell"],hit["role"])
	var damage: int = hit["damage"]
	var friendly_text: String = "-%d" % damage if damage > 0 else "SIN DAÑO"
	_numbers.append({"world":center+Vector3.UP*(0.55 if _air(hit["role"]) else 0.95),"text":friendly_text,"damage":damage,
		"destroyed":hit["destroyed"],"structure":hit["structure"],"start":at,"end":at+NUMBER})
	if damage <= 0 and not hit["destroyed"]:
		return
	hit["start"] = at
	hit["end"] = at + REACT
	hit["push"] = Vector3(hit["cell"].x-hit["from"].x,0,hit["cell"].y-hit["from"].y).normalized() if hit["from"].x >= 0 else Vector3.ZERO
	_hits.append(hit)
	if not hit["structure"] and not hit["id"].is_empty():
		_drains[hit["id"]] = {"damage":damage,"start":at}
	var size: float = 1.0 if hit["role"] in INFANTRY else 1.55
	if hit["destroyed"]:
		size *= 1.5
		if _wrecks.has(hit["id"]):
			_wrecks[hit["id"]]["start"] = at
	_bursts.append({"at":at,"world":center,"size":size,"blast":hit["blast"] or hit["destroyed"],
		"water":_naval(hit["role"]),"man":hit["role"] in INFANTRY and not hit["blast"]})
	if hit["destroyed"] and hit["role"] not in INFANTRY:
		_bursts.append({"at":at+0.20,"world":center+Vector3(0.18,0.12,-0.1),"size":1.35,"blast":true,"water":false,"man":false})

# A short glowing streak that lands exactly when the hit happens.
# Launchers, ships and aircraft with their own missiles already show theirs.
func _shot(from: Vector3, to: Vector3, impact: float, heavy: bool, role: String) -> void:
	if role in OWN_WRECK or role in ["mlrs","mobile_aa"]:
		return
	# Howitzers lob their shell; everything else fires straight.
	var lob: bool = role in ["artillery","spg"]
	var flight: float = 0.26 if lob else 0.17
	for i in range(6):
		var lag: float = float(i) * 0.012
		_particles.append({"p":from,"v":(to-from)/flight+Vector3.UP*(6.4/flight if lob else 0.0),"born":impact-flight+lag,"life":flight-lag,
			"s0":(0.34 if heavy else 0.22)*(1.0-float(i)*0.11),"s1":0.16,"c0":Color(1.0,0.86,0.45,0.95-float(i)*0.12),
			"c1":Color(1.0,0.62,0.22,0.6),"glow":1.0,"kind":1.0,"g":12.8/(flight*flight) if lob else 0.0,"spin":0.0,"drag":0.0})

func _add(born: float, p: Vector3, v: Vector3, life: float, s0: float, s1: float, c0: Color, c1: Color,
		glow: float, kind: float = 0.0, g: float = 0.0, drag: float = 0.0) -> void:
	_particles.append({"p":p,"v":v,"born":born,"life":life,"s0":s0,"s1":s1,"c0":c0,"c1":c1,
		"glow":glow,"kind":kind,"g":g,"spin":_rng.randf()*TAU,"drag":drag})

func _explode(burst: Dictionary) -> void:
	var at: float = burst["at"]
	var c: Vector3 = burst["world"]
	var k: float = burst["size"]
	if not burst["blast"]:
		# Small arms: three quick strikes on the body, sparks and dust.
		for i in range(3):
			var spot: Vector3 = c + Vector3(_rng.randf_range(-0.22,0.22),_rng.randf_range(-0.12,0.35),_rng.randf_range(-0.22,0.22))
			var t: float = at + float(i) * 0.07
			_add(t,spot,Vector3.ZERO,0.13,0.55*k,0.15,Color(1,0.93,0.66,1),Color(1,0.6,0.2,0),1.0,1.0)
			for j in range(4):
				var out := Vector3(_rng.randf_range(-1,1),_rng.randf_range(0.4,1.6),_rng.randf_range(-1,1))
				_add(t,spot,out*1.7,0.34,0.11,0.03,Color(1,0.85,0.45,1),Color(1,0.45,0.12,0.2),1.0,1.0,5.5)
			var dust := Color(0.62,0.55,0.45,0.55) if burst["man"] else Color(0.45,0.45,0.47,0.5)
			_add(t,spot,Vector3(0,0.35,0),0.5,0.22,0.55,dust,Color(dust,0.0),0.0)
	else:
		_add(at,c,Vector3.ZERO,0.15,1.9*k,1.1*k,Color(1,0.95,0.78,1),Color(1,0.7,0.3,0),1.0,1.0)
		_add(at,Vector3(c.x,c.y-0.55,c.z),Vector3.ZERO,0.34,0.4*k,2.3*k,Color(1,0.82,0.5,0.75),Color(1,0.6,0.3,0),1.0,2.0)
		for i in range(7):
			var out := Vector3(_rng.randf_range(-1,1),_rng.randf_range(0.0,1.2),_rng.randf_range(-1,1)).normalized()
			_add(at+0.02,c+out*0.10*k,out*1.5*k,0.42,0.34*k,0.62*k,Color(1,0.72,0.26,0.95),Color(0.85,0.22,0.06,0),0.8,0.0,0.0,4.0)
		for i in range(6):
			var out := Vector3(_rng.randf_range(-1,1),_rng.randf_range(0.5,1.4),_rng.randf_range(-1,1))
			_add(at+0.10,c+out*0.14*k,out*0.55*k,0.95,0.34*k,0.85*k,Color(0.40,0.37,0.35,0.78),Color(0.62,0.60,0.58,0),0.0,0.0,-0.35,1.5)
		for i in range(9):
			var out := Vector3(_rng.randf_range(-1,1),_rng.randf_range(0.7,2.0),_rng.randf_range(-1,1))
			_add(at,c,out*2.3*k,0.55,0.13,0.05,Color(1,0.88,0.5,1),Color(1,0.42,0.1,0.1),1.0,1.0,7.0)
	if burst["water"]:
		for i in range(10):
			var out := Vector3(_rng.randf_range(-0.5,0.5),_rng.randf_range(1.6,3.2),_rng.randf_range(-0.5,0.5))
			_add(at,Vector3(c.x,c.y-0.5,c.z)+out*0.10,out,0.62,0.26*k,0.42*k,Color(0.86,0.95,1.0,0.85),Color(0.72,0.88,0.96,0),0.0,0.0,6.5)

# Reactions to pose this frame: {id, cell, role, phase, blast, push}.
func hits_now() -> Array:
	var now: Array = []
	for hit in _hits:
		if _clock >= float(hit["start"]) and not hit["structure"] and not hit["destroyed"]:
			now.append({"id":hit["id"],"cell":hit["cell"],"role":hit["role"],"blast":hit["blast"],"push":hit["push"],
				"phase":clampf((_clock-float(hit["start"]))/REACT,0.0,1.0)})
	return now

# The defender's answering shot.
func strikes_now() -> Array:
	var now: Array = []
	for strike in _strikes:
		if _clock >= float(strike["start"]):
			now.append({"id":strike["id"],"cell":strike["cell"],"role":strike["role"],"heading":strike["heading"],
				"phase":clampf((_clock-float(strike["start"]))/STRIKE,0.0,1.0)})
	return now

# Floating results for the 2D layer: age 0..1 once the hit has landed.
func numbers_now() -> Array:
	var now: Array = []
	for number in _numbers:
		if _clock >= float(number["start"]):
			now.append({"world":number["world"],"text":number["text"],"damage":number["damage"],
				"destroyed":number["destroyed"],"structure":number["structure"],"age":clampf((_clock-float(number["start"]))/NUMBER,0.0,1.0)})
	return now

# The state already holds the final hit points; the bar waits for the impact
# and then goes down. Returns [shown, before].
func health(id: String, hp: int) -> Array:
	if not _drains.has(id):
		return [float(hp),float(hp)]
	var drain: Dictionary = _drains[id]
	var before: float = float(hp + int(drain["damage"]))
	var t: float = (_clock - float(drain["start"])) / DRAIN
	if t <= 0.0:
		return [before,before]
	return [lerpf(before,float(hp),clampf(t*1.6,0.0,1.0)),lerpf(before,float(hp),clampf(t-0.8,0.0,1.0))]

# Units whose public health is low: {id, model, hp, max, role}.
func set_wounded(units: Array) -> void:
	_wounded = units

# Right before a scene is freed: units defeated by a public exchange and
# without a wreck of their own leave it, to be seen falling.
func adopt_casualties(scene: Node3D, board: Control, viewer: int) -> void:
	if not is_instance_valid(scene) or not is_instance_valid(board):
		return
	for effect in board.combat_effects:
		if effect.get("viewer") != viewer or bool(effect.get("structure",false)):
			continue
		if bool(effect.get("destroyed",false)):
			_adopt(scene,str(effect.get("target_id","")),effect["target"],str(effect.get("defender_role","")))
		if bool(effect.get("counter_destroyed",false)) or bool(effect.get("consumed",false)):
			_adopt(scene,str(effect.get("actor_id","")),effect["origin"],str(effect.get("attacker_role","")))

func _adopt(scene: Node3D, id: String, cell: Vector2i, role: String) -> void:
	if id.is_empty() or role in OWN_WRECK or _wrecks.has(id):
		return
	var model := scene.get_node_or_null(NodePath("Unidad3D_"+id)) as Node3D
	if model == null or model.get_meta("cell",Vector2i(-9999,-9999)) != cell:
		return
	# Both parents share the same transform (see Battle3DMapView._apply_relief).
	var place: Transform3D = model.transform
	scene.remove_child(model)
	model.name = "Restos_"+id
	add_child(model)
	model.transform = place
	# The hit that belongs to it may have been read already or come next.
	var start: float = _clock + 1.2
	for hit in _hits:
		if hit["id"] == id:
			start = float(hit["start"])
	_wrecks[id] = {"model":model,"rest":place,"role":role,"start":start,"burnt":false}

static func _blacken(node: Node) -> void:
	if node is Sprite3D:
		# The round shadow under an aircraft goes with it.
		(node as Sprite3D).hide()
	elif node is GeometryInstance3D:
		(node as GeometryInstance3D).material_override = burnt_material()
	for child in node.get_children():
		_blacken(child)

func _step_wrecks() -> void:
	for id in _wrecks.keys():
		var wreck: Dictionary = _wrecks[id]
		var model: Node3D = wreck["model"]
		var t: float = _clock - float(wreck["start"])
		if not is_instance_valid(model) or t > WRECK or (wreck.has("dive_to") and t >= 0.0):
			if is_instance_valid(model):
				model.queue_free()
			_wrecks.erase(id)
			continue
		var rest: Transform3D = wreck["rest"]
		model.transform = rest
		if wreck.has("dive_to"):
			var span: float = maxf(0.05,float(wreck["start"])-float(wreck["from_clock"]))
			var p: float = clampf(1.0+t/span,0.0,1.0)
			model.position = rest.origin.lerp(wreck["dive_to"],p*p)
			continue
		if t < 0.0:
			continue
		var role: String = wreck["role"]
		var sink: float = smoothstep(1.15,WRECK,t)
		if role in INFANTRY:
			var fall: float = ease(clampf(t/0.38,0.0,1.0),2.0)
			model.rotation_degrees.x = rest.basis.get_euler().x + 82.0*fall
			model.position.y = rest.origin.y + 0.10*fall - 0.45*sink
			continue
		if not wreck["burnt"] and t > 0.10:
			wreck["burnt"] = true
			_blacken(model)
		var tilt: float = clampf(t/0.25,0.0,1.0)
		if _air(role):
			var drop: float = clampf(t/0.75,0.0,1.0)
			model.position.y = lerpf(rest.origin.y,rest.origin.y-2.3,drop*drop) - 0.5*sink
			model.rotation_degrees.y += 200.0*drop
			model.rotation_degrees.z = 24.0*tilt
			if drop >= 1.0 and not wreck.has("crash"):
				wreck["crash"] = true
				_bursts.append({"at":_clock,"world":model.position+Vector3.UP*0.2,"size":1.2,"blast":true,"water":false,"man":false})
		elif _naval(role):
			model.rotation_degrees.z = 16.0*tilt + 12.0*sink
			model.position.y = rest.origin.y - 0.28*tilt - 1.1*sink
		else:
			model.rotation_degrees.z = 7.0*tilt
			model.position.y = rest.origin.y + 0.16*sin(PI*clampf(t/0.24,0.0,1.0)) - 0.9*sink
		if t > 0.40 and t < 1.3 and _rng.randf() < 0.45:
			_add(_clock,model.position+Vector3(_rng.randf_range(-0.2,0.2),0.45,_rng.randf_range(-0.2,0.2)),
				Vector3(0,0.9,0),0.8,0.28,0.75,Color(0.30,0.28,0.27,0.75),Color(0.52,0.50,0.49,0),0.0)

func _write(i: int, p: Vector3, size: float, c: Color, spin: float, glow: float, kind: float) -> void:
	var o: int = i * STRIDE
	_buffer[o] = size
	_buffer[o+1] = 0.0
	_buffer[o+2] = 0.0
	_buffer[o+3] = p.x
	_buffer[o+4] = 0.0
	_buffer[o+5] = size
	_buffer[o+6] = 0.0
	_buffer[o+7] = p.y
	_buffer[o+8] = 0.0
	_buffer[o+9] = 0.0
	_buffer[o+10] = size
	_buffer[o+11] = p.z
	_buffer[o+12] = c.r
	_buffer[o+13] = c.g
	_buffer[o+14] = c.b
	_buffer[o+15] = c.a
	_buffer[o+16] = spin
	_buffer[o+17] = glow
	_buffer[o+18] = kind
	_buffer[o+19] = 0.0

func _step_particles(dt: float, saver: bool) -> void:
	for i in range(_bursts.size()-1,-1,-1):
		if _clock >= float(_bursts[i]["at"]):
			_explode(_bursts[i])
			_bursts.remove_at(i)
	var used := 0
	for i in range(_particles.size()-1,-1,-1):
		var q: Dictionary = _particles[i]
		var age: float = _clock - float(q["born"])
		if age < 0.0:
			continue
		var t: float = age / float(q["life"])
		if t >= 1.0:
			_particles.remove_at(i)
			continue
		var v: Vector3 = q["v"]
		v.y -= float(q["g"]) * dt
		if q["drag"] > 0.0:
			v *= maxf(0.0,1.0-float(q["drag"])*dt)
		q["v"] = v
		q["p"] += v * dt
		if used < MAX_PARTICLES:
			_write(used,q["p"],lerpf(q["s0"],q["s1"],sqrt(t)),(q["c0"] as Color).lerp(q["c1"],t),q["spin"],q["glow"],q["kind"])
			used += 1
	used = _smoke(used,saver)
	if used == 0 and _mesh.visible_instance_count == 1 and _buffer[15] == 0.0:
		return
	if used == 0:
		_write(0,Vector3.ZERO,0.001,Color(0,0,0,0),0.0,0.0,0.0)
	_mesh.buffer = _buffer
	_mesh.visible_instance_count = maxi(1,used)

# Persistent, readable damage: smoke from half health, fire from a quarter.
func _smoke(used: int, saver: bool) -> int:
	for unit in _wounded:
		var model: Node3D = unit["model"] if is_instance_valid(unit["model"]) else null
		if model == null or not model.is_inside_tree() or not model.is_visible_in_tree():
			continue
		var shown: float = health(unit["id"],unit["hp"])[0]
		var ratio: float = shown / float(maxi(1,unit["max"]))
		if ratio > 0.5:
			continue
		var fire: bool = ratio <= 0.25
		var base: Vector3 = model.position + Vector3(0.05,1.0,0.05)
		var seed: float = float(absi(hash(unit["id"])) % 100) * 0.01
		var puffs: int = 2 if saver else (5 if fire else 4)
		for i in range(puffs):
			if used >= MAX_PARTICLES:
				return used
			var ph: float = fposmod(_clock*0.42 + seed + float(i)/float(puffs),1.0)
			var dark: float = 0.27 if fire else 0.52
			_write(used,base+Vector3(0.30*ph+0.06*sin(ph*9.0+seed*6.0),1.5*ph,0.10*ph),lerpf(0.32,0.95,ph),
				Color(dark,dark,dark,(0.70 if fire else 0.50)*sin(PI*minf(1.0,ph*1.15+0.08))),seed*6.0+float(i)*1.7+ph,0.0,0.0)
			used += 1
		if fire:
			for i in range(3):
				if used >= MAX_PARTICLES:
					return used
				var ph: float = fposmod(_clock*1.5 + seed + float(i)/3.0,1.0)
				_write(used,base+Vector3(0.10*sin(float(i)*2.4+seed*5.0),-0.10+0.55*ph,0.10*cos(float(i)*2.4)),lerpf(0.55,0.18,ph),
					Color(1.0,lerpf(0.78,0.30,ph),0.16,0.95*(1.0-ph*ph)),float(i)+_clock*2.0,0.85,0.0)
				used += 1
	return used
