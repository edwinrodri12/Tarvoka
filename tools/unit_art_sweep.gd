extends Node

# Which triangles of a unit can be seen from outside, in every pose it takes.
# Each triangle is painted with its own number and photographed from many
# sides; the numbers that never show up are always hidden under others. It is
# as fine as half a pixel of the closest camera of the game.
const VIEWS := 8
const PIXEL := 0.003
const LARGEST := 2048
const MAX_ROWS := 288
# The renderer darkens the darkest tones a little: numbers are written with
# tones that come back all different, and read with what really came back.
const DARKEST := 14
const DIGITS := 240

var _views: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _solid := MeshInstance3D.new()
var _paint := ShaderMaterial.new()
var _digit := PackedInt32Array()
var pictures := 0

func _ready() -> void:
	var world := World3D.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color.BLACK
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	for i in VIEWS:
		var view := SubViewport.new()
		view.world_3d = world
		view.msaa_3d = Viewport.MSAA_DISABLED
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.mesh_lod_threshold = 0.0
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		view.add_child(camera)
		add_child(view)
		_views.append(view)
		_cameras.append(camera)
	_paint.shader = Shader.new()
	_paint.shader.code = """shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform vec4 moves[288];
uniform float lift = 0.0;
void vertex() {
	int part = int(UV2.x + 0.5);
	if (part > 0) {
		vec4 at = vec4(VERTEX, 1.0);
		VERTEX = vec3(dot(moves[part * 3 - 3], at), dot(moves[part * 3 - 2], at), dot(moves[part * 3 - 1], at));
	}
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.z += floor(UV2.y + 0.5) * lift;
	POSITION = PROJECTION_MATRIX * seen;
}
void fragment() {
	ALBEDO = COLOR.rgb;
}
"""
	_solid.material_override = _paint
	_solid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_views[0].add_child(_solid)

static func _tones(number: int) -> Color:
	return Color8(DARKEST+number%DIGITS,DARKEST+(number/DIGITS)%DIGITS,DARKEST+number/DIGITS/DIGITS)

# What comes back of each tone.
func _learn() -> void:
	var points := PackedVector3Array()
	var code := PackedColorArray()
	for d in DIGITS:
		for corner in [Vector3(d,0,0),Vector3(d,8,0),Vector3(d+1,8,0),Vector3(d,0,0),Vector3(d+1,8,0),Vector3(d+1,0,0)]:
			points.append(corner)
			code.append(Color8(DARKEST+d,DARKEST+d,DARKEST+d))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = code
	_solid.mesh = ArrayMesh.new()
	_solid.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_views[0].size = Vector2i(DIGITS,8)
	_cameras[0].size = 8.0
	_cameras[0].near = 0.1
	_cameras[0].far = 10.0
	_cameras[0].transform = Transform3D(Basis.IDENTITY,Vector3(DIGITS*0.5,4,5))
	_views[0].render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := _views[0].get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	_digit.resize(256)
	_digit.fill(-1)
	for d in DIGITS:
		var tone := image.get_pixel(d,4)
		assert(tone.r8 == tone.g8 and tone.r8 == tone.b8 and _digit[tone.r8] < 0)
		_digit[tone.r8] = d

