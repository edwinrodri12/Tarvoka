extends RefCounted

# Workbench of the ready-made unit models (scripts/ui/UnitArtShelf.gd). It
# builds each unit with the very same factories as the game, plays everything
# its code can do to see which pieces move, and joins all that is drawn into one
# mesh: colour and finish go in the vertices, each moving part has a number.
# Triangles that nobody can see from outside are left out, and lighter versions
# are made for when the unit is small on the screen.
#
# What cannot be joined stays as it was: pieces hidden at rest (flashes, smoke,
# damage), glass, and pictures that are different in each nation.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Shelf = preload("res://scripts/ui/UnitArtShelf.gd")
const Body = preload("res://scripts/ui/UnitBody3D.gd")
const Wear = preload("res://scripts/ui/TankWearV25.gd")
const TankDamage = preload("res://scripts/ui/TankDamage3D.gd")
const Sweep = preload("res://tools/unit_art_sweep.gd")
const SHADER := preload("res://assets/shaders/finished_unit.gdshader")
const NATIONS := 8
const MAX_FINISHES := 128
const MAX_PAINTS := 64
const MAX_PARTS := 96
# Of the pieces that are drawn several times, how many copies may move one by one.
const MAX_COPIES := 64
# In world units: a pixel of the closest camera, and how far from the real
# surface the finest version may be.
const CLOSEST := 0.0065
const FINEST := 0.0005
# How far each lighter version may be. It is used once a pixel shows CAUTION
# times that. (With an orthographic camera the engine takes a version when a
# pixel shows twice its key, with the others as soon as it shows its key.)
const LEVELS := [0.006,0.012,0.020,0.040]
const CAUTION := 2.0
const CAMERA := 2.0
# The shape that throws the shadow, less than a point of the map of shadows.
const SHADE := 0.006
# How many degrees the light may turn in each version where it covers a lot; in
# a triangle of a few pixels it matters less.
const TURNS := [5.0,8.0,12.0,18.0,30.0]
# How much nearer the shader draws what a lighter version has sunk into what is
# under it: in world units in the finest version and in pixels in the others.
# The same as in assets/shaders/finished_unit.gdshader.
const LIFT := 0.001
const LIFT_PIXELS := 0.6
const MAX_LAYERS := 3
# Largest side of a picture inside the mesh.
const SIDE := 128
# These stand on their wheels or tracks whatever happens: nobody sees their
# belly. Nor what is under a camp.
const UPRIGHT := ["tank","bulwark","apc","ifv","mlrs","artillery","spg","sam","mobile_aa","ew_mobile","logistics_mobile"]
const KINDS := ["idle","move","run","attack","attack_air","attack_ground","attack_naval","hit","hit_bullet",
	"hit_explosion","hit_explosive","impact","damage","damaged","resupply",
	"hover","land","load","unload","scan","deploy","recover","dive","surface"]
const ENDS := ["sink","destroy","wreck"]
const TIMES := [0.0,0.04,0.08,0.14,0.2,0.3,0.4,0.5,0.6,0.7,0.8,0.9,1.0]
# For whoever is in a hurry: the tests.
const QUICK := [0.3,1.0]
const WAYS := [Vector2i(0,-1),Vector2i(1,0),Vector2i(-1,2)]
# Properties of a finish that the joined mesh reproduces, or that change nothing
# on a solid piece.
const KNOWN := ["albedo_color","albedo_texture","metallic","metallic_specular","metallic_texture","metallic_texture_channel",
	"roughness","roughness_texture","roughness_texture_channel","normal_enabled","normal_scale","normal_texture",
	"emission_enabled","emission","emission_energy_multiplier","uv1_scale","uv1_offset","uv1_triplanar","uv1_triplanar_sharpness",
	"clearcoat_enabled","clearcoat","clearcoat_roughness","cull_mode","vertex_color_use_as_albedo","vertex_color_is_srgb",
	"shading_mode","texture_repeat","resource_name","resource_local_to_scene","resource_path","resource_scene_unique_id","script",
	"disable_receive_shadows","texture_filter"]

var host: Node
var role := ""
var art := ""
var notes := {}
# address -> true
var _moves := {}
var _redrawn := {}
var _swapped := {} # among those, the ones that do more than move their copies
var _lit := {} # hidden at rest, but shown at some moment
var _worn := {} # "address|property" of each finish painted again -> [its group, whether its light changes]
var _dyes := {} # finish of the first nation -> its paint, its light and its numbers
var _paints: Array = []
var _paint_keys := {}
var _finishes: Array = []
var _finish_keys := {}
var _pictures: Array[Image] = []
var _bumps: Array[Image] = []
var _layer_keys := {}
var _picture_marks := {}
var _metal := Color.BLACK

func _init(where: Node, what: String) -> void:
	host = where
	role = what
	art = Terrain.tactical_art_role(what)

# ---- the model, as it stands in the battle ----

func fresh(nation: int) -> Node3D:
	var model: Node3D = Terrain.finished_model(role,nation)
	if model == null:
		return null
	Terrain.condition(model,role,99)
	host.add_child(model)
	if Models.InfantryFamily.supports(art):
		Models.pose_model(art,model,"idle",0.0,Vector2i(0,-1))
	return model

static func every(node: Node, out: Array = []) -> Array:
	out.append(node)
	for child in node.get_children():
		every(child,out)
	return out

# Where a node is, by position: many pieces have no name of their own.
static func address(root: Node, node: Node) -> String:
	var steps := PackedStringArray()
	while node != root:
		steps.append(str(node.get_index()))
		node = node.get_parent()
	steps.reverse()
	return "/".join(steps)

static func at_address(root: Node, where: String) -> Node:
	var node := root
	for step in where.split("/",false):
		node = node.get_child(int(step))
	return node

static func shown(root: Node3D, node: Node) -> bool:
	while node != root:
		if node is Node3D and not node.visible:
			return false
		node = node.get_parent()
	return true

# ---- everything that the battle can do with it ----

func _stage(model: Node3D, stage: int, phase: float = 0.0) -> bool:
	match role:
		"fighter": return Models.set_fighter_damage(model,stage)
		"patrol": return Models.set_patrol_damage(model,stage,phase)
		"corvette": return Terrain.CorvetteArt.set_damage(model,stage,phase)
		"frigate": return Terrain.FrigateArt.set_damage(model,stage)
		"landing_ship": return Terrain.LandingArt.set_damage(model,stage,phase)
		"usv": return Terrain.SurfaceDroneArt.set_damage(model,stage,phase)
		"destroyer": return Models.set_destroyer_damage(model,stage,phase)
	return false

func _acts(model: Node3D, stage: int, kind: String, t: float, way: Vector2i) -> void:
	match role:
		"loitering": Terrain.A03Art.pose(model,kind,t,stage)
		"ucav": Terrain.A04Art.pose(model,kind,t,stage)
		"bomber": Models.A08Art.pose(model,kind,t,stage)
		"missile_boat": Terrain.M02Art.pose(model,kind,t,stage)
		"submarine": Terrain.M06Art.pose(model,kind,t,stage)
		"transport_heli": Models.A06Transport.pose(model,kind,t,stage)
		"corvette": Terrain.CorvetteArt.pose(model,kind,t)
		"landing_ship": Terrain.LandingArt.pose(model,kind,t)
		"usv": Terrain.SurfaceDroneArt.pose(model,kind,t)
		_: Models.pose_model(art,model,kind,t,way)

# Only what has been shot down burns upright.
static func _plume(model: Node3D, t: float) -> void:
	model.set_meta("tarvoka_a08_crash_visual_only",true)
	Models.A08Art.emphasize_tactical_wreck(model,t,t*2.0)
	model.remove_meta("tarvoka_a08_crash_visual_only")

# What the drivers of ships and aircraft call besides their poses.
func _others(model: Node3D, stage: int, t: float) -> Array[Callable]:
	match role:
		"ucav": return [func(): Terrain.A04Art.animate_ambient(model,t)]
		"missile_boat": return [func(): Terrain.M02Art.animate_ambient(model,t)]
		"transport_heli": return [func(): Models.A06Transport.animate_damage(model,t*4.0)]
		"bomber": return [func(): Models.A08Art.ambient(model,t*3.0),func(): Models.A08Art.emphasize_tactical_impact(model,t),
			func(): _plume(model,t)]
		"fighter": return [func(): Models.animate_fighter_damage(model,t*3.0)]
		"patrol": return [func(): Models.animate_patrol_damage(model,t)]
		"corvette": return [func(): Terrain.CorvetteArt.animate_damage(model,t),func(): Terrain.CorvetteArt.pose_impact(model,"explosive",t),
			func(): Terrain.CorvetteArt.pose_impact(model,"bullet",t)]
		"frigate": return [func(): Terrain.FrigateArt.animate(model,t*TAU),func(): Terrain.FrigateArt.animate_motion(model,t*TAU,t < 1.0),
			func(): Terrain.FrigateArt.animate_impact(model,t,true),func(): Terrain.FrigateArt.animate_impact(model,t,false)]
		"landing_ship": return [func(): Terrain.LandingArt.animate_damage(model,t),func(): Terrain.LandingArt.pose_impact(model,"explosive",t,1),
			func(): Terrain.LandingArt.pose_impact(model,"bullet",t,-1)]
		"usv": return [func(): Terrain.SurfaceDroneArt.animate_damage(model,t),func(): Terrain.SurfaceDroneArt.pose_impact(model,t)]
		"destroyer": return [func(): Models.animate_destroyer_damage(model,t)]
	return []

const STAGED := ["fighter","patrol","corvette","frigate","landing_ship","usv","destroyer","loitering","ucav","bomber","missile_boat",
	"submarine","transport_heli"]

# Calls `look` after each of the things that can happen to this unit.
func play(model: Node3D, look: Callable, times: Array = TIMES) -> void:
	if role in Shelf.CAMPS:
		# It is put up, and that is all; each state of repair has its own file.
		for t in times:
			Terrain.CampArt.pose_deploy(model,t)
			look.call(0,"deploy",t)
		return
	for stage in ([0,1,2,3,4] if role in STAGED else [0]):
		_stage(model,stage)
		look.call(stage,"stage",0.0)
		for kind in KINDS+ENDS:
			if kind in ENDS and not role in STAGED:
				continue
			for way in WAYS:
				for t in times:
					_acts(model,stage,kind,t,way)
					look.call(stage,kind,t)
				if role in STAGED:
					break
			if stage < 4 and kind not in ENDS:
				Models.restore_model_pose(art,model)
				look.call(stage,"restore",0.0)
		for t in times:
			for one in _others(model,stage,t):
				one.call()
				look.call(stage,"others",t)
		if stage == 4:
			for t in times:
				_stage(model,4,t)
				look.call(4,"end",t)
	if role == "tank":
		# Not in the battle: this is how the Arsenal shows it damaged.
		TankDamage.apply_stage(model,2)
		look.call(0,"arsenal",0.0)

func _snapshot(model: Node3D) -> Dictionary:
	var out := {}
	for node in every(model):
		if not node is Node3D or node == model:
			continue
		var skin := []
		if node is GeometryInstance3D:
			skin.append(node.material_override)
		if node is MeshInstance3D:
			skin.append(node.mesh)
			for s in node.get_surface_override_material_count():
				skin.append(node.get_surface_override_material(s))
		elif node is MultiMeshInstance3D and node.multimesh != null:
			skin.append_array([node.multimesh,node.multimesh.visible_instance_count,hash(node.multimesh.buffer)])
		out[address(model,node)] = [node.transform,node.visible,skin]
	return out

# Where the finish of a surface is written.
static func slot(node: Node, s: int) -> String:
	if node.material_override != null:
		return "material_override"
	return "surface_material_override/%d" % s if node is MeshInstance3D and node.get_surface_override_material(s) != null else "mesh"

func _watch(times: Array = TIMES) -> void:
	var model := fresh(0)
	var rest := _snapshot(model)
	# Each finish, where it is used, how it was last time and when it changed.
	var coats := {}
	for node in every(model):
		var mesh: Mesh = node.mesh if node is MeshInstance3D else (node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh != null else null)
		if mesh != null:
			for s in mesh.get_surface_count():
				var coat: Material = node.get_active_material(s) if node is MeshInstance3D else (node.material_override if node.material_override != null else mesh.surface_get_material(s))
				if coat is StandardMaterial3D:
					coats.get_or_add(coat,[{},[],PackedInt32Array(),false])[0][address(model,node)+"|"+slot(node,s)] = true
	for coat in coats:
		coats[coat][1] = DYED.map(func(property): return coat.get(property))
	var turn := [0]
	play(model,func(_stage_now,_kind,_t):
		turn[0] += 1
		for coat in coats:
			var row: Array = coats[coat]
			for k in DYED.size():
				if coat.get(DYED[k]) != row[1][k]:
					row[1][k] = coat.get(DYED[k])
					row[3] = row[3] or DYED[k].begins_with("emission")
					if row[2].is_empty() or row[2][-1] != turn[0]:
						row[2].append(turn[0])
		var now := _snapshot(model)
		for where in rest:
			if not now.has(where):
				continue
			if _apart(now[where][0],rest[where][0]) or now[where][1] != rest[where][1]:
				_moves[where] = true
			if now[where][1] and not rest[where][1]:
				_lit[where] = true
			if now[where][2] != rest[where][2]:
				_redrawn[where] = true
				if now[where][2].slice(0,-1) != rest[where][2].slice(0,-1):
					_swapped[where] = true
		,times)
	var groups := {}
	for coat in coats:
		var when: PackedInt32Array = coats[coat][2]
		if not when.is_empty():
			for where in coats[coat][0]:
				if where.ends_with("|mesh"):
					push_error("%s: el código pinta el acabado de una malla compartida (%s)" % [role,where])
				_worn[where] = [groups.get_or_add(when,groups.size()),coats[coat][3]]
	host.remove_child(model)
	model.free()

