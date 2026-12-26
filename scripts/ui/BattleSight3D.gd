extends MeshInstance3D
class_name TarvokaBattleSight3D

# How the fog of war looks. Wherever the player has been the ground is drawn
# whole, with its roads, woods and mountains: a picture laid over the board
# darkens what nobody of theirs sees now, and this node, a sheet of mist, covers
# what has not been explored. Both have soft edges and change little by little
# when somebody moves. All of it comes from the public tiles of the scene.
# As the ground no longer depends on who is looking, an order that uncovers
# nothing builds no ground again.
const CELL := 2.4
# Scene metadata: a board drawn with fog.
const FOG := "fog_of_war"
# What is left of each colour where nobody looks: darker, and a little colder.
const MEMORY := Color(0.42,0.46,0.54)
const MIST := preload("res://assets/shaders/mist.gdshader")
const Grain = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")
# Over the ground, its roads and its snow, under the units.
const LIFT := 0.10
# How much over the ground BattleStudioMountain3D already lifts its rock.
const ROCK := 0.016
const SEA := -0.17
# How far from the side of the bank its curtain hangs.
const AHEAD := 0.03
const SECONDS := 0.8
const STEP := 0.033
# The corners of a tile, and its sides: each one starts in its own.
const CORNERS := [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]
const WAYS := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
# What is told of each tile while the board is surveyed.
const KNOWN := 1
const SEEN := 2
const CLOUDY := 4

# Only one board is drawn with fog at a time and these belong to it: a dot per
# tile and a row more on each side. `_dim`, four numbers a dot: the colour of
# what is remembered and how much of it there is. `_known`: 255, explored.
static var _dim := PackedByteArray()
static var _known := PackedByteArray()
static var _side := Vector2i.ZERO
static var _viewer := -1
# When the last board with fog went away: the next one of that same moment is
# the same battle after an order, and goes on from there.
static var _left := -1
static var _dim_picture: ImageTexture
static var _known_picture: ImageTexture
# Where each dot falls: scale and place of a point of the world.
static var _frame := Vector4.ZERO
static var _twins: Dictionary = {}
static var _followers: Array[ShaderMaterial] = []
static var _sheet: ShaderMaterial
static var _shade: StandardMaterial3D
static var _light := 1.0
static var _drift := 0.0

var side := Vector2i.ZERO
var viewer := -1
var dim := PackedByteArray()
var known := PackedByteArray()
# What there is around each tile, until the sheet is spread.
var _around := PackedByteArray()
var _changing := PackedInt32Array()
var _elapsed := 0.0

# Explored at some moment: how its ground is, is no secret.
static func explored(tile: Dictionary) -> bool:
	return bool(tile.get("seen",tile.get("details",false))) and str(tile.get("kind","unknown")) != "unknown"

# Before the ground of the scene: tells it that this board has fog.
static func lay(scene: Node3D, cells: Dictionary, dims: Vector2i, of_viewer: int) -> void:
	_place(dims)
	scene.set_meta(FOG,true)
	var veil = new()
	veil.name = "NieblaDeGuerra3D"
	veil.viewer = of_viewer
	veil.side = dims+Vector2i(2,2)
	veil._survey(cells,dims)
	scene.add_child(veil)

# After its ground and its mountains, which the sheet follows: `corner_height`
# and `middle_height` are those of BattleTerrain3D, and `reliefs` what
# BattleStudioMountain3D leaves in RELIEF.
static func spread(scene: Node3D, cells: Dictionary, dims: Vector2i,
		corner_height: Callable, middle_height: Callable, reliefs: Dictionary) -> void:
	var veil = scene.get_node("NieblaDeGuerra3D")
	if not veil._around.is_empty():
		veil._spread(cells,dims,veil._around,corner_height,middle_height,reliefs)
		veil._around = PackedByteArray()

