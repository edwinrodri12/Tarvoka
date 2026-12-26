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
const UnitBody = preload("res://scripts/ui/UnitBody3D.gd")

const REACT := 0.45
const STRIKE_LEAD := 0.30
const STRIKE := 0.55
const NUMBER := 1.35
const DRAIN := 0.40
const WRECK := 1.7
static var INFANTRY: Array = Roles.INFANTRY
# These bring their own wreck (see TouchBoard.claim_native_wreck).
const OWN_WRECK := ["corvette","landing_ship","patrol","fighter","bomber","missile_boat",
	"submarine","usv","ucav","frigate","transport_heli","loitering"]
const MISSILES := ["sam","mobile_aa","missile_boat","attack_heli","fighter","ucav","frigate","destroyer","piercer"]
const MAX_PARTICLES := 224
const STRIDE := 20

# A story board has no drivers of its own for those: everybody fires and falls
# here. There a whole round is told step by step, so who falls stays in the
# scene until its moment comes. The same goes in a skirmish for the turn of the
# rival when it is told once it is over.
var every_role := false
var _departures: Array[Dictionary] = []
var _leaves := 0.0 # When the shot that is being read is fired.
var _clock := 0.0
var _board_id := 0
var _last_serial := 0
var _last_mend := 0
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
	_departures.clear()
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
	return not (_hits.is_empty() and _strikes.is_empty() and _numbers.is_empty() and _wrecks.is_empty() and _bursts.is_empty() and _particles.is_empty() and _departures.is_empty())

# A shot has still to land, or what it did to be read.
func telling() -> bool:
	return not (_hits.is_empty() and _strikes.is_empty() and _numbers.is_empty() and _wrecks.is_empty() and _departures.is_empty())

# Nobody else shows this one. No driver plays a turn that is told, nor what a
# leader or an empty tank does to somebody.
func _alone(effect: Dictionary) -> bool:
	return every_role or effect.get("told",false) or effect.has("power")

static func _domain(role: String) -> String:
	return Domains.domain(Roles.PROFILES.get(role,{}) if Roles.PROFILES.has(role) else Roles.Arsenal.profile(role))

static func _air(role: String) -> bool:
	return _domain(role) == Domains.AIR

static func _naval(role: String) -> bool:
	return _domain(role) == Domains.NAVAL

# Where a unit of this role stands, with or without a model on the tile.
static func anchor(cells: Dictionary, cell: Vector2i, role: String) -> Vector3:
	var lift: float = 2.55 if _air(role) else (0.75 if role in INFANTRY else 0.95)
	return Terrain.spot(cells,cell,role) + Vector3.UP * lift