# More than what is lost in going there and back.
static func _apart(a: Transform3D, b: Transform3D) -> bool:
	return (a.origin.distance_squared_to(b.origin) > 1e-10 or a.basis.x.distance_squared_to(b.basis.x) > 1e-10
		or a.basis.y.distance_squared_to(b.basis.y) > 1e-10 or a.basis.z.distance_squared_to(b.basis.z) > 1e-10)

# In one number, what the code moves, lays again, shows and paints. When it is
# another one the file has to be made again.
func watched() -> int:
	var all := []
	for what in [_moves,_redrawn,_lit,_worn]:
		var names: Array = what.keys()
		names.sort()
		all.append(names)
	return hash(all)

# ---- what is drawn ----

# The pieces of one nation, in order: node, mesh, surface, place in the model,
# finish, colour and number of the copy.
func _drawn(model: Node3D) -> Array:
	var out := []
	var home: Transform3D = model.global_transform.affine_inverse()
	for node in every(model):
		if not node is GeometryInstance3D:
			continue
		if node is MeshInstance3D and node.mesh != null:
			for s in node.mesh.get_surface_count():
				out.append([node,node.mesh,s,home*node.global_transform,node.get_active_material(s),Color.WHITE,-1])
		elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null:
			var many: MultiMesh = node.multimesh
			var count: int = many.instance_count if many.visible_instance_count < 0 else many.visible_instance_count
			for i in count:
				for s in many.mesh.get_surface_count():
					var finish: Material = node.material_override if node.material_override != null else many.mesh.surface_get_material(s)
					out.append([node,many.mesh,s,home*node.global_transform*many.get_instance_transform(i),finish,
						many.get_instance_color(i) if many.use_colors else Color.WHITE,i])
	return out

# Wheels: pieces drawn several times, whose copies only move. Each copy is a part
# of the mesh when there are few of them; the links of a track are too many.
func _wheels(base: Node3D) -> Dictionary:
	var out := {}
	var copies := 0
	for where in _redrawn:
		var node := at_address(base,where)
		if node is MultiMeshInstance3D and not _swapped.has(where) and shown(base,node):
			out[node] = true
			copies += node.multimesh.instance_count
	return out if copies <= MAX_COPIES else {}

static var _plain := StandardMaterial3D.new()

# Why a finish cannot go in the joined mesh, or nothing.
func _refusal(finish: Material) -> String:
	if not finish is StandardMaterial3D:
		return "otro material"
	if finish.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return "transparente"
	for property in finish.get_property_list():
		if property["usage"] & PROPERTY_USAGE_STORAGE and property["name"] not in KNOWN and not property["name"].begins_with("metadata/") and finish.get(property["name"]) != _plain.get(property["name"]):
			return "usa "+property["name"]
	return ""

func _mark(texture: Texture2D) -> String:
	if texture == null:
		return ""
	if not _picture_marks.has(texture):
		var image: Image = texture.get_image()
		_picture_marks[texture] = "%s %d %d" % [image.get_size(),image.get_format(),hash(image.get_data())]
	return _picture_marks[texture]

const PICTURED := ["albedo_texture","roughness_texture","metallic_texture","normal_texture"]
# What the code paints again without changing the finish for another: armour that
# darkens with the damage, the glow of an engine.
const DYED := ["albedo_color","metallic","roughness","emission_enabled","emission","emission_energy_multiplier"]
# Pieces whose shape is read while posing: the engineer's soles and the wheels of
# the wreck of the transport look for the ground.
const READ := {"engineer":["V2_Suela_-1","V2_Suela_1"],"transport_heli":["MainWheel_-1","MainWheel_1","NoseWheel_-1","NoseWheel_1"]}
# Notes with finishes or shapes in them that the poses use.
const NOTED := ["tarvoka_v17_damage_flash","tarvoka_v17_damage_mark_material","fighter_bullet_mesh","fighter_blast_mesh"]

# ---- numbers for colours, finishes and pictures ----

# The same colour in the eight nations, or each one with its own.
func _paint(row: PackedColorArray) -> int:
	var key := PackedInt32Array()
	for c in row:
		key.append_array([roundi(c.r*512.0),roundi(c.g*512.0),roundi(c.b*512.0)])
	if not _paint_keys.has(key):
		_paints.append(row)
		_paint_keys[key] = _paints.size()
	return _paint_keys[key]

# Colour of the vertex and number of the paint that multiplies it.
func _split(row: PackedColorArray) -> Array:
	var same := true
	var top := 0.0
	for c in row:
		same = same and c.is_equal_approx(row[0])
		top = maxf(top,maxf(c.r,maxf(c.g,c.b)))
	if same:
		return [row[0],0]
	if top <= 0.0:
		return [Color.BLACK,0]
	var paint := PackedColorArray()
	for c in row:
		paint.append(Color(c.r/top,c.g/top,c.b/top))
	return [Color(top,top,top),_paint(paint)]

func _finish(values: Array) -> int:
	if not _finish_keys.has(values):
		_finishes.append(values)
		_finish_keys[values] = _finishes.size()-1
	return _finish_keys[values]

static func _squared(texture: Texture2D, side: int) -> Image:
	var image: Image = texture.get_image().duplicate()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	if image.get_size() != Vector2i(side,side):
		image.resize(side,side,Image.INTERPOLATE_LANCZOS if image.get_width() > side or image.get_height() > side else Image.INTERPOLATE_CUBIC)
	return image

# Number of the picture of a finish: its colours, bumps and shine together.
func _layer(finish: StandardMaterial3D) -> int:
	if finish.albedo_texture == null and finish.roughness_texture == null and finish.metallic_texture == null and (not finish.normal_enabled or finish.normal_texture == null):
		return 0
	var bump: Texture2D = finish.normal_texture if finish.normal_enabled else null
	var key := "%s|%s|%s|%s|%.3f|%d|%d" % [_mark(finish.albedo_texture),_mark(finish.roughness_texture),_mark(finish.metallic_texture),_mark(bump),
		finish.normal_scale if bump != null else 0.0,finish.roughness_texture_channel,finish.metallic_texture_channel]
	if _layer_keys.has(key):
		return _layer_keys[key]
	var picture := Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	picture.fill(Color(1,1,1,0))
	var chipped := _chipped(finish.albedo_texture)
	if chipped != null:
		picture = chipped
	elif finish.albedo_texture != null:
		var from := _squared(finish.albedo_texture,SIDE)
		for y in SIDE:
			for x in SIDE:
				var c := from.get_pixel(x,y)
				picture.set_pixel(x,y,Color(c.r,c.g,c.b,0.0))
	var shape := Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	var slope: Image = _squared(bump,SIDE) if bump != null else null
	var rough: Image = _squared(finish.roughness_texture,SIDE) if finish.roughness_texture != null else null
	var shine: Image = _squared(finish.metallic_texture,SIDE) if finish.metallic_texture != null else null
	for y in SIDE:
		for x in SIDE:
			var c := Color(0.5,0.5,1.0,1.0)
			if slope != null:
				var s := slope.get_pixel(x,y)
				c.r = clampf(0.5+(s.r-0.5)*finish.normal_scale,0.0,1.0)
				c.g = clampf(0.5+(s.g-0.5)*finish.normal_scale,0.0,1.0)
			if rough != null:
				c.b = _channel(rough.get_pixel(x,y),finish.roughness_texture_channel)
			if shine != null:
				c.a = _channel(shine.get_pixel(x,y),finish.metallic_texture_channel)
			shape.set_pixel(x,y,c)
	picture.generate_mipmaps()
	shape.generate_mipmaps()
	_pictures.append(picture)
	_bumps.append(shape)
	_layer_keys[key] = _pictures.size()-1
	return _layer_keys[key]

static func _channel(c: Color, which: int) -> float:
	match which:
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return c.g
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return c.b
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return c.a
		BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE: return (c.r+c.g+c.b)/3.0
	return c.r

# The enamel of the tank is painted in each nation's colour, with chips that
# show the steel. Its own painter gives both apart: on black, only the steel is
# left; on white, enamel and steel together.
static func _enamel_seed(texture: Texture2D) -> int:
	for key in Wear._texture_cache:
		if Wear._texture_cache[key]["albedo"] == texture:
			return int(str(key).get_slice("_",1))
	return -1

func _chipped(texture: Texture2D) -> Image:
	var seed_number := _enamel_seed(texture) if texture != null else -1
	if seed_number < 0:
		return null
	_metal = Wear.STEEL
	var steel := _squared(Wear._textures(Color.BLACK,seed_number)["albedo"],SIDE)
	var both := _squared(Wear._textures(Color.WHITE,seed_number)["albedo"],SIDE)
	var out := Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	for y in SIDE:
		for x in SIDE:
			var bare: float = clampf(steel.get_pixel(x,y).g/_metal.g,0.0,1.0)
			var paint: float = clampf(both.get_pixel(x,y).g-bare*_metal.g,0.0,1.0)
			out.set_pixel(x,y,Color(paint,paint,paint,bare))
	return out

# The colour that the enamel of a nation was painted with.
func _enamel_colour(texture: Texture2D) -> Color:
	for key in Wear._texture_cache:
		if Wear._texture_cache[key]["albedo"] == texture:
			return Color(str(key).get_slice("_",0))
	return Color.WHITE

# ---- making it ----

static var _names: Array[RegEx] = []

static func _names_in_use() -> Array[RegEx]:
	if not _names.is_empty():
		return _names
	# Every name that some script looks up in a model, written there or in a
	# constant of any of them.
	var looks := RegEx.create_from_string("(?:(?:get_node|get_node_or_null|has_node|find_child)\\(\\s*(?:NodePath\\()?|_find\\(\\s*\\w+\\s*,\\s*)(?:\"([^\"]+)\"|(?:\\w+\\.)?([A-Z][A-Z0-9_]+)(\\s*\\+|\\s*%)?)")
	var constants := RegEx.create_from_string("(?m)^const\\s+([A-Z][A-Z0-9_]+)\\s*(?::\\s*\\w+)?\\s*:?=\\s*\"([^\"]+)\"")
	var texts := {}
	var values := {}
	for file in DirAccess.get_files_at("res://scripts/ui"):
		if file.ends_with(".gd") and not file.contains("Studio"):
			texts[file] = FileAccess.get_file_as_string("res://scripts/ui/"+file)
			for one in constants.search_all(texts[file]):
				values.get_or_add(one.get_string(1),{})[file] = one.get_string(2)
	var found := {}
	for file in texts:
		for one in looks.search_all(texts[file]):
			var paths := [one.get_string(1)]
			if one.get_string(1) == "":
				var its: Dictionary = values.get(one.get_string(2),{})
				var more: String = "%s" if one.get_string(3) != "" else ""
				paths = [its[file]+more] if its.has(file) else its.values().map(func(value): return value+more)
			for path in paths:
				for name in path.split("/",false):
					found[name] = true
	for name in found:
		var pattern: String = name.replace("%d","§").replace("%02d","§").replace("%s","§")
		if pattern.contains("*") or pattern.replace("§","").replace("_","").length() < 3:
			continue
		for sign in ["\\",".","+","(",")","[","]","{","}","^","$","|","?"]:
			pattern = pattern.replace(sign,"\\"+sign)
		_names.append(RegEx.create_from_string("^"+pattern.replace("§",".+")+"$"))
	return _names

func _looked_up(name: String) -> bool:
	for one in _names_in_use():
		if one.search(name) != null:
			return true
	return false

