extends MeshInstance3D

# The whole of a unit in one mesh (scripts/ui/UnitArtShelf.gd). The nodes of its
# rig are still there and are posed by the same code as always; they just draw
# nothing. This looks where each of them is and carries that part of the mesh
# along, so that a unit costs one draw call standing, walking or firing.
#
# Wheels that are copies of one piece are a part each. What a few rigid parts
# cannot do (the belts of a tank, whose links are laid again in every pose) is
# drawn here only at rest: when the unit starts moving, the real pieces take
# over. The finishes that the code paints again (armour that
# darkens with the damage, the glow of an engine) stay in the rig, one for each
# unit, and their colours are copied from there.
const TOUCHED := &"tarvoka_model_touched"
const NEAR := 0.0001
const LOOKS := [&"finishes",&"extras",&"paints",&"metal",&"pictures",&"bumps"]

var _paint: ShaderMaterial # Of its nation, shared by all of its kind.
var _paths: Array = []
var _rests: Array = []
var _copies := {} # Part -> which of the copies of its node it is.
var _stand: Array = []
var _worn: Array = []
var _tips: Array = []
var _always := false # Moved by code that does not leave the mark above.
var _model: Node3D
var _anchor: Node3D
var _nodes: Array[Node3D] = []
var _wheels: Array = [] # Each of those nodes and where its copies were last time.
# Without a window the engine does not say where the copies are.
var _blind := DisplayServer.get_name() == "headless"
var _standins: Array = []
# Finish of the rig, its numbers here, its paint and its light; and of each
# group that changes together, the first one and how it was last time.
var _coats: Array = []
var _leaders: Array = []
var _dyed := false
# The nodes that take part in any of those places, and how they were last time.
var _chain: Array[Node3D] = []
var _seen: Array = []
var _awake := true
var _acting := false
var _own: ShaderMaterial
var _shade: MeshInstance3D # Only throws the shadow; nobody sees it.
var _rows := PackedVector4Array()
var _burnt := false

func _init() -> void:
	name = "CuerpoUnido"
	# After whoever poses the unit in this same frame.
	process_priority = 1000

func wear(art: Resource, paint: ShaderMaterial) -> void:
	mesh = art.get_meta("mesh")
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if art.get_meta("shade") != null:
		_shade = MeshInstance3D.new()
		_shade.name = "SombraUnida"
		_shade.mesh = art.get_meta("shade")
		_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(_shade)
	_paint = paint
	_dress(_paint)
	_paths = art.get_meta("parts")
	_rests = art.get_meta("rests")
	_copies = art.get_meta("copies",{})
	_stand = art.get_meta("standins")
	_worn = art.get_meta("worn")
	_tips = art.get_meta("tips")
	_always = art.get_meta("always")

# Burnt out: the same shape, in the pose it was hit in.
func burn(look: StandardMaterial3D) -> void:
	_burnt = true
	transform = Transform3D.IDENTITY
	_carry()
	if _own == null:
		_have_own()
	_own.set_shader_parameter(&"burnt",Vector4(look.albedo_color.r,look.albedo_color.g,look.albedo_color.b,1.0))

# Somebody poses the unit right after building the scene, and that same frame is
# drawn already.
func _enter_tree() -> void:
	_awake = true
	follow.call_deferred()

# For whoever poses it outside `_process` and draws it at once.
func follow() -> void:
	if is_inside_tree():
		_process(0.0)

# The box, seen from there, that holds what is drawn now.
func outline(view: Transform3D) -> AABB:
	if _model == null:
		_find_parts()
	var points := (view*_anchor.global_transform)*(_tips[0] as PackedVector3Array)
	for part in range(1,_tips.size()):
		var node: Node3D = _nodes[part-1]
		if node.is_visible_in_tree() and not (_acting and _standins.any(func(row): return row[1] == part)):
			points.append_array((view*_place(part-1))*(_tips[part] as PackedVector3Array))
	var out := AABB(points[0] if not points.is_empty() else Vector3.ZERO,Vector3.ZERO)
	for point in points:
		out = out.expand(point)
	return out

func _find_parts() -> void:
	_anchor = get_parent() as Node3D
	_model = _anchor
	while not _model.has_meta(&"unit_art") and _model.get_parent() is Node3D:
		_model = _model.get_parent()
	var known := {}
	for path in _paths:
		var node := _anchor.get_node(path) as Node3D
		if _copies.has(_nodes.size()) and not _nodes.has(node):
			_wheels.append([node,PackedFloat32Array()])
		_nodes.append(node)
		while node != _anchor and not known.has(node):
			known[node] = true
			_chain.append(node)
			node = node.get_parent() as Node3D
	for row in _stand:
		_standins.append([_anchor.get_node(row[0]),row[1]])
	var groups := {}
	for row in _worn:
		var coat: StandardMaterial3D = _model.get_node(row[0]).get(row[1])
		_coats.append([coat,row[2],row[3],row[4]])
		if not groups.has(row[5]):
			groups[row[5]] = true
			_leaders.append([coat,Color.BLACK,-1.0,-1.0])
	_rows.resize(_nodes.size()*3)