# Called every frame before the units are posed.
func advance(delta: float, board: Control, viewer: int, scene: Node3D, cells: Dictionary) -> void:
	if not is_instance_valid(board):
		return
	if _board_id != board.get_instance_id():
		var hurt: Array = _wounded # Already those of the new scene.
		reset()
		_wounded = hurt
		_board_id = board.get_instance_id()
	_ingest(board,viewer,scene,cells)
	_clock += clampf(delta,0.0,Timing.MAX_STEP)
	for list in [_hits,_strikes,_numbers]:
		for i in range(list.size()-1,-1,-1):
			if _clock >= float(list[i]["end"]):
				list.remove_at(i)
	for id in _drains.keys():
		var drains: Array = _drains[id]
		for i in range(drains.size()-1,-1,-1):
			if _clock >= float(drains[i]["start"]) + DRAIN * 2.0:
				drains.remove_at(i)
		if drains.is_empty():
			_drains.erase(id)
	for i in range(_departures.size()-1,-1,-1):
		if _clock >= float(_departures[i]["at"]):
			_depart(scene,_departures[i])
			_departures.remove_at(i)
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
		_leaves = _clock + maxf(0.0,-float(effect.get("elapsed",0.0)))
		var impact: float = _leaves + Timing.impact_at(attacker if seen_from else "")
		var blast: bool = Sfx.public_impact_cue(effect).begins_with("explosion")
		var alone: bool = _alone(effect)
		if seen_from and not bool(effect.get("consumed",false)):
			_shot(anchor(cells,origin,attacker),anchor(cells,target,defender),impact,blast,attacker,alone)
		var power: String = str(effect.get("power",""))
		if not power.is_empty() and blast:
			_from_the_sky(anchor(cells,target,defender),impact,power == "orden_onix")
		_receive({"id":str(effect.get("target_id","")),"cell":target,"role":defender,"from":origin,
			"damage":int(effect.get("damage",0)),"destroyed":bool(effect.get("destroyed",false)),
			"blast":blast,"structure":structure,"spark":not power.is_empty() and not blast,"note":effect.get("note",""),"alone":alone},impact,cells)
		if bool(effect.get("consumed",false)) and seen_from:
			# A kamikaze drone flies into its target instead of vanishing.
			var diver: String = str(effect.get("actor_id",""))
			var dive := {"dive_to":anchor(cells,target,defender),"start":impact,"from_clock":_leaves}
			if _wrecks.has(diver):
				_wrecks[diver].merge(dive,true)
			elif alone:
				dive.merge({"id":diver,"cell":origin,"role":attacker,"at":_leaves,"shot":_leaves})
				_departures.append(dive)
		var counter: int = int(effect.get("counter_damage",0))
		if seen_from and counter > 0:
			var back: float = impact + Timing.COUNTER_AFTER
			var counter_blast: bool = Sfx.public_impact_cue({"origin":target,"attacker_role":defender,"defender_role":attacker}).begins_with("explosion")
			_strikes.append({"shot":_leaves,"id":str(effect.get("target_id","")),"cell":target,"role":defender,
				"heading":origin-target,"start":back-STRIKE_LEAD,"end":back-STRIKE_LEAD+STRIKE,"told":alone})
			_shot(anchor(cells,target,defender),anchor(cells,origin,attacker),back,counter_blast,defender,alone)
			_receive({"id":str(effect.get("actor_id","")),"cell":origin,"role":attacker,"from":target,
				"damage":counter,"destroyed":bool(effect.get("counter_destroyed",false)),
				"blast":counter_blast,"structure":false,"alone":alone},back,cells)
	var mends: Variant = board.get("mend_effects")
	for cue in mends if mends is Array else []:
		if int(cue["serial"]) <= _last_mend:
			continue
		_last_mend = cue["serial"]
		if cue["viewer"] == viewer and cells.has(cue["cell"]):
			_leaves = _clock + maxf(0.0,-float(cue["elapsed"]))
			_mend(cue,anchor(cells,cue["cell"],cue["role"]))

# A leader mends somebody: the bar goes up, and by how much.
func _mend(cue: Dictionary, center: Vector3) -> void:
	_numbers.append({"world":center+Vector3.UP*(0.55 if _air(cue["role"]) else 0.95),"text":"+%d" % cue["amount"],"damage":0,
		"mend":true,"destroyed":false,"structure":false,"start":_leaves,"end":_leaves+NUMBER,"shot":_leaves})
	if not _drains.has(cue["id"]):
		_drains[cue["id"]] = []
	_drains[cue["id"]].append({"damage":-int(cue["amount"]),"start":_leaves,"shot":_leaves})
	for i in range(7):
		var side: float = float(i)*TAU/7.0
		_particles.append({"shot":_leaves,"p":center+Vector3(cos(side)*0.45,-0.45+0.12*float(i%3),sin(side)*0.45),"v":Vector3(0.0,1.15,0.0),
			"born":_leaves+0.05*float(i%4),"life":0.75,"s0":0.24,"s1":0.10,"c0":Color(0.55,1.0,0.66,0.95),"c1":Color(0.22,0.85,0.45,0.0),
			"glow":1.0,"kind":1.0,"g":0.0,"spin":0.0,"drag":0.8})