static func _place(dims: Vector2i) -> void:
	var wide := Vector2(dims)+Vector2(2,2)
	var frame := Vector4(1.0/(CELL*wide.x),1.0/(CELL*wide.y),1.5/wide.x,1.5/wide.y)
	if frame == _frame:
		return
	_frame = frame
	for twin: StandardMaterial3D in _twins.values():
		veil(twin)
	for follower: ShaderMaterial in _followers:
		follower.set_shader_parameter("sight_frame",_frame)

static func _pictures() -> void:
	if _dim_picture == null:
		_dim_picture = ImageTexture.create_from_image(Image.create(4,4,false,Image.FORMAT_RGBA8))
		_known_picture = ImageTexture.create_from_image(Image.create(1,1,false,Image.FORMAT_L8))

# Lays the picture over a material of the ground. Its mesh needs lay_out().
static func veil(material: StandardMaterial3D) -> void:
	_pictures()
	material.detail_enabled = true
	material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	material.detail_albedo = _dim_picture
	material.uv2_scale = Vector3(_frame.x,_frame.y,1.0)
	material.uv2_offset = Vector3(_frame.z,_frame.w,0.0)

# The same material for a board with fog. The one of the others does not pay
# for the picture.
static func twin(material: StandardMaterial3D) -> StandardMaterial3D:
	if not _twins.has(material):
		_twins[material] = material.duplicate()
		veil(_twins[material])
	return _twins[material]

# The same for rock and leaves, that bring their own shader: the lines that
# read the picture are asleep in it.
static func awake(shader: Shader) -> Shader:
	var made := Shader.new()
	made.code = shader.code.replace("// FOG: ","")
	return made

static func follow(material: ShaderMaterial) -> void:
	_pictures()
	_followers.append(material)
	material.set_shader_parameter("sight",_dim_picture)
	material.set_shader_parameter("sight_frame",_frame)

# Mesh of the ground of a board with fog: every point knows its place.
static func lay_out(tool: SurfaceTool) -> ArrayMesh:
	var arrays: Array = tool.commit_to_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var places := PackedVector2Array()
	places.resize(points.size())
	for i in range(points.size()):
		places[i] = Vector2(points[i].x,points[i].z)
	arrays[Mesh.ARRAY_TEX_UV2] = places
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# A building or a camp where nobody looks now, as dark as its ground. Also the
# parts it changes for others when the camera comes near.
static func remember(model: Node3D) -> void:
	if model.child_entered_tree.is_connected(_darken):
		return # The one of the last scene.
	_darken(model)
	model.child_entered_tree.connect(_darken)

static func _darken(model: Node) -> void:
	if _shade == null:
		_shade = StandardMaterial3D.new()
		_shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shade.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		_shade.albedo_color = MEMORY
		# Just over the model, so no phone finds both at the same depth.
		_shade.grow = true
		_shade.grow_amount = 0.004
		_shade.render_priority = -10
	for part in [model]+model.find_children("*","GeometryInstance3D",true,false):
		if part is GeometryInstance3D:
			part.material_overlay = _shade

# How much light the mist has and whether it moves.
static func set_weather(light: float, drift: float) -> void:
	if light == _light and drift == _drift:
		return
	_light = light
	_drift = drift
	if _sheet != null:
		_expose()

static func _expose() -> void:
	_sheet.set_shader_parameter("light",_light)
	_sheet.set_shader_parameter("drift",_drift)

# The battle takes the one that tools/bake_ground_pictures.gd kept.
static func mist_picture() -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = 43
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var clouds: Image = noise.get_seamless_image(256,256)
	clouds.generate_mipmaps()
	return clouds