# Everything of this unit, ready to be written. {} when it cannot be made.
func bake() -> Dictionary:
	_watch()
	var models: Array[Node3D] = []
	var drawn := []
	for nation in NATIONS:
		models.append(fresh(nation))
		drawn.append(_drawn(models[nation]))
		if drawn[nation].size() != drawn[0].size():
			push_error("%s: la nación %d tiene otras piezas" % [role,nation])
			return {}
	var base := models[0]
	var blank := Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	blank.fill(Color(1,1,1,0))
	blank.generate_mipmaps()
	_pictures.append(blank)
	var flat := Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	flat.fill(Color(0.5,0.5,1,1))
	flat.generate_mipmaps()
	_bumps.append(flat)
	# Who can be joined, and what each one follows.
	var named: Dictionary = Cache.dynamic_names(art) if art in Cache.BATCHED_ROLES else {}
	var pointed := {}
	for node in Cache.referenced_nodes(base):
		pointed[node] = true
	var joined := []
	var apart := {}
	var reasons := {}
	for i in drawn[0].size():
		var piece: Array = drawn[0][i]
		var why := ""
		if piece[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			why = "sombra"
		elif not shown(base,piece[0]):
			why = "oculta"
		else:
			why = _refusal(piece[4])
		if why == "":
			for nation in range(1,NATIONS):
				var other: Material = drawn[nation][i][4]
				why = _refusal(other)
				if why == "" and _enamel_seed(piece[4].albedo_texture) < 0:
					for property in PICTURED:
						if _mark(other.get(property)) != _mark(piece[4].get(property)):
							why = "dibujo de cada nación"
				if why != "":
					break
		reasons[why] = reasons.get(why,0)+1
		if why == "":
			joined.append(i)
		elif why != "sombra":
			apart[piece[0]] = true
	# A piece goes in whole or not at all.
	joined = joined.filter(func(i): return not apart.has(drawn[0][i][0]))
	notes["motivos"] = reasons
	# The node that carries everything that is joined.
	var anchor: Node = base
	while true:
		var next: Node = null
		for i in joined:
			var node: Node = drawn[0][i][0]
			while node != null and node.get_parent() != anchor:
				node = node.get_parent()
			if next == null:
				next = node
			elif next != node:
				next = null
				break
		if next == null or next is GeometryInstance3D:
			break
		anchor = next
	var world: float = _reach(base,anchor)
	# Parts: what is carried by the same node goes together.
	var followed := {}
	var standins := {}
	var of_part := {}
	var wheels := _wheels(base)
	for strict in [false,true]:
		followed.clear()
		standins.clear()
		of_part.clear()
		for i in joined:
			var node: Node = drawn[0][i][0]
			var real: bool = _redrawn.has(address(base,node)) and not wheels.has(node)
			var up: Node = node.get_parent() if real else node
			while up != anchor and not (wheels.has(up) or _moves.has(address(base,up)) or (not strict and (named.has(str(up.name)) or pointed.has(up)))):
				up = up.get_parent()
			var key := [up,real,drawn[0][i][6] if wheels.has(up) else -1]
			if up == anchor and not real:
				of_part[i] = 0
				continue
			if not followed.has(key):
				followed[key] = followed.size()+1
			of_part[i] = followed[key]
			if real:
				standins[node] = followed[key]
		if followed.size() <= MAX_PARTS:
			break
	if followed.size() > MAX_PARTS:
		push_error("%s: %d partes" % [role,followed.size()])
		return {}
	notes["partes"] = followed.size()
	notes["suplentes"] = standins.size()
	var chunks := {}
	var to_anchor: Transform3D = anchor.global_transform.affine_inverse()*base.global_transform
	for i in joined:
		if not chunks.has(of_part[i]):
			chunks[of_part[i]] = [_new_chunk(),_new_chunk()]
		_add(chunks[of_part[i]],drawn,i,to_anchor,_worn.get(address(base,drawn[0][i][0])+"|"+slot(drawn[0][i][0],drawn[0][i][2]),[]))
	if _paints.size() > MAX_PAINTS or _finishes.size() > MAX_FINISHES:
		push_error("%s: %d pinturas y %d acabados" % [role,_paints.size(),_finishes.size()])
		return {}
	# What throws a shadow and the part it goes with: some of what is joined, and
	# what is only there for that.
	var casts := {}
	for i in drawn[0].size():
		var node: GeometryInstance3D = drawn[0][i][0]
		if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not shown(base,node):
			continue
		if not of_part.has(i):
			if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or anchor != base and not anchor.is_ancestor_of(node):
				continue
			var up: Node = node
			while up != anchor and not followed.has([up,false,-1]) and not _moves.has(address(base,up)):
				up = up.get_parent()
			if up != anchor and not followed.has([up,false,-1]):
				followed[[up,false,-1]] = followed.size()+1
			of_part[i] = followed[[up,false,-1]] if up != anchor else 0
		_cast(casts.get_or_add(of_part[i],[_new_chunk(),_new_chunk()]),drawn[0][i],to_anchor)
	if followed.size() > MAX_PARTS:
		push_error("%s: %d partes con las de la sombra" % [role,followed.size()])
		return {}
	var parts := []
	var rests := []
	var copies := {}
	parts.resize(followed.size())
	rests.resize(followed.size())
	for key in followed:
		var place: Transform3D = key[0].global_transform
		if key[2] >= 0:
			place *= key[0].multimesh.get_instance_transform(key[2])
			copies[followed[key]-1] = key[2]
		parts[followed[key]-1] = key[0]
		rests[followed[key]-1] = (anchor.global_transform.affine_inverse()*place).affine_inverse()
	notes["ancla"] = str(base.get_path_to(anchor))
	# What is still drawn on its own and is seen at rest: glass, emblems.
	var fixed := []
	for piece in drawn[0]:
		if apart.has(piece[0]) and shown(base,piece[0]):
			fixed.append([to_anchor*piece[3],piece[1].surface_get_arrays(piece[2])])
	return {"models":models,"drawn":drawn,"joined":joined,"anchor":anchor,"world":world,"parts":parts,"rests":rests,
		"copies":copies,"wheels":wheels,"standins":standins,"chunks":chunks,"fixed":fixed,"casts":casts}


# How much bigger or smaller the mesh is drawn in the battle.
static func _reach(base: Node3D, anchor: Node) -> float:
	var out := Vector3.ONE
	var node := anchor
	while node is Node3D:
		out *= node.scale.abs()
		if node == base:
			break
		node = node.get_parent()
	return maxf(out.x,maxf(out.y,out.z))

static func _new_chunk() -> Dictionary:
	return {"at":PackedVector3Array(),"normal":PackedVector3Array(),"tangent":PackedFloat32Array(),"uv":PackedVector2Array(),"colour":PackedColorArray(),
		"index":PackedInt32Array()}

# One piece, with its colours in the eight nations, into the part it belongs to:
# solids in the first chunk, sheets that are seen from both sides in the second.
func _add(chunk: Array, drawn: Array, i: int, to_anchor: Transform3D, dye: Array) -> void:
	var worn: bool = not dye.is_empty()
	var piece: Array = drawn[0][i]
	var finish: StandardMaterial3D = piece[4]
	var layer := _layer(finish)
	var arrays: Array = piece[1].surface_get_arrays(piece[2])
	if layer > 0 and not finish.uv1_triplanar and arrays[Mesh.ARRAY_TANGENT] == null and arrays[Mesh.ARRAY_TEX_UV] != null:
		var helper := SurfaceTool.new()
		helper.create_from_arrays(arrays)
		helper.generate_tangents()
		arrays = helper.commit_to_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var both: bool = finish.cull_mode == BaseMaterial3D.CULL_DISABLED
	var shut := PackedByteArray()
	if finish.cull_mode == BaseMaterial3D.CULL_FRONT:
		shut.resize(corners.size()/3)
	else:
		shut = _righted(points,normals,corners,both)
	var order := corners
	var uvs := PackedVector2Array()
	var tangents := PackedFloat32Array()
	if layer > 0 and finish.uv1_triplanar:
		# Each triangle takes the picture from the side it faces most.
		var flat := _faced(finish,points,normals,corners)
		points = flat[0]
		normals = flat[1]
		uvs = flat[2]
		tangents = flat[3]
		corners = PackedInt32Array(range(points.size()))
	elif layer > 0 and arrays[Mesh.ARRAY_TEX_UV] != null:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
		var low := Vector2(INF,INF)
		var high := -low
		for v in uvs.size():
			uvs[v] = uvs[v]*Vector2(finish.uv1_scale.x,finish.uv1_scale.y)+Vector2(finish.uv1_offset.x,finish.uv1_offset.y)
			low = low.min(uvs[v])
			high = high.max(uvs[v])
		if not finish.texture_repeat:
			if low.x < -0.001 or low.y < -0.001 or high.x > 1.001 or high.y > 1.001:
				notes["sin repetir"] = notes.get("sin repetir",0)+1
			for v in uvs.size():
				uvs[v] = uvs[v].clamp(Vector2.ONE*0.5/SIDE,Vector2.ONE*(1.0-0.5/SIDE))
		else:
			var shift := low.floor()
			for v in uvs.size():
				uvs[v] -= shift
		tangents = arrays[Mesh.ARRAY_TANGENT]
	# Colour of each corner in each nation.
	var albedos := PackedColorArray()
	var glows := PackedColorArray()
	var bodies := PackedColorArray()
	var lit: bool = finish.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED
	for nation in NATIONS:
		var its: StandardMaterial3D = drawn[nation][i][4]
		var enamel: Color = _enamel_colour(its.albedo_texture) if its.albedo_texture != null and _enamel_seed(its.albedo_texture) >= 0 else Color.WHITE
		var tint: Color = drawn[nation][i][5] if its.vertex_color_use_as_albedo else Color.WHITE
		albedos.append(enamel*tint if worn else its.albedo_color*enamel*tint)
		bodies.append(its.albedo_color)
		glows.append(its.emission if its.emission_enabled or worn else Color.BLACK)
	var strength: float = finish.emission_energy_multiplier if finish.emission_enabled else 0.0
	var glow := 0
	if worn:
		# Colours of its own, that the body copies from the finish in the rig.
		if not _dyes.has(finish):
			_paints.append(bodies)
			_dyes[finish] = {"paint":_paints.size(),"glow":0,"numbers":{},"group":dye[0]}
			if dye[1]:
				_paints.append(glows)
				_dyes[finish]["glow"] = _paints.size()
		glow = _dyes[finish]["glow"]
	elif finish.emission_enabled and strength > 0.0:
		glow = _paint(glows)
	var surface := [finish.metallic,finish.roughness,finish.metallic_specular,finish.clearcoat if finish.clearcoat_enabled else 0.0,
		finish.clearcoat_roughness if finish.clearcoat_enabled else 0.0]
	if not lit:
		glow = _paint(albedos)
		strength = 1.0
		albedos.fill(Color.BLACK)
		surface = [0.0,1.0,0.0,0.0,0.0]
	var colours := PackedColorArray()
	colours.resize(points.size())
	var own: Array = []
	if finish.vertex_color_use_as_albedo and arrays[Mesh.ARRAY_COLOR] != null and lit:
		for nation in NATIONS:
			own.append(drawn[nation][i][1].surface_get_arrays(piece[2])[Mesh.ARRAY_COLOR])
	if worn:
		# What multiplies the paint is the same for everybody.
		var number := _finish(surface+[_dyes[finish]["paint"],glow,strength,layer,_dyes[finish]["paint"]])
		_dyes[finish]["numbers"][number] = true
		for nation in range(1,NATIONS):
			if not albedos[nation].is_equal_approx(albedos[0]) or not own.is_empty() and own[nation] != own[0]:
				push_error("%s: %s se repinta y además cambia con la nación" % [role,piece[0].name])
		for v in points.size():
			var c: Color = albedos[0] if own.is_empty() else albedos[0]*own[0][v if points.size() == own[0].size() else order[v]]
			colours[v] = Color(c.r,c.g,c.b,number/255.0)
	elif own.is_empty():
		var split := _split(albedos)
		var number := _finish(surface+[split[1],glow,strength,layer])
		colours.fill(Color(split[0].r,split[0].g,split[0].b,number/255.0))
	else:
		var same := true
		for nation in range(1,NATIONS):
			same = same and own[nation] == own[0]
		var known := {}
		for v in points.size():
			var from: int = v if points.size() == own[0].size() else order[v]
			var key: Variant = own[0][from] if same else PackedColorArray(own.map(func(c): return c[from]))
			if not known.has(key):
				var row := PackedColorArray()
				for nation in NATIONS:
					row.append(albedos[nation]*(own[0][from] if same else own[nation][from]))
				var split := _split(row)
				known[key] = Color(split[0].r,split[0].g,split[0].b,_finish(surface+[split[1],glow,strength,layer])/255.0)
			colours[v] = known[key]
	_outwards(points,normals,tangents,corners)
	# Into the space of the anchor.
	var frame: Transform3D = to_anchor*piece[3]
	var turned := Transform3D(frame.basis.inverse().transposed(),Vector3.ZERO)
	var mirrored: bool = frame.basis.determinant() < 0.0
	points = frame*points
	normals = turned*normals
	for v in normals.size():
		normals[v] = normals[v].normalized()
	if tangents.is_empty():
		uvs.resize(points.size())
		uvs.fill(Vector2.ZERO)
		tangents.resize(points.size()*4)
		for v in points.size():
			var along: Vector3 = normals[v].cross(Vector3.RIGHT if absf(normals[v].x) < 0.8 else Vector3.UP).normalized()
			tangents[v*4] = along.x
			tangents[v*4+1] = along.y
			tangents[v*4+2] = along.z
			tangents[v*4+3] = 1.0
	else:
		for v in points.size():
			var along: Vector3 = (frame.basis*Vector3(tangents[v*4],tangents[v*4+1],tangents[v*4+2])).slide(normals[v])
			along = along.normalized() if along.length() > 0.00001 else normals[v].cross(Vector3.RIGHT if absf(normals[v].x) < 0.8 else Vector3.UP).normalized()
			tangents[v*4] = along.x
			tangents[v*4+1] = along.y
			tangents[v*4+2] = along.z
			tangents[v*4+3] = tangents[v*4+3]*(-1.0 if mirrored else 1.0)
	if finish.cull_mode == BaseMaterial3D.CULL_FRONT:
		for v in normals.size():
			normals[v] = -normals[v]
			tangents[v*4+3] = -tangents[v*4+3]
	var solids := PackedInt32Array()
	var sheets := PackedInt32Array()
	for t in shut.size():
		if both and not shut[t]:
			sheets.append_array([corners[t*3],corners[t*3+1],corners[t*3+2]])
		else:
			solids.append_array([corners[t*3],corners[t*3+1],corners[t*3+2]])
	var flipped: bool = mirrored != (finish.cull_mode == BaseMaterial3D.CULL_FRONT)
	if not solids.is_empty():
		_append(chunk[0],points,normals,tangents,uvs,colours,solids,flipped)
	if not sheets.is_empty():
		_append(chunk[1],points,normals,tangents,uvs,colours,sheets,flipped)

# Only the shape of a piece.
static func _cast(chunk: Array, piece: Array, to_anchor: Transform3D) -> void:
	var arrays: Array = piece[1].surface_get_arrays(piece[2])
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var culled: int = piece[4].cull_mode if piece[4] is BaseMaterial3D else BaseMaterial3D.CULL_BACK
	var both: bool = culled == BaseMaterial3D.CULL_DISABLED or piece[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var shut := PackedByteArray()
	if culled == BaseMaterial3D.CULL_FRONT:
		shut.resize(corners.size()/3)
	else:
		shut = _righted(points,normals,corners,both)
	var frame: Transform3D = to_anchor*piece[3]
	points = frame*points
	normals = Transform3D(frame.basis.inverse().transposed(),Vector3.ZERO)*normals
	var solids := PackedInt32Array()
	var sheets := PackedInt32Array()
	for t in shut.size():
		if both and not shut[t]:
			sheets.append_array([corners[t*3],corners[t*3+1],corners[t*3+2]])
		else:
			solids.append_array([corners[t*3],corners[t*3+1],corners[t*3+2]])
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	tangents.resize(points.size()*4)
	uvs.resize(points.size())
	colours.resize(points.size())
	for v in points.size():
		normals[v] = normals[v].normalized()
		tangents[v*4+3] = 1.0
	var flipped: bool = (frame.basis.determinant() < 0.0) != (culled == BaseMaterial3D.CULL_FRONT)
	if not solids.is_empty():
		_append(chunk[0],points,normals,tangents,uvs,colours,solids,flipped)
	if not sheets.is_empty():
		_append(chunk[1],points,normals,tangents,uvs,colours,sheets,flipped)

# Many pieces of the vehicles were made inside out: of some you see the far wall
# from within, others are lit from below. Here the outside of each loose piece
# is outside. Returns which triangles belong to a closed one: nobody can see
# their other side.
static func _righted(points: PackedVector3Array, normals: PackedVector3Array, corners: PackedInt32Array, both: bool) -> PackedByteArray:
	var count := corners.size()/3
	var shut := PackedByteArray()
	shut.resize(count)
	var spot := {}
	var place := PackedInt32Array()
	place.resize(points.size())
	for v in points.size():
		var key: Vector3 = points[v].snappedf(0.000137)
		if not spot.has(key):
			spot[key] = spot.size()
		place[v] = spot[key]
	# Every edge with the triangles that meet in it, and which way they go along.
	var edges := {}
	var sides := []
	sides.resize(count)
	for t in count:
		var a := place[corners[t*3]]
		var b := place[corners[t*3+1]]
		var c := place[corners[t*3+2]]
		if a == b or b == c or a == c:
			continue
		sides[t] = [Vector2i(a,b) if a < b else Vector2i(b,a),Vector2i(b,c) if b < c else Vector2i(c,b),Vector2i(c,a) if c < a else Vector2i(a,c)]
		var ways := [int(a > b),int(b > c),int(c > a)]
		for j in 3:
			if not edges.has(sides[t][j]):
				edges[sides[t][j]] = PackedInt32Array()
			edges[sides[t][j]].append(t*2+ways[j])
	# Neighbours agree on which side is out.
	var piece := PackedInt32Array()
	piece.resize(count)
	piece.fill(-1)
	var turned := PackedByteArray()
	turned.resize(count)
	var pieces := []
	for first in count:
		if piece[first] >= 0 or sides[first] == null:
			continue
		var list := PackedInt32Array([first])
		piece[first] = pieces.size()
		var next := 0
		while next < list.size():
			var t := list[next]
			next += 1
			for side in sides[t]:
				var meet: PackedInt32Array = edges[side]
				if meet.size() != 2:
					continue
				var mine: int = meet[0] if meet[0]/2 == t else meet[1]
				var other: int = meet[1] if meet[0]/2 == t else meet[0]
				if piece[other/2] < 0:
					piece[other/2] = pieces.size()
					turned[other/2] = turned[t] if mine%2 != other%2 else 1-turned[t]
					list.append(other/2)
		pieces.append(list)
	var open := {}
	for side in edges:
		var odd := {}
		for one in edges[side]:
			var its := piece[one/2]
			odd[its] = not odd.get(its,false)
		for its in odd:
			if odd[its]:
				open[its] = true
	for i in pieces.size():
		var middle := Vector3.ZERO
		for t in pieces[i]:
			middle += points[corners[t*3]]
		middle /= pieces[i].size()
		var volume := 0.0
		var area := 0.0
		var light := 0.0
		for t in pieces[i]:
			var a: Vector3 = points[corners[t*3]]
			var facing: Vector3 = (points[corners[t*3+2]]-a).cross(points[corners[t*3+1]]-a)*(-1.0 if turned[t] else 1.0)
			volume += facing.dot(a-middle)
			area += facing.length()*0.5
			light += facing.dot(normals[corners[t*3]]+normals[corners[t*3+1]]+normals[corners[t*3+2]])
		var closed: bool = not open.has(i)
		var round_enough: bool = closed or absf(volume) > 0.02*pow(area,1.5)
		if not round_enough and not both:
			continue
		var inside_out: bool = volume < 0.0 if round_enough else light < 0.0
		for t in pieces[i]:
			shut[t] = int(closed)
			if inside_out != bool(turned[t]):
				var b := corners[t*3+1]
				corners[t*3+1] = corners[t*3+2]
				corners[t*3+2] = b
	return shut

# A piece that is still drawn on its own.
static func _right_way_round(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var finishes := []
		var own := []
		for s in node.mesh.get_surface_count():
			finishes.append(node.get_active_material(s))
			own.append(node.get_surface_override_material(s))
		node.mesh = righted_mesh(node.mesh,func(s): return finishes[s])
		for s in own.size():
			node.set_surface_override_material(s,own[s])
	elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null:
		var many: MultiMesh = node.multimesh
		var mesh: Mesh = many.mesh
		many.mesh = righted_mesh(mesh,func(s): return node.material_override if node.material_override != null else mesh.surface_get_material(s))

# The same mesh with every piece the right way round.
static func righted_mesh(mesh: Mesh, finish_of: Callable) -> Mesh:
	if mesh is PrimitiveMesh and not mesh.flip_faces:
		return mesh
	var out := ArrayMesh.new()
	var right := true
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var finish: Material = finish_of.call(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		var tangents := PackedFloat32Array()
		if arrays[Mesh.ARRAY_TANGENT] != null:
			tangents = arrays[Mesh.ARRAY_TANGENT]
		if finish is BaseMaterial3D and finish.cull_mode != BaseMaterial3D.CULL_FRONT:
			_righted(points,normals,corners,finish.cull_mode == BaseMaterial3D.CULL_DISABLED)
			_outwards(points,normals,tangents,corners)
			var before: Array = mesh.surface_get_arrays(s)
			right = right and before[Mesh.ARRAY_NORMAL] == normals and (before[Mesh.ARRAY_INDEX] == corners or
				before[Mesh.ARRAY_INDEX] == null and corners == PackedInt32Array(range(points.size())))
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = corners
		if not tangents.is_empty():
			arrays[Mesh.ARRAY_TANGENT] = tangents
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		out.surface_set_material(s,mesh.surface_get_material(s))
	return mesh if right else out

# And the light of each corner points the way its triangle faces.
static func _outwards(points: PackedVector3Array, normals: PackedVector3Array, tangents: PackedFloat32Array, corners: PackedInt32Array) -> void:
	var votes := PackedFloat32Array()
	votes.resize(points.size())
	for k in range(0,corners.size(),3):
		var a := corners[k]
		var b := corners[k+1]
		var c := corners[k+2]
		var facing: Vector3 = (points[c]-points[a]).cross(points[b]-points[a])
		votes[a] += facing.dot(normals[a])
		votes[b] += facing.dot(normals[b])
		votes[c] += facing.dot(normals[c])
	for v in votes.size():
		if votes[v] < 0.0:
			normals[v] = -normals[v]
			if not tangents.is_empty():
				tangents[v*4+3] = -tangents[v*4+3]


static func _append(chunk: Dictionary, points: PackedVector3Array, normals: PackedVector3Array, tangents: PackedFloat32Array, uvs: PackedVector2Array,
		colours: PackedColorArray, corners: PackedInt32Array, flipped: bool) -> void:
	var start: int = chunk["at"].size()
	chunk["at"].append_array(points)
	chunk["normal"].append_array(normals)
	chunk["tangent"].append_array(tangents)
	chunk["uv"].append_array(uvs)
	chunk["colour"].append_array(colours)
	var index := PackedInt32Array()
	index.resize(corners.size())
	for k in range(0,corners.size(),3):
		index[k] = start+corners[k]
		index[k+1] = start+corners[k+2 if flipped else k+1]
		index[k+2] = start+corners[k+1 if flipped else k+2]
	chunk["index"].append_array(index)

# A picture projected from the three sides, as StandardMaterial3D does it, but
# with one side for each triangle instead of a blend.
static func _faced(finish: StandardMaterial3D, points: PackedVector3Array, normals: PackedVector3Array, corners: PackedInt32Array) -> Array:
	var at := PackedVector3Array()
	var normal := PackedVector3Array()
	var uv := PackedVector2Array()
	var tangent := PackedFloat32Array()
	var sides := PackedByteArray()
	var low := [Vector2(INF,INF),Vector2(INF,INF),Vector2(INF,INF)]
	at.resize(corners.size())
	normal.resize(corners.size())
	uv.resize(corners.size())
	tangent.resize(corners.size()*4)
	sides.resize(corners.size())
	for k in range(0,corners.size(),3):
		var sum: Vector3 = (normals[corners[k]]+normals[corners[k+1]]+normals[corners[k+2]]).abs()
		var side := sum.max_axis_index()
		var along: Vector3 = Vector3(0,0,-1) if side == 0 else Vector3(1,0,0)
		var across: Vector3 = Vector3(0,0,-1) if side == 1 else Vector3(0,1,0)
		for j in 3:
			var p: Vector3 = points[corners[k+j]]*finish.uv1_scale+finish.uv1_offset
			var n: Vector3 = normals[corners[k+j]]
			at[k+j] = points[corners[k+j]]
			normal[k+j] = n
			sides[k+j] = side
			uv[k+j] = Vector2(-p.z,-p.y) if side == 0 else (Vector2(p.x,p.z) if side == 1 else Vector2(p.x,-p.y))
			low[side] = low[side].min(uv[k+j])
			tangent[(k+j)*4] = along.x
			tangent[(k+j)*4+1] = along.y
			tangent[(k+j)*4+2] = along.z
			tangent[(k+j)*4+3] = 1.0 if n.cross(along).dot(across) >= 0.0 else -1.0
	# Close to the first repeat, but neighbours stay together.
	for side in 3:
		low[side] = low[side].floor()
	for v in uv.size():
		uv[v] -= low[sides[v]]
	return [at,normal,uv,tangent]

# ---- what nobody sees, and lighter versions ----

# The mesh with everything, its lighter versions, and nothing that is hidden
# from every side in every pose.
func solid(made: Dictionary, sweep: Node) -> ArrayMesh:
	var size: float = made["world"]
	var steps: Array = [FINEST]+LEVELS
	var pool := _new_chunk()
	var part_of := PackedInt32Array()
	var over := PackedInt32Array()
	var original := PackedInt32Array()
	var lists: Array[PackedInt32Array] = []
	var total := 0
	var forms := []
	var order: Array = made["chunks"].keys()
	order.sort()
	for part in order:
		for both in 2:
			var chunk: Dictionary = made["chunks"][part][both]
			if chunk["index"].is_empty():
				continue
			var arrays := _welded(chunk)
			var count: int = arrays[Mesh.ARRAY_VERTEX].size()
			total += arrays[Mesh.ARRAY_INDEX].size()/3*(1+both)
			forms.append({"arrays":arrays,"from":pool["at"].size(),"both":both == 1,"count":count,"islands":_islands(arrays)})
			var first: int = pool["at"].size()
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for k in range(0,index.size(),3):
				original.append_array([first+index[k],first+index[k+1],first+index[k+2]])
				if both == 1:
					original.append_array([first+count+index[k],first+count+index[k+2],first+count+index[k+1]])
			# A sheet has another side, with the same points turned round.
			for side in 1+both:
				pool["at"].append_array(arrays[Mesh.ARRAY_VERTEX])
				pool["uv"].append_array(arrays[Mesh.ARRAY_TEX_UV])
				pool["colour"].append_array(arrays[Mesh.ARRAY_COLOR])
				if side == 0:
					pool["normal"].append_array(arrays[Mesh.ARRAY_NORMAL])
					pool["tangent"].append_array(arrays[Mesh.ARRAY_TANGENT])
				else:
					for n in arrays[Mesh.ARRAY_NORMAL]:
						pool["normal"].append(-n)
					var turned: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT].duplicate()
					for v in range(3,turned.size(),4):
						turned[v] = -turned[v]
					pool["tangent"].append_array(turned)
				for v in count:
					part_of.append(part)
	over.resize(part_of.size())
	var poses := _poses(made)
	notes["poses"] = poses.size()
	# What is never seen of the pieces as they were made will not be seen in a
	# lighter version either: it stays behind everything else.
	var open: PackedByteArray = await sweep.seen(pool["at"],part_of,over,original,poses,size,0.0)
	var visible := PackedByteArray()
	visible.resize(part_of.size())
	for t in open.size():
		if open[t]:
			for k in range(t*3,t*3+3):
				visible[original[k]] = 1
	var piles := _piles(forms,made["fixed"],size,visible)
	# Which loose piece each point belongs to, or none when it is never seen.
	var whose := PackedInt32Array()
	whose.resize(part_of.size())
	whose.fill(-1)
	for i in piles.size():
		if piles[i]["form"] == null:
			continue
		var form: Dictionary = piles[i]["form"]
		var normals: PackedVector3Array = form["arrays"][Mesh.ARRAY_NORMAL]
		var island: Dictionary = piles[i]["island"]
		island["number"] = i
		island["open"] = false
		for places in island["corners"]:
			for side in ([form["from"],form["from"]+form["count"]] if form["both"] else [form["from"]]):
				for v in places:
					# A splinter may slip between the pixels of the sweep: it goes with
					# what has the same light at the same point.
					if visible[side+v] or places.any(func(w): return visible[side+w] and normals[w].dot(normals[v]) > 0.8):
						whose[side+v] = i
						island["open"] = true
	var lifted: Array[PackedInt32Array] = []
	var used := PackedByteArray()
	used.resize(part_of.size())
	for level in steps.size():
		var least: float = 0.7*CAUTION*steps[level]/size if level > 0 else 0.0
		var dot: float = maxf(CLOSEST,CAUTION*steps[level])
		var lift: float = LIFT_PIXELS*dot if level > 0 else LIFT
		var faces := []
		faces.resize(piles.size())
		var all := PackedInt32Array()
		for form in forms:
			var from: int = form["from"]
			var back: int = from+form["count"]
			for island in form["islands"]:
				if island["reach"] < least or not island["open"]:
					continue
				var corners := _lighter(form["arrays"],island,(steps[level]-(steps[level-1] if level > 0 else 0.0))/size,dot/size,TURNS[level],used,from)
				var its := PackedVector3Array()
				for v in corners:
					its.append(form["arrays"][Mesh.ARRAY_VERTEX][v])
				faces[island["number"]] = its
				for k in range(0,corners.size(),3):
					all.append_array([from+corners[k],from+corners[k+1],from+corners[k+2]])
					if form["both"]:
						all.append_array([back+corners[k],back+corners[k+2],back+corners[k+1]])
		var layers := _lifts(piles,faces,2.2*steps[level]/size,lift/size)
		for v in over.size():
			over[v] = layers[whose[v]] if whose[v] >= 0 else -1
		lifted.append(layers)
		var pixel: float = maxf(Sweep.PIXEL,CAUTION*steps[level]*0.5)
		var seen: PackedByteArray = await sweep.seen(pool["at"],part_of,over,all,poses,size,lift,pixel)
		lists.append(_only(pool["at"],part_of,all,seen,3.0*pow(pixel/size,2.0)))
		for v in lists[level]:
			used[v] = 1
	# A version that saves next to nothing is not worth its place: the one before
	# it goes on, with its own layers.
	var worth: Array[int] = [0]
	for level in range(1,steps.size()):
		if lists[level].size() <= lists[worth[-1]].size()*0.8 and not lists[level].is_empty():
			worth.append(level)
		else:
			lifted[level] = lifted[level-1]
			lists[level] = PackedInt32Array()
	# Only the points that some version uses.
	var place := PackedInt32Array()
	place.resize(pool["at"].size())
	place.fill(-1)
	var chosen := PackedInt32Array()
	for list in lists:
		for k in list.size():
			var v: int = list[k]
			if place[v] < 0:
				place[v] = chosen.size()
				chosen.append(v)
			list[k] = place[v]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var at := PackedVector3Array()
	var normal := PackedVector3Array()
	var tangent := PackedFloat32Array()
	var uv := PackedVector2Array()
	var colour := PackedColorArray()
	var second := PackedVector2Array()
	for v in chosen:
		at.append(pool["at"][v])
		normal.append(pool["normal"][v])
		uv.append(pool["uv"][v])
		colour.append(pool["colour"][v])
		# A digit for each version: nought for what stays behind.
		var code := 0
		for level in range(steps.size()-1,-1,-1):
			code = code*5+(lifted[level][whose[v]]+1 if whose[v] >= 0 else 0)
		second.append(Vector2(part_of[v],code))
		for k in 4:
			tangent.append(pool["tangent"][v*4+k])
	out[Mesh.ARRAY_VERTEX] = at
	out[Mesh.ARRAY_NORMAL] = normal
	out[Mesh.ARRAY_TANGENT] = tangent
	out[Mesh.ARRAY_COLOR] = colour
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_TEX_UV2] = second
	out[Mesh.ARRAY_INDEX] = _in_order(at,lists[0])
	var lighter := {}
	for level in worth.slice(1):
		lighter[CAUTION*steps[level]/CAMERA/size] = _in_order(at,lists[level])
	notes["triangulos"] = [total]+lists.map(func(list): return list.size()/3)
	notes["puntos"] = chosen.size()
	made["shade"] = await _shade(made,sweep,poses)
	PhysicsServer3D.free_rid(_space)
	_space = RID()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out,[],lighter,Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	if made.has("bounds"):
		mesh.custom_aabb = mesh.get_aabb().merge(made["bounds"])
	return mesh

# What throws the shadow, in a single version: for this the engine does not look
# at how near the camera is and would always take the lightest one.
func _shade(made: Dictionary, sweep: Node, poses: Array) -> ArrayMesh:
	var size: float = made["world"]
	var at := PackedVector3Array()
	var part_of := PackedInt32Array()
	var all := PackedInt32Array()
	var place := {}
	for part in made["casts"]:
		for both in 2:
			if made["casts"][part][both]["index"].is_empty():
				continue
			var arrays := _welded(made["casts"][part][both])
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var used := PackedByteArray()
			used.resize(points.size())
			for island in _islands(arrays):
				if island["reach"] < 3.0*SHADE/size:
					continue
				var corners := _lighter(arrays,island,SHADE/size,0.0,180.0,used,0)
				for k in corners.size():
					var key := [part,points[corners[k]]]
					if not place.has(key):
						place[key] = at.size()
						at.append(key[1])
						part_of.append(part)
					corners[k] = place[key]
				for k in range(0,corners.size(),3):
					all.append_array([corners[k],corners[k+1],corners[k+2]])
					if both == 1:
						all.append_array([corners[k],corners[k+2],corners[k+1]])
	if all.is_empty():
		return null
	# From wherever the sun may be: it is always high.
	var suns := []
	for k in poses.size():
		suns.append([poses[k][0],Sweep.around([[25,8],[40,12],[56,16],[70,10],[85,4]] if k == 0 else [[35,6],[56,10],[78,5]],k*0.31)])
	var over := PackedInt32Array()
	over.resize(at.size())
	var lit: PackedByteArray = await sweep.seen(at,part_of,over,all,suns,size,0.0,SHADE)
	var chosen := {}
	var points := PackedVector3Array()
	var second := PackedVector2Array()
	var index := PackedInt32Array()
	for t in lit.size():
		if lit[t]:
			for v in all.slice(t*3,t*3+3):
				if not chosen.has(v):
					chosen[v] = points.size()
					points.append(at[v])
					second.append(Vector2(part_of[v],0))
				index.append(chosen[v])
	notes["sombra"] = [index.size()/3,points.size()]
	var mesh := dark(points,second,_in_order(points,index))
	mesh.custom_aabb = mesh.get_aabb().merge(made["bounds"]) if made.has("bounds") else mesh.get_aabb()
	return mesh

# Its light is never worked out, but the engine complains of a mesh without
# normals and tangents under a paint that has reliefs, once for each unit.
static func dark(points: PackedVector3Array, parts: PackedVector2Array, corners: PackedInt32Array) -> ArrayMesh:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_TEX_UV2] = parts
	out[Mesh.ARRAY_INDEX] = corners
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	var tangents := PackedFloat32Array()
	for v in points.size():
		tangents.append_array([1.0,0.0,0.0,1.0])
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TANGENT] = tangents
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out,[],{},Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return mesh