# Fire that rains on somebody, or one heavy blow from above.
func _from_the_sky(to: Vector3, impact: float, heavy: bool) -> void:
	for i in range(1 if heavy else 3):
		var from: Vector3 = to+(Vector3(-4.6,7.5,-2.4) if heavy else Vector3(-1.5+0.55*float(i),8.0,-1.2-0.5*float(i)))
		var land: float = impact-(0.0 if heavy else 0.09*float(2-i))
		var spot: Vector3 = to if heavy or i == 2 else to+Vector3(0.38 if i == 0 else -0.38,-0.2,0.26 if i == 0 else -0.22)
		_trail(from,spot,land-0.28,0.28,0.0,0.40 if heavy else 0.26,12 if heavy else 8)
		_streak(from,spot,land,0.28,0.60 if heavy else 0.40)
		if i < 2 and not heavy:
			_flash(spot,land,1.0)

func _receive(hit: Dictionary, at: float, cells: Dictionary) -> void:
	var center: Vector3 = anchor(cells,hit["cell"],hit["role"])
	var damage: int = hit["damage"]
	var friendly_text: String = "-%d" % damage if damage > 0 else "SIN DAÑO"
	_numbers.append({"world":center+Vector3.UP*(0.55 if _air(hit["role"]) else 0.95),"text":friendly_text,"damage":damage,
		"destroyed":hit["destroyed"],"structure":hit["structure"],"note":hit.get("note",""),"start":at,"end":at+NUMBER,"shot":_leaves})
	if damage <= 0 and not hit["destroyed"]:
		return
	hit["shot"] = _leaves
	hit["start"] = at
	hit["end"] = at + REACT
	hit["push"] = Vector3(hit["cell"].x-hit["from"].x,0,hit["cell"].y-hit["from"].y).normalized() if hit["from"].x >= 0 else Vector3.ZERO
	_hits.append(hit)
	if not hit["structure"] and not hit["id"].is_empty():
		if not _drains.has(hit["id"]):
			_drains[hit["id"]] = []
		_drains[hit["id"]].append({"damage":damage,"start":at,"shot":_leaves})
	var size: float = 1.0 if hit["role"] in INFANTRY else 1.55
	if hit["destroyed"]:
		size *= 1.5
		if _wrecks.has(hit["id"]):
			_wrecks[hit["id"]]["start"] = at
		elif hit["alone"] and not hit["structure"]:
			_departures.append({"id":hit["id"],"cell":hit["cell"],"role":hit["role"],"at":at,"start":at,"shot":_leaves})
	_bursts.append({"shot":_leaves,"at":at,"world":center,"size":size,"blast":hit["blast"] or hit["destroyed"],
		"water":_naval(hit["role"]) and not hit.get("spark",false),"man":hit["role"] in INFANTRY and not hit["blast"],"spark":hit.get("spark",false)})
	if hit["destroyed"] and hit["role"] not in INFANTRY:
		_bursts.append({"shot":_leaves,"at":at+0.20,"world":center+Vector3(0.18,0.12,-0.1),"size":1.35,"blast":true,"water":false,"man":false})

# A short glowing streak that lands exactly when the hit happens.
# Launchers, ships and aircraft with their own missiles already show theirs.
func _shot(from: Vector3, to: Vector3, impact: float, heavy: bool, role: String, alone: bool) -> void:
	if not alone and (role in OWN_WRECK or role in ["mlrs","mobile_aa"]):
		return
	if role == "submarine":
		_torpedo(from,to,impact)
		return
	if role in ["mlrs","bomber"]:
		_salvo(from,to,impact,role == "bomber")
		return
	# Howitzers lob their shell; everything else fires straight.
	var lob: bool = role in ["artillery","spg"]
	var flight: float = 0.26 if lob else 0.17
	if role in MISSILES:
		_trail(from,to,impact-flight,flight,0.0,0.30,clampi(roundi(from.distance_to(to)*2.4),6,16))
	if alone:
		_flash(from+(to-from).normalized()*0.55,impact-flight,0.75 if heavy else 0.5)
	_streak(from,to,impact,flight,0.34 if heavy else 0.22,1.6 if lob else 0.0)