static func _mist() -> ShaderMaterial:
	if _sheet == null:
		_pictures()
		var clouds: Texture2D = Grain.ready_made("mist")
		_sheet = ShaderMaterial.new()
		_sheet.shader = MIST
		_sheet.set_shader_parameter("clouds",clouds if clouds != null else ImageTexture.create_from_image(mist_picture()))
		_sheet.set_shader_parameter("known",_known_picture)
		_sheet.set_shader_parameter("sight_frame",_frame)
		# Over the ground, its snow and the foot of the mountains; under the
		# shadows and the tiles of an order.
		_sheet.render_priority = -7
		_followers.append(_sheet)
		_expose()
	return _sheet

# What this board shows: the two pictures it goes to, and its sheet of mist.
func _survey(cells: Dictionary, dims: Vector2i) -> void:
	var count: int = side.x*side.y
	var marks := PackedByteArray()
	marks.resize(count)
	known = marks.duplicate()
	var before: bool = _side == side and _viewer == viewer
	var clouds := false
	for cell: Vector2i in cells:
		var tile: Dictionary = cells[cell]
		var dot: int = (cell.y+1)*side.x+cell.x+1
		var mark: int = CLOUDY
		if tile["kind"] != "unknown":
			known[dot] = 255
			# Mist too over what is being uncovered since the last order.
			mark = KNOWN|(SEEN if tile["visible"] else 0)|(CLOUDY if before and _known[dot] < 255 else 0)
		marks[dot] = mark
		clouds = clouds or mark >= CLOUDY
	# What there is in each tile or in any of the eight around it.
	var rows := marks.duplicate()
	for dot in range(1,count-1):
		rows[dot] = marks[dot-1]|marks[dot]|marks[dot+1]
	var around := marks.duplicate()
	for dot in range(side.x,count-side.x):
		around[dot] = rows[dot-side.x]|rows[dot]|rows[dot+side.x]
	var picture := Image.create(side.x,side.y,false,Image.FORMAT_RGBA8)
	picture.fill(Color(MEMORY,1.0))
	dim = picture.get_data()
	for y in range(1,dims.y+1):
		for dot in range(y*side.x+1,y*side.x+dims.x+1):
			# What is not known takes the light of what is around, so no visible
			# tile grows dark towards the mist.
			if (marks[dot] if marks[dot]&KNOWN else around[dot])&SEEN:
				dim[dot*4+3] = 0
	# The row more on each side repeats the edge of the board.
	for x in range(side.x):
		var inner: int = clampi(x,1,dims.x)
		_repeat(x,side.x+inner)
		_repeat((side.y-1)*side.x+x,dims.y*side.x+inner)
	for y in range(side.y):
		_repeat(y*side.x,y*side.x+1)
		_repeat(y*side.x+side.x-1,y*side.x+dims.x)
	if clouds:
		_around = around

func _repeat(dot: int, inner: int) -> void:
	known[dot] = known[inner]
	dim[dot*4+3] = dim[inner*4+3]

