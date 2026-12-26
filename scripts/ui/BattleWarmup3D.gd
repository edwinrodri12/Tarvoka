extends RefCounted

# Everything that can still be seen for the first time once a battle is open: a
# flash, smoke, a number, the tiles of an order, rain. The driver of the
# graphics chip writes a program the first time that it meets each kind of
# paint, and that held the picture for up to a third of a second at the first
# shot of every kind, once after each install. A speck of each one is drawn
# behind the loading screen instead (BattleLoadingScreen.gd).
#
# For the driver a paint is another one because of its switches, never because
# of its colours, numbers or pictures. tests/test_finished_units.gd plays
# everything that the units can do, and tests/test_battle_warmup.gd what a
# battle lays over the map: they fail if a paint is missing here.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Sight = preload("res://scripts/ui/BattleSight3D.gd")
const Submarine = preload("res://scripts/ui/M06SubmarineV1.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Mountain = preload("res://scripts/ui/BattleStudioMountain3D.gd")
const Woods = preload("res://scripts/ui/BattleWoods3D.gd")
const Building = preload("res://scripts/ui/FinishedBuilding3D.gd")
const UNIT := preload("res://assets/shaders/finished_unit.gdshader")
const FLAT := BaseMaterial3D.SHADING_MODE_UNSHADED
const ALPHA := BaseMaterial3D.TRANSPARENCY_ALPHA
const CUT := BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
const BOTH := BaseMaterial3D.CULL_DISABLED
const FACING := BaseMaterial3D.BILLBOARD_ENABLED
# What is not as in a new material. All shapes count as coloured: the baker
# leaves the loose pieces of the units with as few kinds as it can.
const LOOKS := [
	# What has burnt.
	{},
	# Pieces that come loose, casings, marks, fire.
	{"vertex_color_use_as_albedo":true,"emission_enabled":true},
	{"vertex_color_use_as_albedo":true,"emission_enabled":true,"cull_mode":BOTH},
	{"vertex_color_use_as_albedo":true,"emission_enabled":true,"normal_enabled":true,"uv1_triplanar":true},
	{"emission_enabled":true,"normal_enabled":true,"uv1_triplanar":true},
	# Flashes.
	{"vertex_color_use_as_albedo":true,"shading_mode":FLAT},
	# Smoke, and the tiles of an order.
	{"vertex_color_use_as_albedo":true,"shading_mode":FLAT,"transparency":ALPHA,"cull_mode":BOTH},
	{"vertex_color_use_as_albedo":true,"shading_mode":FLAT,"transparency":ALPHA,"cull_mode":BOTH,"billboard_mode":FACING},
	{"vertex_color_use_as_albedo":true,"shading_mode":FLAT,"transparency":ALPHA,"cull_mode":BOTH,"billboard_mode":FACING,"billboard_keep_scale":true},
	{"vertex_color_use_as_albedo":true,"shading_mode":FLAT,"transparency":ALPHA},
	{"vertex_color_use_as_albedo":true,"transparency":ALPHA},
	# Glass and foam.
	{"vertex_color_use_as_albedo":true,"transparency":ALPHA,"cull_mode":BOTH},
	{"vertex_color_use_as_albedo":true,"shading_mode":FLAT,"transparency":CUT},
	# The ring that points a place out.
	{"shading_mode":FLAT,"no_depth_test":true},
]
# Drawn many at a time: the tracks of what moves, and sparks, which throw no
# shadow.
const LINKS := {"vertex_color_use_as_albedo":true,"emission_enabled":true,"cull_mode":BOTH}
const SPARKS := {"vertex_color_use_as_albedo":true}
# Switches that change no program.
const IDLE := ["resource_local_to_scene","metallic_texture_channel","ao_texture_channel","refraction_texture_channel",
	"heightmap_flip_tangent","heightmap_flip_binormal","heightmap_flip_texture","particles_anim_loop"]

static var _switches := PackedStringArray()
# What has been drawn since the game was opened.
static var _met := {}
# The engine throws a program away with the last paint that uses it.
static var _kept := {}
# Kinds already worked out, while one battle is gone through.
static var _told := {}

# What a piece asks of the driver: for the eye, and for the light if it throws
# a shadow. Copies of a piece are drawn with other programs.
static func needs(piece: GeometryInstance3D) -> Array:
	var out := []
	var copies: bool = piece is MultiMeshInstance3D
	if (piece is SpriteBase3D or piece is Label3D) and piece.material_override == null:
		out.append(["sprite",piece is Label3D or piece.transparent,piece.shaded,piece.double_sided,piece.no_depth_test,
			piece.fixed_size,piece.alpha_cut,piece.alpha_antialiasing_mode,piece.billboard,piece.texture_filter])
	var shade: bool = piece.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for paint: Material in paints(piece):
		while true:
			out.append([kind(paint),copies])
			if shade and not _clear(paint):
				out.append([kind(paint),copies,"shadow"])
			if paint == null or paint.next_pass == null:
				break
			paint = paint.next_pass
	return out

# What lets the light through throws no shadow.
static func _clear(paint: Material) -> bool:
	return paint is BaseMaterial3D and (paint.transparency == ALPHA or paint.no_depth_test)

static func paints(piece: GeometryInstance3D) -> Array:
	var out := []
	if piece.material_override != null:
		out.append(piece.material_override)
	elif piece is MeshInstance3D and piece.mesh != null:
		for i in piece.mesh.get_surface_count():
			out.append(piece.get_active_material(i))
	elif piece is MultiMeshInstance3D and piece.multimesh != null and piece.multimesh.mesh != null:
		for i in piece.multimesh.mesh.get_surface_count():
			out.append(piece.multimesh.mesh.surface_get_material(i))
	if piece.material_overlay != null:
		out.append(piece.material_overlay)
	return out

static func kind(paint: Material) -> int:
	if paint is ShaderMaterial:
		return paint.shader.get_rid().get_id() if paint.shader != null else 1
	if not paint is BaseMaterial3D:
		return 0
	if _told.has(paint):
		return _told[paint]
	if _switches.is_empty():
		for property in StandardMaterial3D.new().get_property_list():
			if (property.type == TYPE_BOOL or property.type == TYPE_INT and property.hint == PROPERTY_HINT_ENUM) and property.name not in IDLE:
				_switches.append(property.name)
	var parts := [paint.get_class()]
	for switch in _switches:
		parts.append(paint.get(switch))
	_told[paint] = hash(parts)
	return _told[paint]

# A paint may be another one later on: what is worked out holds for one look.
static func forget() -> void:
	_told.clear()

# How many programs a battle asks for that the driver has not written yet.
static func strange(world: Node) -> int:
	var out := {}
	for piece in drawn(world):
		for need in needs(piece):
			if not _met.has(need):
				out[need] = true
	forget()
	return out.size()

# Nothing with these paints has been drawn yet.
static func unseen(piece: GeometryInstance3D) -> bool:
	return needs(piece).any(func(need): return not _met.has(need))

# It is drawn from now on.
static func meet(piece: GeometryInstance3D) -> void:
	for need in needs(piece):
		_met[need] = true
	for paint in paints(piece):
		if paint is BaseMaterial3D and not _kept.has(kind(paint)):
			_kept[kind(paint)] = _bare(paint)

# The switches alone: the pictures of a battle that is over would take room.
static func _bare(paint: BaseMaterial3D) -> BaseMaterial3D:
	var out: BaseMaterial3D = ClassDB.instantiate(paint.get_class())
	for switch in _switches:
		out.set(switch,paint.get(switch))
	return out

# Pieces of the world of a battle that are drawn now.
static func drawn(world: Node) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for piece: GeometryInstance3D in world.find_children("*","GeometryInstance3D",true,false):
		# The nodes of the rig of a ready-made unit draw nothing themselves.
		if piece.layers != 0 and piece.is_visible_in_tree() and not _empty(piece):
			out.append(piece)
	return out

static func _empty(piece: GeometryInstance3D) -> bool:
	if piece is MeshInstance3D:
		return piece.mesh == null
	return piece is MultiMeshInstance3D and (piece.multimesh == null or piece.multimesh.mesh == null or piece.multimesh.visible_instance_count == 0 or piece.multimesh.instance_count == 0)

# The specks, in front of the camera so that they are drawn, and under the light.
static func lay(world: Node) -> Node3D:
	var out := Node3D.new()
	out.name = "MotasDePintura"
	world.add_child(out)
	var camera := world.get_viewport().get_camera_3d()
	if camera != null:
		out.global_transform = camera.global_transform.translated_local(Vector3.FORWARD*(camera.near+1.0))
	for speck in specks(world):
		out.add_child(speck)
	return out

# A battle that brings too little to need a screen: all with its first drawing.
static func slip(world: Node) -> void:
	for piece in drawn(world):
		meet(piece)
	var some := lay(world)
	forget()
	world.get_tree().create_timer(0.3).timeout.connect(some.queue_free)

# A speck of what may be seen later: what this world has ready but does not
# show, what units can do and what orders lay over the map.
static func specks(world: Node) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for piece in _besides_units(world,[]):
		if piece.layers == 0 or not piece.is_visible_in_tree() or _empty(piece):
			for paint in paints(piece):
				out.append(_speck(paint,piece is MultiMeshInstance3D))
				out[-1].cast_shadow = piece.cast_shadow
	for look: Dictionary in LOOKS:
		out.append(_speck(_paint(look)))
	out.append(_speck(_paint(LINKS),true))
	out.append(_speck(_paint(SPARKS),true))
	out[-1].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Units that nobody sees yet.
	var unit := ShaderMaterial.new()
	unit.shader = UNIT
	out.append(_speck(unit))
	for paint in [Submarine._soft_fx("smoke",0.0,1.0),Submarine._soft_fx("flame",0.0,1.0),Models._patrol_smoke_material(true)]:
		out.append(_speck(paint))
	var puff := Sprite3D.new()
	puff.texture = ImageTexture.create_from_image(Image.create(1,1,false,Image.FORMAT_RGBA8))
	puff.billboard = FACING
	puff.shaded = false
	out.append(puff)
	var reading := Label3D.new()
	reading.text = "0"
	reading.billboard = FACING
	reading.no_depth_test = true
	out.append(reading)
	var aircraft := Node3D.new()
	Terrain._air_ground_shadow(aircraft,1.0)
	var under: Sprite3D = aircraft.get_child(0)
	aircraft.remove_child(under)
	aircraft.free()
	out.append(under)
	if world.get_children().any(func(part): return part.has_meta(Sight.FOG)):
		var remembered := _speck(StandardMaterial3D.new())
		Sight.remember(remembered)
		out.append(remembered)
		out.append_array(_in_the_fog())
	var fresh: Array[GeometryInstance3D] = []
	for speck in out:
		if unseen(speck):
			meet(speck)
			fresh.append(speck)
		else:
			speck.free()
	return fresh

# What the fog may still hide when a battle opens: the first hill, road or wood,
# and the two buildings with glass or water of their own. They are found in the
# middle of an order, and the hill alone held the picture for most of a second.
static func _in_the_fog() -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = [
		_speck(Mountain._material("temperate",false,true)),
		_speck(Mountain._material("temperate",true,true)),
		_speck(Sight.twin(Terrain._look("asphalt",false,""))),
		_speck(Woods._material("temperate",true),true)]
	out[1].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for kind_of_site in ["airbase","naval_base"]:
		var site: MeshInstance3D = Building.build(kind_of_site,1,-1)
		if site != null:
			for paint in paints(site):
				out.append(_speck(paint))
			site.free()
	return out

# The list above has all that units can show.
static func _besides_units(node: Node, out: Array) -> Array:
	for child in node.get_children():
		if not str(child.name).begins_with("Unidad3D_"):
			if child is GeometryInstance3D:
				out.append(child)
			_besides_units(child,out)
	return out

static func _paint(look: Dictionary) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	for switch in look:
		out.set(switch,look[switch])
	return out

static func _speck(paint: Material, copies: bool = false) -> GeometryInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.01,0.01)
	if not copies:
		var one := MeshInstance3D.new()
		one.mesh = mesh
		one.material_override = paint
		return one
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.mesh = mesh
	many.multimesh.instance_count = 1
	many.multimesh.set_instance_transform(0,Transform3D.IDENTITY)
	many.material_override = paint
	return many