# Something that glows on its way to where it lands, over a hill or straight.
func _streak(from: Vector3, to: Vector3, impact: float, flight: float, size: float, height: float = 0.0) -> void:
	for i in range(6):
		var lag: float = float(i) * 0.012
		_particles.append({"shot":_leaves,"p":from,"v":(to-from)/flight+Vector3.UP*4.0*height/flight,"born":impact-flight+lag,"life":flight-lag,
			"s0":size*(1.0-float(i)*0.11),"s1":0.16,"c0":Color(1.0,0.86,0.45,0.95-float(i)*0.12),
			"c1":Color(1.0,0.62,0.22,0.6),"glow":1.0,"kind":1.0,"g":8.0*height/(flight*flight),"spin":0.0,"drag":0.0})

# What the drivers of the skirmish show leaving a barrel or a launcher.
func _flash(at: Vector3, when: float, size: float) -> void:
	_particles.append({"shot":_leaves,"p":at,"v":Vector3.ZERO,"born":when,"life":0.11,"s0":size,"s1":size*0.4,
		"c0":Color(1.0,0.95,0.74,1.0),"c1":Color(1.0,0.62,0.22,0.0),"glow":1.0,"kind":1.0,"g":0.0,"spin":0.0,"drag":0.0})

# The smoke that a missile leaves hanging along its way.
func _trail(from: Vector3, to: Vector3, launch: float, flight: float, height: float, width: float, puffs: int) -> void:
	for i in range(puffs):
		var way: float = (float(i)+_rng.randf_range(0.1,0.9))/float(puffs)
		_particles.append({"shot":_leaves,"p":from.lerp(to,way)+Vector3.UP*(4.0*height*way*(1.0-way)+_rng.randf_range(-0.07,0.07)),"v":Vector3(0.0,0.18,0.0),
			"born":launch+flight*way,"life":0.70,"s0":width*0.7,"s1":width*2.0,"c0":Color(0.97,0.96,0.94,0.85),
			"c1":Color(0.60,0.60,0.63,0.0),"glow":0.0,"kind":0.0,"g":0.0,"spin":way*9.0,"drag":0.0})

# One after another: rockets that climb over the field, or bombs let go above
# the target. The last of them is the one that counts.
func _salvo(from: Vector3, to: Vector3, impact: float, bombs: bool) -> void:
	var flight: float = 0.34 if bombs else 0.26
	var height: float = 0.0 if bombs else 1.9
	var across: Vector3 = (to-from).cross(Vector3.UP).normalized()
	if bombs:
		from.y -= 0.3
	for i in range(4):
		var land: float = impact-float(3-i)*(0.07 if bombs else 0.04)
		var spot: Vector3 = to
		if i < 3:
			spot += across*(0.36 if i%2 == 0 else -0.36)+(to-from).normalized()*(float(i)-1.5)*0.2
		var speed: Vector3 = (spot-from)/flight
		if bombs:
			_particles.append({"shot":_leaves,"p":from,"v":Vector3(speed.x,0.0,speed.z),"born":land-flight,"life":flight,"s0":0.24,"s1":0.20,
				"c0":Color(0.16,0.17,0.19,1.0),"c1":Color(0.16,0.17,0.19,1.0),"glow":0.0,"kind":0.0,"g":2.0*(from.y-spot.y)/(flight*flight),"spin":0.0,"drag":0.0})
		else:
			_flash(from+Vector3.UP*0.25,land-flight,0.8)
			_trail(from,spot,land-flight,flight,height,0.34,15)
			for k in range(3):
				var lag: float = float(k)*0.012
				_particles.append({"shot":_leaves,"p":from,"v":speed+Vector3.UP*4.0*height/flight,"born":land-flight+lag,"life":flight-lag,
					"s0":0.36*(1.0-float(k)*0.2),"s1":0.22,"c0":Color(1.0,0.86,0.45,0.95),"c1":Color(1.0,0.62,0.22,0.7),
					"glow":1.0,"kind":1.0,"g":8.0*height/(flight*flight),"spin":0.0,"drag":0.0})
		if i < 3:
			_flash(spot,land,1.0)
			for k in range(3):
				_particles.append({"shot":_leaves,"p":spot,"v":Vector3(0.0,0.5+0.3*float(k),0.0),"born":land+0.02*float(k),"life":0.40,"s0":0.34,"s1":0.72,
					"c0":Color(1.0,0.70,0.26,0.9),"c1":Color(0.45,0.36,0.32,0.0),"glow":0.7-0.3*float(k),"kind":0.0,"g":0.0,"spin":float(i+k)*1.3,"drag":0.0})