# Directions from the unit to whoever looks: rows of [degrees above the ground, how many].
static func around(rows: Array, turned: float = 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for row in rows:
		for k in row[1]:
			var turn: float = turned+TAU*(k+0.37*out.size())/row[1]
			var up: float = deg_to_rad(row[0])
			out.append(Vector3(cos(up)*cos(turn),sin(up),cos(up)*sin(turn)))
	return out

static func everywhere(count: int, turned: float = 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for k in count:
		var y: float = 1.0-(2.0*k+1.0)/count
		var turn: float = turned+k*2.399963
		out.append(Vector3(sqrt(1.0-y*y)*cos(turn),y,sqrt(1.0-y*y)*sin(turn)))
	return out

# 1 for each triangle that is seen. `part_of` says which part each point goes
# with, and `over` on how many others it lies; `poses` is a list of [where each
# part is, directions to look from]. `size` is how much bigger than its own
# measures it is drawn in the game, `lift` how much nearer the game draws what
# lies on something.
func seen(points: PackedVector3Array, part_of: PackedInt32Array, over: PackedInt32Array, index: PackedInt32Array, poses: Array, size: float, lift: float, dot: float = PIXEL) -> PackedByteArray:
	if _digit.is_empty():
		await _learn()
	_paint.set_shader_parameter("lift",lift/size)
	var count: int = index.size()/3
	var out := PackedByteArray()
	out.resize(count)
	var at := PackedVector3Array()
	var code := PackedColorArray()
	var second := PackedVector2Array()
	at.resize(index.size())
	code.resize(index.size())
	second.resize(index.size())
	var boxes := {}
	for t in count:
		var colour := _tones(t)
		for k in range(t*3,t*3+3):
			var v := index[k]
			at[k] = points[v]
			code[k] = colour
			second[k] = Vector2(part_of[v],over[v])
			boxes[part_of[v]] = boxes[part_of[v]].expand(points[v]) if boxes.has(part_of[v]) else AABB(points[v],Vector3.ZERO)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_COLOR] = code
	arrays[Mesh.ARRAY_TEX_UV2] = second
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_solid.mesh = mesh
	for pose in poses:
		var rows := PackedFloat32Array()
		rows.resize(MAX_ROWS*4)
		var box := AABB()
		var started := false
		for part in boxes:
			var here: Transform3D = pose[0][part-1] if part > 0 else Transform3D.IDENTITY
			if part > 0:
				for r in 3:
					for c in 3:
						rows[(part*3-3+r)*4+c] = here.basis[c][r]
					rows[(part*3-3+r)*4+3] = here.origin[r]
				if here.basis.x == Vector3.ZERO:
					continue
			var its: AABB = here*boxes[part]
			box = box.merge(its) if started else its
			started = true
		if started:
			_solid.custom_aabb = box
			_paint.set_shader_parameter("moves",rows)
			await _look(box,pose[1],size,dot,count,out)
	_solid.mesh = null
	return out

func _look(box: AABB, ways: Array[Vector3], size: float, dot: float, count: int, out: PackedByteArray) -> void:
	var middle := box.get_center()
	var reach: float = maxf(box.size.length(),0.001)
	for first in range(0,ways.size(),VIEWS):
		var used := mini(VIEWS,ways.size()-first)
		for i in used:
			var way: Vector3 = ways[first+i]
			var frame := Basis.looking_at(-way,Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT)
			var half := Vector2.ZERO
			for k in 8:
				var corner: Vector3 = box.get_endpoint(k)-middle
				half = half.max(Vector2(absf(corner.dot(frame.x)),absf(corner.dot(frame.y))))
			half += Vector2.ONE*dot/size
			var pixel: float = maxf(dot/size,2.0*maxf(half.x,half.y)/LARGEST)
			_views[i].size = Vector2i(maxi(16,ceili(2.0*half.x/pixel)),maxi(16,ceili(2.0*half.y/pixel)))
			_cameras[i].size = _views[i].size.y*pixel
			_cameras[i].near = reach*0.01
			_cameras[i].far = reach*3.0
			_cameras[i].transform = Transform3D(frame,middle+way*reach*1.2)
			_views[i].render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		for i in used:
			pictures += 1
			var image := _views[i].get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			var found := image.get_data().to_int32_array()
			found.sort()
			var k := 0
			while k < found.size():
				var tone: int = found[k]
				var low: int = _digit[tone & 255]
				var middle_digit: int = _digit[(tone >> 8) & 255]
				var high: int = _digit[(tone >> 16) & 255]
				if low >= 0 and middle_digit >= 0 and high >= 0:
					var number: int = low+(middle_digit+high*DIGITS)*DIGITS
					if number < count:
						out[number] = 1
				k = found.bsearch(tone,false)