static func _welded(chunk: Dictionary) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = chunk["at"]
	arrays[Mesh.ARRAY_NORMAL] = chunk["normal"]
	arrays[Mesh.ARRAY_TANGENT] = chunk["tangent"]
	arrays[Mesh.ARRAY_TEX_UV] = chunk["uv"]
	arrays[Mesh.ARRAY_COLOR] = chunk["colour"]
	arrays[Mesh.ARRAY_INDEX] = chunk["index"]
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.deindex()
	tool.index()
	return tool.commit_to_arrays()

# Loose pieces, each ready to be made lighter: its points without repeats, with
# all the corners that meet in each one, and its holes closed with lids that
# are thrown away afterwards. The engine never touches the rim of a hole, nor a
# point where three surfaces meet, and nearly everything here is made of those.
static func _islands(arrays: Array) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var spot := {}
	var root := PackedInt32Array()
	var place := PackedInt32Array()
	place.resize(points.size())
	for v in points.size():
		if not spot.has(points[v]):
			spot[points[v]] = root.size()
			root.append(root.size())
		place[v] = spot[points[v]]
	for k in range(0,index.size(),3):
		var a := _root(root,place[index[k]])
		for j in [1,2]:
			var b := _root(root,place[index[k+j]])
			if a != b:
				root[b] = a
	var found := {}
	for k in range(0,index.size(),3):
		var a := index[k]
		var b := index[k+1]
		var c := index[k+2]
		if place[a] == place[b] or place[b] == place[c] or place[a] == place[c]:
			continue
		var r := _root(root,place[a])
		if not found.has(r):
			found[r] = {"at":PackedVector3Array(),"index":PackedInt32Array(),"corners":[],"known":{},"edges":{},"sense":0.0,"own":{},"drawn":0.0,"walked":0.0}
		var island: Dictionary = found[r]
		# Some sheets have their light turned the other way round.
		island["sense"] += (points[c]-points[a]).cross(points[b]-points[a]).dot(normals[a]+normals[b]+normals[c])
		island["drawn"] += uvs[a].distance_to(uvs[b])+uvs[b].distance_to(uvs[c])
		island["walked"] += points[a].distance_to(points[b])+points[b].distance_to(points[c])
		for v in [a,b,c]:
			var key := [place[v],colours[v]]
			if not island["known"].has(key):
				island["known"][key] = island["at"].size()
				island["at"].append(points[v])
				island["corners"].append([v])
			else:
				var others: Array = island["corners"][island["known"][key]]
				if not v in others:
					others.append(v)
			island["index"].append(island["known"][key])
		var last: int = island["index"].size()
		island["own"][_turned(island["index"][last-3],island["index"][last-2],island["index"][last-1])] = [a,b,c]
		island["edges"][Vector2i(place[a],place[b])] = true
		island["edges"][Vector2i(place[b],place[c])] = true
		island["edges"][Vector2i(place[c],place[a])] = true
	var out := []
	for r in found:
		var island: Dictionary = found[r]
		var low: Vector3 = island["at"][0]
		var high := low
		for p in island["at"]:
			low = low.min(p)
			high = high.max(p)
		var sides := [high.x-low.x,high.y-low.y,high.z-low.z]
		sides.sort()
		island["reach"] = sides[2]
		island["width"] = sides[1]
		island["real"] = island["at"].size()
		island["density"] = island["drawn"]/maxf(island["walked"],0.000001)
		_close(island,spot.keys())
		island.erase("known")
		island.erase("edges")
		out.append(island)
	return out