# The sheet, over the tiles with mist and the ones beside them: flat where
# nothing is known around, and following the very ground on the border, rock
# included, so it never cuts through a slope.
func _spread(cells: Dictionary, dims: Vector2i, around: PackedByteArray,
		corner_height: Callable, middle_height: Callable, reliefs: Dictionary) -> void:
	var wide: int = dims.x+1
	var points := PackedVector3Array()
	points.resize(wide*(dims.y+1))
	for y in range(dims.y+1):
		for x in range(wide):
			points[y*wide+x] = Vector3((x-0.5)*CELL,SEA+LIFT,(y-0.5)*CELL)
	var lifted := PackedByteArray()
	lifted.resize(points.size())
	var indices := PackedInt32Array()
	var curtain := PackedVector3Array()
	var rocky := PackedVector3Array()
	var tiles := 0
	var steps := 0
	for cell: Vector2i in cells:
		var dot: int = (cell.y+1)*side.x+cell.x+1
		var near: int = around[dot]
		if near < CLOUDY:
			continue
		var first: int = cell.y*wide+cell.x
		_hang(cells,cell,corner_height,curtain)
		if near == CLOUDY:
			indices.append_array(PackedInt32Array([first,first+1,first+wide+1,first,first+wide+1,first+wide]))
			continue
		if reliefs.has(cell):
			_climb(cells,cell,reliefs,corner_height,rocky)
			tiles += 1
			steps = reliefs[cell]["steps"]
			continue
		var corners := PackedInt32Array([first,first+1,first+wide+1,first+wide])
		var sum := 0.0
		for corner in corners:
			if lifted[corner] == 0:
				lifted[corner] = 1
				points[corner].y = LIFT+float(corner_height.call(cells,Vector2i(corner%wide,corner/wide)))
			sum += points[corner].y
		var tile: Dictionary = cells[cell]
		var middle: int = points.size()
		points.append(Vector3(cell.x*CELL,LIFT+float(middle_height.call(tile)) if tile["kind"] != "unknown" else sum*0.25,cell.y*CELL))
		indices.append_array(PackedInt32Array([corners[0],corners[1],middle,corners[1],corners[2],middle,corners[2],corners[3],middle,corners[3],corners[0],middle]))
	var spread := ArrayMesh.new()
	for part: Array in [[points,indices],[rocky,_fold(tiles,steps)],[curtain,null]]:
		if part[0].is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = part[0]
		arrays[Mesh.ARRAY_INDEX] = part[1]
		spread.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh = spread
	material_override = _mist()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Beside the land the sheet is high over the water. A curtain on the border hides
# that there is nothing under it, and covers the side of the bank as well.
static func _hang(cells: Dictionary, cell: Vector2i, corner_height: Callable, curtain: PackedVector3Array) -> void:
	if cells[cell]["kind"] == "water":
		return
	for way in range(4):
		var beside: Vector2i = cell+WAYS[way]
		if not cells.has(beside) or cells[beside]["kind"] != "water":
			continue
		var ends := PackedVector3Array()
		for corner: Vector2i in [cell+CORNERS[way],cell+CORNERS[(way+1)%4]]:
			ends.append(Vector3((corner.x-0.5)*CELL+WAYS[way].x*AHEAD,LIFT+float(corner_height.call(cells,corner)),(corner.y-0.5)*CELL+WAYS[way].y*AHEAD))
		var feet := PackedVector3Array([Vector3(ends[0].x,SEA,ends[0].z),Vector3(ends[1].x,SEA,ends[1].z)])
		curtain.append_array(PackedVector3Array([ends[0],ends[1],feet[1],ends[0],feet[1],feet[0]]))

# The sheet over a tile with rock, point by point as the rock is, so it never
# comes through. It joins the ones beside it that have none as they are:
# straight from corner to corner.
static func _climb(cells: Dictionary, cell: Vector2i, reliefs: Dictionary, corner_height: Callable, points: PackedVector3Array) -> void:
	var steps: int = reliefs[cell]["steps"]
	var wide: int = steps+1
	var start: int = points.size()
	points.append_array(_over(cell,reliefs[cell]))
	for corner in range(4):
		var one: Vector2i = cell+WAYS[corner]
		var other: Vector2i = cell+WAYS[(corner+3)%4]
		if not (reliefs.has(one) and reliefs.has(other) and reliefs.has(one+other-cell)):
			var at: Vector2i = CORNERS[corner]*steps
			points[start+at.y*wide+at.x].y = LIFT+float(corner_height.call(cells,cell+CORNERS[corner]))
	for way in range(4):
		if reliefs.has(cell+WAYS[way]):
			continue
		var from: Vector2i = CORNERS[way]*steps
		var to: Vector2i = CORNERS[(way+1)%4]*steps
		var along: Vector2i = (to-from)/steps
		var first: float = points[start+from.y*wide+from.x].y
		var last: float = points[start+to.y*wide+to.x].y
		for step in range(1,steps):
			var at: Vector2i = from+along*step
			points[start+at.y*wide+at.x].y = lerpf(first,last,float(step)/steps)