# A white wake that runs over the water to the hull.
func _torpedo(from: Vector3, to: Vector3, impact: float) -> void:
	from.y -= 0.86
	to.y -= 0.86
	for i in range(12):
		var way: float = float(i)/11.0
		_particles.append({"shot":_leaves,"p":from.lerp(to,way),"v":Vector3.ZERO,"born":impact-0.32*(1.0-way),"life":0.55,
			"s0":0.20,"s1":0.46,"c0":Color(0.93,0.98,1.0,0.85),"c1":Color(0.80,0.92,0.98,0.0),"glow":0.0,"kind":0.0,"g":0.0,"spin":way*5.0,"drag":0.0})

func _add(born: float, p: Vector3, v: Vector3, life: float, s0: float, s1: float, c0: Color, c1: Color,
		glow: float, kind: float = 0.0, g: float = 0.0, drag: float = 0.0) -> void:
	_particles.append({"p":p,"v":v,"born":born,"life":life,"s0":s0,"s1":s1,"c0":c0,"c1":c1,
		"glow":glow,"kind":kind,"g":g,"spin":_rng.randf()*TAU,"drag":drag})

func _explode(burst: Dictionary) -> void:
	var at: float = burst["at"]
	var c: Vector3 = burst["world"]
	var k: float = burst["size"]
	if burst.get("spark",false):
		# Silenced: its electronics burn out.
		_add(at,Vector3(c.x,c.y-0.45,c.z),Vector3.ZERO,0.45,0.5*k,2.2*k,Color(0.78,0.50,1.0,0.85),Color(0.45,0.20,1.0,0),1.0,2.0)
		for i in range(12):
			_add(at+_rng.randf_range(0.0,0.42),c+Vector3(_rng.randf_range(-0.4,0.4),_rng.randf_range(-0.35,0.5),_rng.randf_range(-0.4,0.4))*k,
				Vector3.ZERO,0.13,0.42,0.10,Color(0.90,0.78,1.0,1),Color(0.55,0.25,1.0,0),1.0,1.0)
	elif not burst["blast"]:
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

# Reactions to pose this frame: {id, cell, role, phase, blast, push, alone}.
func hits_now() -> Array:
	var now: Array = []
	for hit in _hits:
		if _clock >= float(hit["start"]) and not hit["structure"] and not hit["destroyed"]:
			now.append({"id":hit["id"],"cell":hit["cell"],"role":hit["role"],"blast":hit["blast"],"push":hit["push"],"alone":hit["alone"],
				"phase":clampf((_clock-float(hit["start"]))/REACT,0.0,1.0)})
	return now

# The defender's answering shot, and "of" what it is a moment.
func strikes_now() -> Array:
	var now: Array = []
	for strike in _strikes:
		if _clock >= float(strike["start"]):
			now.append({"id":strike["id"],"cell":strike["cell"],"role":strike["role"],"heading":strike["heading"],"of":strike,
				"phase":clampf((_clock-float(strike["start"]))/STRIKE,0.0,1.0)})
	return now

# Floating results for the 2D layer: age 0..1 once the hit has landed.
func numbers_now() -> Array:
	var now: Array = []
	for number in _numbers:
		if _clock >= float(number["start"]):
			now.append({"world":number["world"],"text":number["text"],"damage":number["damage"],"mend":number.get("mend",false),"note":number.get("note",""),
				"destroyed":number["destroyed"],"structure":number["structure"],"age":clampf((_clock-float(number["start"]))/NUMBER,0.0,1.0)})
	return now