# The same triangle, whichever corner it starts from.
static func _turned(a: int, b: int, c: int) -> Vector3i:
	if a < b and a < c:
		return Vector3i(a,b,c)
	return Vector3i(b,c,a) if b < c else Vector3i(c,a,b)

static func _close(island: Dictionary, places: Array) -> void:
	var rim := {}
	var joined := {}
	for edge in island["edges"]:
		if not island["edges"].has(Vector2i(edge.y,edge.x)):
			rim[edge] = true
			for v in [edge.x,edge.y]:
				if not joined.has(v):
					joined[v] = v
	for edge in rim:
		var a := _top(joined,edge.x)
		var b := _top(joined,edge.y)
		if a != b:
			joined[b] = a
	var middle := {}
	var number := {}
	for v in joined:
		var hole := _top(joined,v)
		var sum: Array = middle.get_or_add(hole,[Vector3.ZERO,0])
		sum[0] += places[v]
		sum[1] += 1
		number[v] = island["at"].size()
		island["at"].append(places[v])
	for hole in middle:
		middle[hole].append(island["at"].size())
		island["at"].append(middle[hole][0]/middle[hole][1])
	for edge in rim:
		island["index"].append_array([number[edge.y],number[edge.x],middle[_top(joined,edge.x)][2]])