# Kept with the relief.
static func _over(cell: Vector2i, relief: Dictionary) -> PackedVector3Array:
	if relief.has("over"):
		return relief["over"]
	var rock: PackedFloat32Array = relief["lattice"]
	var steps: int = relief["steps"]
	var over := PackedVector3Array()
	for row in range(steps+1):
		for col in range(steps+1):
			over.append(Vector3((cell.x+float(col)/steps-0.5)*CELL,LIFT-ROCK+rock[(row+1)*(steps+3)+col+1],(cell.y+float(row)/steps-0.5)*CELL))
	relief["over"] = over
	return over

# The triangles of so many of those tiles, folded as the rock is.
static var _folds := PackedInt32Array()
static var _folded := 0
static func _fold(tiles: int, steps: int) -> PackedInt32Array:
	if _folded != steps:
		_folded = steps
		_folds.clear()
	var wide: int = steps+1
	var each: int = steps*steps*6
	while _folds.size() < tiles*each:
		var start: int = _folds.size()/each*wide*wide
		for row in range(steps):
			for col in range(steps):
				var here: int = start+row*wide+col
				_folds.append_array(PackedInt32Array([here,here+1,here+wide,here+1,here+wide+1,here+wide]))
	return _folds.slice(0,tiles*each)
func _enter_tree() -> void:
	# The other player's board, or another battle, starts as it is: what one of
	# them sees is never shown to the other, not even while it fades.
	var goes_on: bool = _left == Engine.get_process_frames() and _side == side and _viewer == viewer
	_side = side
	_viewer = viewer
	_changing.clear()
	if goes_on:
		for dot in range(known.size()):
			if _known[dot] > known[dot]: # Nobody forgets: it is another battle.
				goes_on = false
				break
			if _known[dot] != known[dot] or _dim[dot*4+3] != dim[dot*4+3]:
				_changing.append(dot)
	if not goes_on:
		_changing.clear()
		_dim = dim.duplicate()
		_known = known.duplicate()
	set_process(not _changing.is_empty())
	_paint()

func _ready() -> void:
	set_process(not _changing.is_empty())

func _exit_tree() -> void:
	_left = Engine.get_process_frames()

func _process(delta: float) -> void:
	# Building the board takes a while: that wait is no part of the change.
	_elapsed += minf(delta,STEP*2.0)
	if _elapsed >= STEP:
		advance(_elapsed)
		_elapsed = 0.0

# One step of the change; true while there is some left.
func advance(delta: float) -> bool:
	var most: int = maxi(1,roundi(255.0*delta/SECONDS))
	var left := PackedInt32Array()
	for dot in _changing:
		var shade: int = _dim[dot*4+3]
		var clear: int = _known[dot]
		shade += clampi(dim[dot*4+3]-shade,-most,most)
		clear += clampi(known[dot]-clear,-most,most)
		_dim[dot*4+3] = shade
		_known[dot] = clear
		if shade != dim[dot*4+3] or clear != known[dot]:
			left.append(dot)
	_changing = left
	_paint()
	set_process(not left.is_empty())
	return not left.is_empty()

static func _paint() -> void:
	_pictures()
	# Flat inside each tile and soft in a quarter of it on each side of a border.
	var soft := Image.create_from_data(_side.x,_side.y,false,Image.FORMAT_RGBA8,_dim)
	soft.resize(_side.x*2,_side.y*2,Image.INTERPOLATE_NEAREST)
	soft.resize(_side.x*4,_side.y*4,Image.INTERPOLATE_BILINEAR)
	_show(_dim_picture,soft)
	_show(_known_picture,Image.create_from_data(_side.x,_side.y,false,Image.FORMAT_L8,_known))

static func _show(picture: ImageTexture, image: Image) -> void:
	if picture.get_width() == image.get_width() and picture.get_height() == image.get_height():
		picture.update(image)
	else:
		picture.set_image(image)