# The state already holds the final hit points; the bar waits for the impact
# and then goes down. Returns [shown, before].
func health(id: String, hp: int) -> Array:
	var shown: float = hp
	var before: float = hp
	for drain in _drains.get(id,[]):
		var t: float = (_clock - float(drain["start"])) / DRAIN
		shown += float(drain["damage"]) * (1.0 - clampf(t*1.6,0.0,1.0))
		before += float(drain["damage"]) * (1.0 - clampf(t-0.8,0.0,1.0))
	return [shown,before]

# Units whose public health is low: {id, model, hp, max, role}.
func set_wounded(units: Array) -> void:
	_wounded = units

# Right before a scene is freed: units defeated by a public exchange and
# without a wreck of their own leave it, to be seen falling. In a turn that is
# told their moment has not come yet: see "falls".
func adopt_casualties(scene: Node3D, board: Control, viewer: int) -> void:
	if not is_instance_valid(scene) or not is_instance_valid(board):
		return
	for effect in board.combat_effects:
		if effect.get("viewer") != viewer or bool(effect.get("structure",false)) or effect.get("told",false):
			continue
		if bool(effect.get("destroyed",false)):
			_adopt(scene,str(effect.get("target_id","")),effect["target"],str(effect.get("defender_role","")),_alone(effect))
		if bool(effect.get("counter_destroyed",false)) or bool(effect.get("consumed",false)):
			_adopt(scene,str(effect.get("actor_id","")),effect["origin"],str(effect.get("attacker_role","")),_alone(effect))

# Who is lost in what is still to be told, and on which tile: whoever builds
# the next scene has to put them there, and they leave it by themselves.
func falls(board: Control, viewer: int) -> Dictionary:
	var tiles := {}
	for one in _departures:
		tiles[one["id"]] = one["cell"]
	for effect in board.combat_effects:
		if int(effect.get("serial",0)) <= _last_serial or effect.get("viewer",viewer) != viewer or bool(effect.get("structure",false)):
			continue
		if not every_role and not effect.get("told",false):
			continue
		if bool(effect["destroyed"]):
			tiles[effect["target_id"]] = effect["target"]
		if bool(effect.get("counter_destroyed",false)) or bool(effect.get("consumed",false)):
			tiles[effect["actor_id"]] = effect["origin"]
	return tiles

# Whether somebody who falls is still to be seen doing it.
func awaits(id: String) -> bool:
	return _departures.any(func(one: Dictionary) -> bool: return one["id"] == id)

func _depart(scene: Node3D, one: Dictionary) -> void:
	if not is_instance_valid(scene):
		return
	_adopt(scene,one["id"],one["cell"],one["role"],true)
	if _wrecks.has(one["id"]):
		for key in ["start","dive_to","from_clock"]:
			if one.has(key):
				_wrecks[one["id"]][key] = one[key]

# Another order was given before the last one had been told to the end, and
# its scene is about to be freed. What was already fired lands, over the new
# scene; the rest is not waited for. The board, whose clock moves first, may be
# one step ahead of this one.
func settle(scene: Node3D) -> void:
	var told_lists: Array = [_hits,_strikes,_numbers,_bursts,_particles,_departures]
	told_lists.append_array(_drains.values())
	for list: Array in told_lists:
		for i in range(list.size()-1,-1,-1):
			if float(list[i].get("shot",0.0)) > _clock+Timing.MAX_STEP:
				list.remove_at(i)
	for one in _departures:
		_depart(scene,one)
	_departures.clear()

func _adopt(scene: Node3D, id: String, cell: Vector2i, role: String, alone: bool) -> void:
	if id.is_empty() or (role in OWN_WRECK and not alone) or _wrecks.has(id):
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
	elif node is UnitBody:
		(node as UnitBody).burn(burnt_material())
		return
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