func _process(_delta: float) -> void:
	if _model == null:
		_find_parts()
	var touched: bool = _model.has_meta(TOUCHED)
	if not (touched or _always or _awake or _acting) or not is_visible_in_tree():
		return
	# Some poses move everything that hangs from the root. The parts are already
	# carried one by one: the body itself stays in its place.
	if transform != Transform3D.IDENTITY:
		transform = Transform3D.IDENTITY
	if not _awake and touched == _acting:
		var same := true
		for i in _chain.size():
			if _chain[i].transform != _seen[i*2] or _chain[i].visible != _seen[i*2+1]:
				same = false
				break
		for row in _wheels:
			same = same and row[0].multimesh.buffer == row[1]
		if same and not _faded():
			return
	_awake = false
	_seen.resize(_chain.size()*2)
	for i in _chain.size():
		_seen[i*2] = _chain[i].transform
		_seen[i*2+1] = _chain[i].visible
	for row in _wheels:
		row[1] = row[0].multimesh.buffer
	if touched != _acting:
		_acting = touched
		for row in _standins:
			row[0].visible = touched
	_carry()

# From where a part was when the mesh was made to where it is now.
func _place(part: int) -> Transform3D:
	var node: Node3D = _nodes[part]
	if not _copies.has(part):
		return node.global_transform*_rests[part]
	return node.global_transform*node.multimesh.get_instance_transform(_copies[part])*_rests[part] if not _blind else _anchor.global_transform

func _carry() -> void:
	if _model == null:
		_find_parts()
	var home: Transform3D = _anchor.global_transform
	if home.basis.determinant() == 0.0:
		_awake = true # Shrunk to nothing: there is nowhere to carry it to.
		return
	home = home.affine_inverse()
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO)
	var moved := false
	for i in _nodes.size():
		var now: Transform3D = home*_place(i) if _nodes[i].is_visible_in_tree() else gone
		moved = moved or not (now.origin.length_squared() < NEAR*NEAR and now.basis.x.distance_squared_to(Vector3.RIGHT) < NEAR*NEAR
			and now.basis.y.distance_squared_to(Vector3.UP) < NEAR*NEAR and now.basis.z.distance_squared_to(Vector3.BACK) < NEAR*NEAR)
		_put(i,now)
	if _acting:
		for row in _standins:
			moved = true
			_put(row[1]-1,gone)
	_dye()
	if not (moved or _burnt or _dyed):
		if _own != null:
			_own = null
			_dress(_paint)
		return
	if _own == null:
		_have_own()
	_own.set_shader_parameter(&"still",not moved)
	if moved:
		_own.set_shader_parameter(&"moves",_rows)

static func _light(coat: StandardMaterial3D) -> float:
	return coat.emission_energy_multiplier if coat.emission_enabled else 0.0

# Whether the code has painted something again since the last time.
func _faded() -> bool:
	for row in _leaders:
		if row[0].albedo_color != row[1] or row[0].roughness != row[2] or _light(row[0]) != row[3]:
			return true
	return false

# The colours of the finishes that the code paints again.
func _dye() -> void:
	if not _faded():
		return
	for row in _leaders:
		row[1] = row[0].albedo_color
		row[2] = row[0].roughness
		row[3] = _light(row[0])
	# Copies: a list is shared with the material it comes from.
	var paints: PackedColorArray = _paint.get_shader_parameter(&"paints").duplicate()
	var finishes: PackedVector4Array = _paint.get_shader_parameter(&"finishes").duplicate()
	var extras: PackedVector4Array = _paint.get_shader_parameter(&"extras").duplicate()
	var other := false
	for row in _coats:
		var coat: StandardMaterial3D = row[0]
		if not paints[row[2]-1].is_equal_approx(coat.albedo_color):
			paints[row[2]-1] = coat.albedo_color
			other = true
		if row[3] > 0 and not paints[row[3]-1].is_equal_approx(coat.emission):
			paints[row[3]-1] = coat.emission
			other = true
		for n in row[1]:
			var finish := Vector4(coat.metallic,coat.roughness,finishes[n].z,finishes[n].w)
			if not finishes[n].is_equal_approx(finish):
				finishes[n] = finish
				other = true
			if row[3] > 0 and not is_equal_approx(extras[n].z,_light(coat)):
				extras[n].z = _light(coat)
				other = true
	if not other and not _dyed:
		return
	_dyed = other
	if _own == null:
		_have_own()
	_own.set_shader_parameter(&"paints",paints)
	_own.set_shader_parameter(&"finishes",finishes)
	_own.set_shader_parameter(&"extras",extras)

func _have_own() -> void:
	_own = ShaderMaterial.new()
	_own.shader = _paint.shader
	for look in LOOKS:
		_own.set_shader_parameter(look,_paint.get_shader_parameter(look))
	_dress(_own)

func _dress(look: ShaderMaterial) -> void:
	material_override = look
	if _shade != null:
		_shade.material_override = look

func _put(part: int, now: Transform3D) -> void:
	_rows[part*3] = Vector4(now.basis.x.x,now.basis.y.x,now.basis.z.x,now.origin.x)
	_rows[part*3+1] = Vector4(now.basis.x.y,now.basis.y.y,now.basis.z.y,now.origin.y)
	_rows[part*3+2] = Vector4(now.basis.x.z,now.basis.y.z,now.basis.z.z,now.origin.z)