static func _top(joined: Dictionary, v: int) -> int:
	while joined[v] != v:
		v = joined[v]
	return v

# ---- rays, with the physics of the engine ----

var _space := RID()

func _as_solid(faces: PackedVector3Array) -> Array[RID]:
	if not _space.is_valid():
		_space = PhysicsServer3D.space_create()
	var shape := PhysicsServer3D.concave_polygon_shape_create()
	PhysicsServer3D.shape_set_data(shape,{"faces":faces,"backface_collision":true})
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body,PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_add_shape(body,shape)
	PhysicsServer3D.body_set_space(body,_space)
	return [body,shape]

static func _dissolve(solid: Array[RID]) -> void:
	for rid in solid:
		PhysicsServer3D.free_rid(rid)

# Which loose pieces lie on others (panels, bands, bolts), with points of each
# one to see later whether it still lies there. Two that go through each other
# are left as they are. At the end, what is still drawn on its own.
func _piles(forms: Array, fixed: Array, size: float, visible: PackedByteArray) -> Array:
	var near: float = CAUTION*LEVELS[-1]/size
	var grain := 0.06/size
	var all := []
	for form in forms:
		for island in form["islands"]:
			all.append({"island":island,"form":form})
	for row in fixed:
		var frame: Transform3D = row[0]
		var turned := Transform3D(frame.basis.inverse().transposed(),Vector3.ZERO)
		var points: PackedVector3Array = frame*row[1][Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = turned*row[1][Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = row[1][Mesh.ARRAY_INDEX] if row[1][Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		var piece := {"at":points,"index":index,"own":{},"sense":0.0}
		for k in range(0,index.size(),3):
			var a := index[k]
			var b := index[k+1]
			var c := index[k+2]
			piece["sense"] += (points[c]-points[a]).cross(points[b]-points[a]).dot(normals[a]+normals[b]+normals[c])
			piece["own"][Vector3i(a,b,c)] = null
		all.append({"island":piece,"form":null})
	var solids := []
	var whose := {}
	for i in all.size():
		var faces := PackedVector3Array()
		for k in all[i]["island"]["index"]:
			faces.append(all[i]["island"]["at"][k])
		all[i]["faces"] = faces
		solids.append(_as_solid(faces))
		whose[solids[i][0]] = i
	var state := PhysicsServer3D.space_get_direct_state(_space)
	var ray := PhysicsRayQueryParameters3D.new()
	var spots := []
	var areas := []
	var wholes := []
	for i in all.size():
		var island: Dictionary = all[i]["island"]
		var form: Variant = all[i]["form"]
		var points: PackedVector3Array = island["at"]
		ray.exclude = [solids[i][0]]
		var whole := 0.0
		var on := {}
		var area_on := {}
		for corners in island["own"]:
			var a := points[corners.x]
			var ab := points[corners.y]-a
			var ac := points[corners.z]-a
			var out: Vector3 = ac.cross(ab)*signf(island["sense"])
			var area := out.length()
			if area < 1e-12:
				continue
			out /= area
			var many := clampi(ceili(area*0.5/(grain*grain)),1,48)
			for side in (2 if form != null and form["both"] else 1):
				if form != null:
					var own: Array = island["own"][corners]
					var from: int = form["from"]+side*form["count"]
					if not (visible[from+own[0]] and visible[from+own[1]] and visible[from+own[2]]):
						continue
				var facing := out if side == 0 else -out
				whole += area
				for s in many:
					var u := fposmod(0.3333+s*0.7548776662,1.0)
					var v := fposmod(0.3333+s*0.5698402910,1.0)
					if u+v > 1.0:
						u = 1.0-u
						v = 1.0-v
					var p := a+ab*u+ac*v
					ray.from = p+facing*near*0.01
					ray.to = p-facing*near
					var hit := state.intersect_ray(ray)
					if hit.is_empty():
						continue
					var j: int = whose[hit["rid"]]
					var under: Dictionary = all[j]["island"]
					var t: int = hit["face_index"]*3
					var b: Vector3 = under["at"][under["index"][t]]
					var their: Vector3 = (under["at"][under["index"][t+2]]-b).cross(under["at"][under["index"][t+1]]-b)*signf(under["sense"])
					# The other one faces the same way: this one lies on it, not inside it.
					if their.dot(facing) <= 0.3*their.length():
						continue
					area_on[j] = area_on.get(j,0.0)+area/many
					# With something else right above, nobody sees whether it sinks.
					ray.to = p+facing*near*1.1
					if state.intersect_ray(ray).is_empty():
						on.get_or_add(j,[]).append([p,facing,area/many])
		spots.append(on)
		areas.append(area_on)
		wholes.append(whole)
	for i in all.size():
		var on := {}
		for j in spots[i]:
			if areas[i][j] > 0.01*wholes[i] and areas[j].get(i,0.0) < 0.25*areas[i][j]:
				on[j] = spots[i][j]
		all[i]["on"] = on
		_dissolve(solids[i])
	_rings(all)
	return all

# Pieces that lie on each other in a ring, like the tiles of a roof laid in a
# circle, get the same number: none of them is above all the others.
static func _rings(piles: Array) -> void:
	var onto := []
	for pile in piles:
		onto.append([])
	for i in piles.size():
		for j in piles[i]["on"]:
			onto[j].append(i)
	var order := PackedInt32Array()
	var known := PackedByteArray()
	known.resize(piles.size())
	for first in piles.size():
		if known[first]:
			continue
		known[first] = 1
		var walk := [[first,piles[first]["on"].keys()]]
		while not walk.is_empty():
			var left: Array = walk[-1][1]
			if left.is_empty():
				order.append(walk.pop_back()[0])
				continue
			var next: int = left.pop_back()
			if not known[next]:
				known[next] = 1
				walk.append([next,piles[next]["on"].keys()])
	for k in range(order.size()-1,-1,-1):
		if piles[order[k]].has("ring"):
			continue
		var walk := [order[k]]
		piles[order[k]]["ring"] = k
		while not walk.is_empty():
			for next in onto[walk.pop_back()]:
				if not piles[next].has("ring"):
					piles[next]["ring"] = k
					walk.append(next)

# How many steps nearer to the camera each loose piece has to be drawn in this
# version: one that now sinks into what it lay on, above it, and with it all
# that lies on it. What is still drawn on its own cannot come nearer: its layer
# is the nought of the others.
func _lifts(piles: Array, faces: Array, far: float, lift: float) -> PackedInt32Array:
	var solids := []
	var whose := {}
	for i in piles.size():
		var its: Variant = piles[i]["faces"] if piles[i]["form"] == null else faces[i]
		solids.append([] if its == null or its.is_empty() else _as_solid(its))
		if not solids[i].is_empty():
			whose[solids[i][0]] = i
	var state := PhysicsServer3D.space_get_direct_state(_space)
	var ray := PhysicsRayQueryParameters3D.new()
	var steps := []
	for i in piles.size():
		var mine := {}
		if not solids[i].is_empty():
			for j in piles[i]["on"]:
				if solids[j].is_empty():
					continue
				var whole := 0.0
				var sunk := 0.0
				var deepest := 0.0
				for spot in piles[i]["on"][j]:
					ray.from = spot[0]+spot[1]*far
					ray.to = spot[0]-spot[1]*far
					ray.exclude = []
					var hit := state.intersect_ray(ray)
					if hit.is_empty():
						continue
					whole += spot[2]
					if whose[hit["rid"]] != j:
						continue
					ray.exclude = [solids[j][0]]
					var mark := state.intersect_ray(ray)
					if not mark.is_empty() and whose[mark["rid"]] == i:
						sunk += spot[2]
						deepest = maxf(deepest,hit["position"].distance_to(mark["position"]))
				if sunk > 0.01*whole:
					mine[j] = clampi(ceili(deepest/lift-0.1),1,2)
				elif piles[i]["ring"] != piles[j]["ring"]:
					mine[j] = 0
		steps.append(mine)
	var layers := PackedInt32Array()
	layers.resize(piles.size())
	for turn in 8:
		var same := true
		for i in piles.size():
			for j in steps[i]:
				var due: int = mini(MAX_LAYERS,layers[j]+steps[i][j])
				if layers[i] < due:
					layers[i] = due
					same = false
		if same:
			break
	var nought := 0
	for i in piles.size():
		if piles[i]["form"] == null:
			nought = maxi(nought,layers[i])
	var count := {}
	for i in piles.size():
		layers[i] = maxi(-1,layers[i]-nought)
		if not solids[i].is_empty():
			_dissolve(solids[i])
			if piles[i]["form"] != null:
				count[layers[i]] = count.get(layers[i],0)+1
	notes.get_or_add("capas",[]).append(count)
	return layers

# The same surface with fewer triangles, never further than `error` from the
# ones it had, and with the same light: what would turn a flat face with rounded
# edges into a cushion stays. `dot` is how much of it a pixel shows, and `turn`
# how many degrees the light may change there.
func _lighter(arrays: Array, island: Dictionary, error: float, dot: float, turn: float, used: PackedByteArray, from: int) -> PackedInt32Array:
	var corners: PackedInt32Array = island["index"]
	# A thin rod keeps its thickness.
	error = minf(error,island["width"]*0.25)
	if corners.size() > 12 and error > 0.0:
		var firm := {}
		var tool := SurfaceTool.new()
		for attempt in 8:
			# The engine does not touch a point that is there three times.
			var points: PackedVector3Array = island["at"].duplicate()
			for v in firm:
				points.append_array([points[v],points[v]])
			var shape := []
			shape.resize(Mesh.ARRAY_MAX)
			shape[Mesh.ARRAY_VERTEX] = points
			shape[Mesh.ARRAY_INDEX] = corners
			tool.create_from_arrays(shape)
			var fewer := tool.generate_lod(error/island["reach"],3)
			# When nothing would be left, the engine gives everything back.
			if fewer.size() >= corners.size() or fewer.is_empty():
				if not firm.is_empty() or attempt > 2:
					break
				error *= 0.5
				continue
			var picked := _cornered(arrays,island,fewer,used,from)
			var dull := _dull(arrays,island,picked,error,dot,turn) if turn < 180.0 else PackedInt32Array()
			if dull.is_empty():
				island["index"] = fewer
				return picked
			for v in dull:
				firm[v] = true
	return _cornered(arrays,island,corners,used,from)

# The points of the piece that a lighter version leaves out where its light, or
# its colour when it is painted point by point, does not look like theirs.
func _dull(arrays: Array, island: Dictionary, picked: PackedInt32Array, error: float, dot: float, turn: float) -> PackedInt32Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	if not island.has("tints"):
		# Where two colours meet, either of them will do.
		var tints := {}
		var all := {}
		for r in island["real"]:
			var own: Color = colours[island["corners"][r][0]]
			tints.get_or_add(island["at"][r],[]).append(own)
			all[own] = true
		island["tints"] = tints if all.size() > 1 else {}
	var faces := PackedVector3Array()
	var there := {}
	for v in picked:
		faces.append(points[v])
		there[points[v]] = true
	var out := PackedInt32Array()
	var solid := _as_solid(faces)
	var state := PhysicsServer3D.space_get_direct_state(_space)
	var ray := PhysicsRayQueryParameters3D.new()
	var far: float = 4.0*error+0.01*dot
	var side: float = signf(island["sense"])
	for r in island["real"]:
		var p: Vector3 = island["at"][r]
		if there.has(p):
			continue
		for v in island["corners"][r]:
			var n: Vector3 = normals[v]*side
			ray.from = p+n*far
			ray.to = p-n*far
			var hit := state.intersect_ray(ray)
			if hit.is_empty():
				continue
			var t: int = hit["face_index"]*3
			var a := points[picked[t]]
			var ab := points[picked[t+1]]-a
			var ac := points[picked[t+2]]-a
			var across := ab.cross(ac)
			var twice := across.length()
			if twice < 1e-12:
				continue
			var ap: Vector3 = hit["position"]-a
			var c := clampf(ab.cross(ap).dot(across)/(twice*twice),0.0,1.0)
			var b := clampf(ap.cross(ac).dot(across)/(twice*twice),0.0,1.0)
			var now: Vector3 = normals[picked[t]]*maxf(0.0,1.0-b-c)+normals[picked[t+1]]*b+normals[picked[t+2]]*c
			var reach: float = maxf(0.5,sqrt(twice)/dot)
			var off := 0.0
			if not island["tints"].is_empty():
				var tint: Color = colours[picked[t]]*maxf(0.0,1.0-b-c)+colours[picked[t+1]]*b+colours[picked[t+2]]*c
				off = INF
				for own in island["tints"][p]:
					off = minf(off,maxf(absf(tint.r-own.r),maxf(absf(tint.g-own.g),absf(tint.b-own.b))))
			if now.angle_to(normals[v]) > deg_to_rad(turn+45.0/reach) or off > 0.04+0.08/reach:
				out.append(r)
				break
	_dissolve(solid)
	return out

# Three corners for each triangle. One that was there already stays as it was.
# Each corner of a new one takes the light that looks most like it, with a place
# in the picture as far from the others as the picture is dense here, and rather
# one that a finer version already uses.
static func _cornered(arrays: Array, island: Dictionary, corners: PackedInt32Array, used: PackedByteArray, from: int) -> PackedInt32Array:
	var points: PackedVector3Array = island["at"]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var out := PackedInt32Array()
	for k in range(0,corners.size(),3):
		if corners[k] >= island["real"] or corners[k+1] >= island["real"] or corners[k+2] >= island["real"]:
			continue
		var own: Variant = island["own"].get(_turned(corners[k],corners[k+1],corners[k+2]))
		if own != null:
			out.append_array(own)
			continue
		var a: Vector3 = points[corners[k]]
		var facing: Vector3 = (points[corners[k+2]]-a).cross(points[corners[k+1]]-a).normalized()*signf(island["sense"])
		# From the corner that leaves less to choose.
		var first := 0
		for j in [1,2]:
			if island["corners"][corners[k+j]].size() < island["corners"][corners[k+first]].size():
				first = j
		var picked := [-1,-1,-1]
		for turn in 3:
			var j := (first+turn)%3
			var choice: Array = island["corners"][corners[k+j]]
			var most := -INF
			for v in choice:
				var score: float = normals[v].dot(facing)+0.1*used[from+v]
				for i in 3:
					if picked[i] >= 0 and island["density"] > 0.0:
						var due: float = island["density"]*points[corners[k+i]].distance_to(points[corners[k+j]])
						score -= 0.1*minf(1.0,absf(uvs[v].distance_to(uvs[picked[i]])-due)/(due+0.001))
				if score > most:
					most = score
					picked[j] = v
		out.append_array(picked)
	return out

static func _root(root: PackedInt32Array, v: int) -> int:
	while root[v] != v:
		root[v] = root[root[v]]
		v = root[v]
	return v

# What is seen, the slivers among it that may have slipped between pixels and,
# in what moves, the triangles next to it: a pose in between may uncover them.
static func _only(points: PackedVector3Array, part_of: PackedInt32Array, corners: PackedInt32Array, seen: PackedByteArray, sliver: float) -> PackedInt32Array:
	var touched := {}
	for t in seen.size():
		if seen[t]:
			for k in range(t*3,t*3+3):
				touched[corners[k]] = true
	var out := PackedInt32Array()
	for t in seen.size():
		var a := corners[t*3]
		var b := corners[t*3+1]
		var c := corners[t*3+2]
		if not seen[t]:
			var near := int(touched.has(a))+int(touched.has(b))+int(touched.has(c))
			if near < 2 or (part_of[a] == 0 and (near < 3 or (points[b]-points[a]).cross(points[c]-points[a]).length()*0.5 > sliver)):
				continue
		out.append_array([a,b,c])
	return out

# The poses to look at: at rest, and those that differ most from each other
# among everything the battle can make it do.
const POSES := 14
func _poses(made: Dictionary) -> Array:
	var rest := []
	for part in made["parts"]:
		rest.append(Transform3D.IDENTITY)
	var low: bool = role in UPRIGHT or role in Shelf.CAMPS
	var out := [[rest,Sweep.around([[-6,16],[4,16],[16,20],[30,20],[45,16],[60,12],[80,8]]) if low else Sweep.everywhere(112)]]
	if rest.is_empty():
		return out
	var base: Node3D = made["models"][0]
	var model := fresh(0)
	var anchor: Node3D = at_address(model,address(base,made["anchor"]))
	var nodes := []
	for node in made["parts"]:
		nodes.append(at_address(model,address(base,node)))
	var still := {}
	for node in made["standins"]:
		still[made["standins"][node]-1] = true
	var samples := []
	play(model,func(_stage_now,_kind,_t):
		var home: Transform3D = anchor.global_transform.affine_inverse()
		var now := []
		for i in nodes.size():
			# What stands in for other pieces is only there at rest.
			now.append(home*nodes[i].global_transform*made["rests"][i] if shown(model,nodes[i]) and not still.has(i)
				else Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
		samples.append(now))
	host.remove_child(model)
	model.free()
	# Four points of each part tell how far it goes from one pose to another.
	var marks := []
	var boxes: Array[AABB] = []
	for i in nodes.size():
		var box := AABB()
		var started := false
		for chunk in made["chunks"].get(i+1,[])+made["casts"].get(i+1,[]):
			for p in chunk["at"]:
				box = box.expand(p) if started else AABB(p,Vector3.ZERO)
				started = true
		marks.append(PackedVector3Array([box.position,box.position+Vector3(box.size.x,0,0),box.position+Vector3(0,box.size.y,0),box.position+Vector3(0,0,box.size.z)]))
		boxes.append(box)
	# As far as any part ever goes: the engine must not take the unit for hidden.
	for now in samples+[rest]:
		for i in nodes.size():
			if now[i].basis.x != Vector3.ZERO:
				made["bounds"] = made["bounds"].merge(now[i]*boxes[i]) if made.has("bounds") else now[i]*boxes[i]
	var where := []
	for now in samples+[rest]:
		var spots := PackedVector3Array()
		for i in nodes.size():
			if not still.has(i):
				spots.append_array(now[i]*marks[i])
		where.append(spots)
	var far := PackedFloat32Array()
	far.resize(samples.size())
	far.fill(INF)
	var last: int = samples.size()
	for turn in POSES:
		var best := -1
		for k in samples.size():
			if far[k] <= 0.0:
				continue
			var apart := 0.0
			for m in where[k].size():
				apart = maxf(apart,where[k][m].distance_squared_to(where[last][m]))
			far[k] = minf(far[k],apart)
			if far[k] > 0.0001 and (best < 0 or far[k] > far[best]):
				best = k
		if best < 0:
			break
		far[best] = 0.0
		last = best
		out.append([samples[best],Sweep.around([[2,8],[20,10],[40,10],[62,8],[80,4]],turn*0.31) if low else Sweep.everywhere(48,turn*0.7)])
	return out

# In the order that the graphics chip likes best.
static func _in_order(points: PackedVector3Array, corners: PackedInt32Array) -> PackedInt32Array:
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = points
	shape[Mesh.ARRAY_INDEX] = corners
	var tool := SurfaceTool.new()
	tool.create_from_arrays(shape)
	tool.optimize_indices_for_cache()
	return tool.commit_to_arrays()[Mesh.ARRAY_INDEX]

# ---- the file ----

# What one unit needs, ready to be saved. scripts/ui/UnitArtShelf.gd reads it.
func pack(made: Dictionary, mesh: ArrayMesh) -> Resource:
	var base: Node3D = made["models"][0]
	var anchor: Node = made["anchor"]
	var twins: Array = []
	for model in made["models"]:
		twins.append(every(model))
	var gone := {}
	for i in made["joined"]:
		gone[made["drawn"][0][i][0]] = true
	var kept := {base:true}
	var named: Dictionary = Cache.dynamic_names(art) if art in Cache.BATCHED_ROLES else {}
	var pointed := {}
	for node in Cache.referenced_nodes(base):
		pointed[node] = true
	var spare := 0
	var dyed := {}
	for where in _worn:
		dyed[where.get_slice("|",0)] = true
	for node in twins[0]:
		var where := address(base,node)
		var needed: bool = (node == anchor or _moves.has(where) or _redrawn.has(where) or named.has(str(node.name)) or pointed.has(node)
			or _looked_up(str(node.name)) or dyed.has(where) and not _never(base,node) or str(node.name) in READ.get(role,[]))
		if node is GeometryInstance3D and not gone.has(node):
			if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or _never(base,node):
				# The body casts its own shadow; and what the battle never shows is for the Studio.
				gone[node] = true
				spare += 1
			else:
				needed = needed or _draws(node)
		while needed and node != null and not kept.has(node):
			kept[node] = true
			node = node.get_parent()
	for i in twins[0].size():
		if kept.has(twins[0][i]) and (not gone.has(twins[0][i]) or made["standins"].has(twins[0][i])):
			for nation in NATIONS:
				_right_way_round(twins[nation][i])
				if twins[nation][i] is MeshInstance3D:
					twins[nation][i].mesh = _alike(twins[nation][i].mesh)
	# The finishes that the code paints again, one for each unit. Those of the
	# pieces that are in the mesh are only read: they need no pictures.
	var seen := {}
	for i in twins[0].size():
		if kept.has(twins[0][i]) and not gone.has(twins[0][i]) and twins[0][i] is GeometryInstance3D:
			for nation in NATIONS:
				for where in _slots(twins[nation][i]):
					seen[twins[nation][i].get(where)] = true
	var copies := {}
	for i in twins[0].size():
		if kept.has(twins[0][i]) and twins[0][i] is GeometryInstance3D:
			for where in _slots(twins[0][i]):
				if _worn.has(address(base,twins[0][i])+"|"+where):
					for nation in NATIONS:
						var coat: Material = twins[nation][i].get(where)
						if not copies.has(coat):
							copies[coat] = coat.duplicate()
							copies[coat].resource_local_to_scene = true
							if not seen.has(coat):
								for picture in PICTURED:
									copies[coat].set(picture,null)
						twins[nation][i].set(where,copies[coat])
	_few_kinds(twins,range(twins[0].size()).filter(func(i): return kept.has(twins[0][i])),func(node): return not gone.has(node) or made["standins"].has(node))
	# What changes with the nation in the pieces that are still drawn, and the
	# notes that the code left in each model.
	var coats: Array = []
	for nation in NATIONS:
		coats.append([])
	for i in twins[0].size():
		var node: Node = twins[0][i]
		if not kept.has(node):
			continue
		var things: Array = []
		if node is GeometryInstance3D and gone.has(node):
			things = _slots(node).filter(func(where): return _worn.has(address(base,node)+"|"+where))
		if node is GeometryInstance3D and not (gone.has(node) and (made["wheels"].has(node) or not _redrawn.has(address(base,node)))):
			things = ["material_override"]
			if node is MeshInstance3D and node.mesh != null:
				things.append("mesh")
				for s in node.mesh.get_surface_count():
					things.append("surface_material_override/%d" % s)
			elif node is MultiMeshInstance3D:
				things.append("multimesh")
		for thing in things:
			var values := []
			for nation in NATIONS:
				var value: Variant = twins[nation][i].get(thing)
				values.append(value if value is Resource and value.resource_local_to_scene else _alike(value))
			for nation in range(1,NATIONS):
				if values[nation] != values[0] and _print(values[nation]) != _print(values[0]):
					coats[nation].append([node,thing,values[nation]])
		for meta in node.get_meta_list():
			for nation in range(1,NATIONS):
				var other: Node = twins[nation][i]
				if not other.has_meta(meta):
					notes.get_or_add("sin dato",{})[str(meta)] = nation
				elif not Cache._points_at_object(other.get_meta(meta)) and (_weight(node.get_meta(meta)) == 0 or _noted(node,meta)) and _print(other.get_meta(meta)) != _print(node.get_meta(meta)):
					coats[nation].append([node,"metadata/"+str(meta),_alike(other.get_meta(meta))])
	var origin := {}
	for node in twins[0]:
		origin[node] = address(base,node)
	# Which finish of the rig says how each of those looks now.
	var worn := []
	for i in made["joined"]:
		var piece: Array = made["drawn"][0][i]
		var dye: Dictionary = _dyes.get(piece[4],{})
		if not dye.is_empty() and not dye.has("done"):
			dye["done"] = true
			worn.append([base.get_path_to(piece[0]),slot(piece[0],piece[2]),PackedInt32Array(dye["numbers"].keys()),dye["paint"],dye["glow"],dye["group"]])
	# The rig keeps the nodes that the code looks for; they draw nothing now.
	var leaves: Array = twins[0].duplicate()
	leaves.reverse()
	for node in leaves:
		if not kept.has(node):
			node.get_parent().remove_child(node)
			node.free()
			continue
		if not gone.has(node):
			continue
		if made["standins"].has(node):
			node.visible = false
		elif made["wheels"].has(node):
			# There to say where each of its copies is.
			node.layers = 0
		elif node is MultiMeshInstance3D and _redrawn.has(origin[node]):
			# Not to be seen, but laid again with the others by the same code.
			node.visible = false
		else:
			var own: Array = _slots(node).filter(func(where): return _worn.has(origin[node]+"|"+where))
			if not "material_override" in own:
				node.material_override = null
			if node is MeshInstance3D:
				if str(node.name) in READ.get(role,[]) or own.any(func(where): return where != "material_override"):
					# There for the code to read. No camera sees layer nought.
					node.layers = 0
				else:
					node.mesh = null
			elif node is MultiMeshInstance3D:
				node.multimesh = null
	for node in every(base):
		for meta in node.get_meta_list():
			var ok := [true]
			var value: Variant = node.get_meta(meta)
			if Cache._points_at_object(value):
				Cache._encode_refs(base,value,ok)
			# Meshes and finishes from before each retouch, for the Studio.
			if not ok[0] or _weight(value) > 0 and not _noted(node,meta):
				node.remove_meta(meta)
				notes.get_or_add("datos que no se guardan",[]).append(str(meta))
	var containers := []
	var refs := []
	if not Cache._cacheable(base,base,containers,refs):
		push_error(role+": no se puede guardar su esqueleto")
		return null
	var out := Resource.new()
	out.set_meta("level",Terrain.tactical_quality_level(art))
	out.set_meta("anchor",base.get_path_to(anchor))
	out.set_meta("parts",made["parts"].map(func(node): return anchor.get_path_to(node)))
	out.set_meta("rests",made["rests"])
	if not made["copies"].is_empty():
		out.set_meta("copies",made["copies"])
	out.set_meta("standins",made["standins"].keys().map(func(node): return [anchor.get_path_to(node),made["standins"][node]]))
	out.set_meta("always",role in STAGED and role != "destroyer")
	var again: RefCounted = get_script().new(host,role)
	again._watch(QUICK)
	out.set_meta("watched",again.watched())
	out.set_meta("worn",worn)
	out.set_meta("mesh",mesh)
	out.set_meta("tips",tips(mesh,made["parts"].size()+1))
	out.set_meta("shade",made["shade"])
	out.set_meta("material",_material())
	var paints := []
	for nation in NATIONS:
		var row := PackedColorArray()
		for paint in _paints:
			row.append(paint[nation])
		paints.append(row)
	out.set_meta("paints",paints)
	out.set_meta("coats",coats.map(func(rows): return rows.map(func(row): return [base.get_path_to(row[0]),row[1],row[2]])))
	host.remove_child(base)
	for row in refs:
		base.get_node(row[0]).remove_meta(row[1])
	Cache._set_owner(base,base)
	var scene := PackedScene.new()
	if scene.pack(base) != OK:
		return null
	out.set_meta("model",scene)
	out.set_meta("twins",PackedStringArray(every(base).map(func(node): return origin[node])))
	out.set_meta("containers",containers)
	out.set_meta("refs",refs)
	notes["nudos"] = every(base).size()
	notes["sobran"] = spare
	notes["siguen"] = every(base).filter(_draws).size()
	notes["repintados"] = coats.map(func(rows): return rows.size())
	return out

# For the driver of the graphics chip a finish is another one because of its
# switches, and it writes a program for each. Those of the loose pieces are set
# alike wherever nobody can see it: scripts/ui/BattleWarmup3D.gd draws one of
# each kind behind the loading screen.
func _few_kinds(twins: Array, nodes: Array, seen: Callable) -> void:
	var pieces: Array = nodes.filter(func(i): return seen.call(twins[0][i]))
	var coloured := {}
	var glowing := {}
	for i in pieces:
		var where := address(twins[0][0],twins[0][i])
		for nation in NATIONS:
			var node: Node = twins[nation][i]
			var mesh := _shape(node)
			for s in mesh.get_surface_count() if mesh != null else 0:
				var paint: Material = _paint_of(node,mesh,s)
				coloured[paint] = coloured.get(paint,false) or node is MultiMeshInstance3D and node.multimesh.use_colors or mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR] != null
				glowing[paint] = glowing.get(paint,false) or _worn.get(where+"|"+slot(node,s),[0,false])[1]
	# The code notes down the finish of some pieces, to give it back to them.
	var given_back := []
	for i in pieces:
		for nation in NATIONS:
			for meta in twins[nation][i].get_meta_list():
				if not str(meta) in NOTED and _noted(twins[nation][i],meta):
					given_back.append([twins[nation][i],meta])
	var others := {}
	var shapes := {}
	for i in pieces:
		for nation in NATIONS:
			var node: Node = twins[nation][i]
			var mesh := _shape(node)
			if mesh == null:
				continue
			for s in mesh.get_surface_count():
				var paint: Material = _paint_of(node,mesh,s)
				if not others.has(paint):
					others[paint] = _fewer(paint,coloured[paint],glowing[paint])
				if others[paint] == paint:
					continue
				var where := slot(node,s)
				if where != "mesh":
					node.set(where,others[paint])
					continue
				if not shapes.has(mesh):
					shapes[mesh] = mesh.duplicate()
				shapes[mesh].surface_set_material(s,others[paint])
			if shapes.has(mesh):
				if node is MultiMeshInstance3D:
					node.multimesh = node.multimesh.duplicate()
					node.multimesh.mesh = shapes[mesh]
				else:
					node.mesh = shapes[mesh]
	for row in given_back:
		row[0].set_meta(row[1],row[0].material_override)
	# And those that the code puts on them later on. They go on shapes without
	# colours: the marks of a hit.
	for i in nodes:
		for nation in NATIONS:
			for meta in NOTED:
				if twins[nation][i].has_meta(meta):
					twins[nation][i].set_meta(meta,_fewer_of(twins[nation][i].get_meta(meta),others))

func _fewer_of(value: Variant, others: Dictionary) -> Variant:
	if value is Material:
		if not others.has(value):
			others[value] = _fewer(value,false,false)
		return others[value]
	return value.map(func(item): return _fewer_of(item,others)) if value is Array else value

static func _shape(node: Node) -> Mesh:
	if node is MeshInstance3D:
		return node.mesh
	return node.multimesh.mesh if node is MultiMeshInstance3D and node.multimesh != null else null

static func _paint_of(node: Node, mesh: Mesh, s: int) -> Material:
	if node is MeshInstance3D:
		return node.get_active_material(s)
	return node.material_override if node.material_override != null else mesh.surface_get_material(s)

func _fewer(paint: Material, coloured: bool, glowing: bool) -> Material:
	if not paint is BaseMaterial3D:
		return paint
	var out: BaseMaterial3D = paint.duplicate()
	out.resource_local_to_scene = paint.resource_local_to_scene
	# It only means something to the other renderers.
	out.vertex_color_is_srgb = false
	# A shape without colours is white.
	out.vertex_color_use_as_albedo = out.vertex_color_use_as_albedo or not coloured
	# Neither of the two writes how far it is.
	if out.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and out.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED:
		out.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	# What gives no light gives a black one.
	if out.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and out.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not out.emission_enabled and not glowing:
		out.emission = Color.BLACK
		out.emission_enabled = true
	return out if _print(out) != _print(paint) else paint

# The points of each part that stick out most, whichever way it is looked at:
# enough to frame the unit without going through its mesh.
const SIDES := 128
static func tips(mesh: ArrayMesh, parts: int) -> Array[PackedVector3Array]:
	var arrays := mesh.surface_get_arrays(0)
	var by_part: Array[PackedVector3Array] = []
	by_part.resize(parts)
	for v in arrays[Mesh.ARRAY_VERTEX].size():
		by_part[int(arrays[Mesh.ARRAY_TEX_UV2][v].x)].append(arrays[Mesh.ARRAY_VERTEX][v])
	var out: Array[PackedVector3Array] = []
	for points in by_part:
		var chosen := {}
		for k in SIDES if not points.is_empty() else 0:
			var up: float = 1.0-(2.0*k+1.0)/SIDES
			var turn: float = k*PI*(3.0-sqrt(5.0))
			var way := Vector3(cos(turn)*sqrt(1.0-up*up),up,sin(turn)*sqrt(1.0-up*up))
			var best := points[0]
			var far: float = way.dot(best)
			for p in points:
				var reach: float = way.dot(p)
				if reach > far:
					far = reach
					best = p
			chosen[best] = true
		out.append(PackedVector3Array(chosen.keys()))
	return out

# A note with a shape or a finish that is still used: by the poses, or by the
# piece itself.
func _noted(node: Node, meta: StringName) -> bool:
	if str(meta) in NOTED:
		return true
	var value: Variant = node.get_meta(meta)
	return value is Material and node is GeometryInstance3D and node.material_override != null and _print(value) == _print(node.material_override)

# The properties of a piece that hold its finishes.
static func _slots(node: Node) -> Array:
	if node.material_override != null:
		return ["material_override"]
	var out := []
	if node is MeshInstance3D and node.mesh != null:
		for s in node.mesh.get_surface_count():
			if node.get_surface_override_material(s) != null:
				out.append("surface_material_override/%d" % s)
	return out

static func _draws(node: Node) -> bool:
	if node is GeometryInstance3D and node.layers == 0:
		return false
	if node is MeshInstance3D:
		return node.mesh != null
	if node is MultiMeshInstance3D:
		return node.multimesh != null
	return node is GeometryInstance3D

# True when nothing the battle does brings it to light.
func _never(base: Node3D, node: Node) -> bool:
	while node != base:
		if node is Node3D and not node.visible and not _lit.has(address(base,node)):
			return true
		node = node.get_parent()
	return false

func _material() -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = SHADER
	var finishes := PackedFloat32Array()
	var extras := PackedFloat32Array()
	for row in _finishes:
		# metal, roughness, shine, lacquer, its roughness, paint, light, strength, picture
		finishes.append_array([row[0],row[1],row[2],floorf(row[3]*255.0)+row[4]*0.99])
		extras.append_array([row[5],row[6],row[7],row[8]])
	out.set_shader_parameter("finishes",finishes)
	out.set_shader_parameter("extras",extras)
	out.set_shader_parameter("metal",Vector3(_metal.r,_metal.g,_metal.b))
	if _pictures.size() > 1:
		var pictures := Texture2DArray.new()
		pictures.create_from_images(_pictures)
		var bumps := Texture2DArray.new()
		bumps.create_from_images(_bumps)
		out.set_shader_parameter("pictures",pictures)
		out.set_shader_parameter("bumps",bumps)
	return out

# The same thing is kept once, however many copies of it the factories made.
var _things := {}
func _alike(value: Variant) -> Variant:
	if not value is Resource:
		return value
	var key := _print(value)
	if not _things.has(key):
		_things[key] = value
	return _things[key]

# Tells one value from another by what is in it.
var _prints := {}
func _print(value: Variant) -> String:
	if value is Resource:
		if _prints.has(value):
			return _prints[value]
		var words := PackedStringArray([value.get_class()])
		if value is Texture2D:
			words.append(_mark(value))
		elif value is Mesh:
			for s in value.get_surface_count():
				words.append(str(hash(value.surface_get_arrays(s)))+_print(value.surface_get_material(s)))
		else:
			for property in value.get_property_list():
				if property["usage"] & PROPERTY_USAGE_STORAGE and not property["name"] in ["resource_path","resource_name","resource_scene_unique_id"]:
					words.append(property["name"]+"="+_print(value.get(property["name"])))
		_prints[value] = str(hash("|".join(words)))+value.get_class()
		return _prints[value]
	if value is Array:
		return "["+",".join(value.map(_print))+"]"
	if value is Dictionary:
		return "{"+",".join(value.keys().map(func(key): return _print(key)+":"+_print(value[key])))+"}"
	return var_to_str(value) if not value is Object else str(value)

# Bytes of the meshes and pictures inside a value.
func _weight(value: Variant, seen: Dictionary = {}) -> int:
	if value is Resource:
		if seen.has(value):
			return 0
		seen[value] = true
		var out := 1
		if value is Texture2D and value.get_image() != null:
			out += value.get_image().get_data().size()
		elif value is Mesh:
			for s in value.get_surface_count():
				out += value.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()*32
				out += _weight(value.surface_get_material(s),seen)
		else:
			for property in value.get_property_list():
				if property["usage"] & PROPERTY_USAGE_STORAGE and property["type"] == TYPE_OBJECT:
					out += _weight(value.get(property["name"]),seen)
		return out
	var total := 0
	if value is Array:
		for item in value:
			total += _weight(item,seen)
	elif value is Dictionary:
		for key in value:
			total += _weight(value[key],seen)
	return total
