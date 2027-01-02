extends "res://scripts/ui/CampaignNativeBoard3D.gd"

# The board of the map editor (Edwin, 24-dic: "los mapas que crea el jugador
# deben ser en 3D, como se ven ya en la partida normal"). Same terrain,
# buildings, units, biomes, weather and camera as a match. One finger uses
# the tool, two fingers always move and zoom; with the camera tool or the
# right mouse button one is enough.
signal stroke_began(cell: Vector2i)
signal stroke_moved(cell: Vector2i)
signal stroke_ended
signal stroke_dropped

const HINT := Color(1.0,0.86,0.36,0.50)
const GRID := Color(0.0,0.05,0.10,0.13)

# False while the camera tool is chosen: a finger moves the map.
var drawing := true
# Whoever draws needs to see where each tile begins.
var grid := true
var _hinted: Array[Vector2i] = []
var _hint: Node3D
var _hint_tint := HINT
var _under: Dictionary = {}
var _grid_node: Node3D
var _stroke := false
var _stroke_cell := Vector2i(-1,-1)
var _dragging_view := false
var _fitted := true # Nobody has zoomed in: the whole map is in sight.
# With two fingers the first one may have painted a dot: it is taken back.
const DOT := 14.0

func _ready() -> void:
	super()
	name_units = false
	unit_status.hide() # Nobody is wounded on a drawing.

func show_map(state: Dictionary) -> bool:
	_reset_input()
	var shown: bool = sync_board(state,"",Vector2i(-1,-1),{},{},{},true,0)
	if shown:
		_draw_hint()
		_draw_grid()
	return shown

# Tiles under the tool before the map is drawn again.
# "under" are other tiles waiting to be drawn again, by colour.
func hint(wanted: Array[Vector2i], tint: Color = HINT, under: Dictionary = {}) -> void:
	if wanted == _hinted and tint == _hint_tint and under == _under:
		return
	_hinted = wanted.duplicate()
	_hint_tint = tint
	_under = under.duplicate(true)
	_draw_hint()

# A battle fills the screen and cuts the last rows; whoever draws a map needs
# all of them, up to the corners.
func _whole() -> float:
	if not full_board or not NativeFramebuffer.valid_logical_extent(holder.size):
		return 1.0
	var reach: Vector3 = FullBoard.span(dimensions,holder.size)
	var needed: float = maxf(reach.x/reach.z,reach.y*sin(FullBoard.tilt(dimensions,holder.size)))*1.02
	return minf(1.0,FullBoard.size(dimensions,holder.size)/needed)

func frame_map() -> void:
	super()
	_fitted = true
	zoom_factor = _whole()
	_update_camera()

func set_zoom_factor(value: float) -> void:
	if not is_finite(value) or value <= 0.0 or not NativeFramebuffer.projection_ready(holder,preview,camera):
		return
	zoom_factor = clampf(value,_whole(),3.5)
	_fitted = zoom_factor <= _whole()+0.001
	_update_camera()

# The screen gets its size after the map: until somebody zooms in, the whole
# board stays in sight.
func _resize_target() -> void:
	if _fitted and dimensions.x > 0:
		zoom_factor = _whole()
	super()

func show_grid(enabled: bool) -> void:
	grid = enabled
	_draw_grid()

func busy() -> bool:
	return _stroke


func _tiles(parent: Node3D, wanted: Array, tint: Color, label: String) -> void:
	var known: Array[Vector2i] = []
	for cell: Vector2i in wanted:
		if cells.has(cell):
			known.append(cell)
	Ranges.paint(parent,known,cells,scene,tint,label)

func _draw_hint() -> void:
	if is_instance_valid(_hint):
		_hint.free()
	_hint = null
	if not is_instance_valid(scene) or (_hinted.is_empty() and _under.is_empty()):
		return
	_hint = Node3D.new()
	_hint.name = "EditorHint"
	scene.add_child(_hint)
	for tint: Color in _under:
		_tiles(_hint,_under[tint],tint,"EditorWaiting")
	_tiles(_hint,_hinted,_hint_tint,"EditorHintTiles")

# One flat square on every other tile. It is drawn again with each change of
# the map, so it does not follow the relief: a big map must not wait for it.
func _draw_grid() -> void:
	if is_instance_valid(_grid_node):
		_grid_node.free()
	_grid_node = null
	if not grid or not is_instance_valid(scene) or cells.is_empty():
		return
	var half: float = Terrain.CELL*0.5
	var vertices := PackedVector3Array()
	for cell: Vector2i in cells:
		if (cell.x+cell.y)%2 != 0:
			continue
		var at: Vector3 = Terrain.world_at(cell)
		at.y += Terrain._cell_height(cells[cell])+Ranges.ROAD_CLEARANCE
		var nw := at+Vector3(-half,0,-half)
		var ne := at+Vector3(half,0,-half)
		var se := at+Vector3(half,0,half)
		var sw := at+Vector3(-half,0,half)
		vertices.append_array([nw,ne,se,nw,se,sw])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GRID
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var squares := MeshInstance3D.new()
	squares.name = "EditorGrid"
	squares.mesh = mesh
	squares.material_override = mat
	squares.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(squares)
	_grid_node = squares

func _begin_stroke(point: Vector2) -> void:
	var cell: Vector2i = pick_cell(point)
	if cell.x < 0 or not interactive:
		return
	_stroke = true
	_stroke_cell = cell
	stroke_began.emit(cell)

func _follow_stroke(point: Vector2) -> void:
	if not _stroke:
		return
	var cell: Vector2i = pick_cell(point)
	if cell.x >= 0 and cell != _stroke_cell:
		_stroke_cell = cell
		stroke_moved.emit(cell)

func _close_stroke(keep: bool) -> void:
	if _stroke:
		_stroke = false
		if keep:
			stroke_ended.emit()
		else:
			stroke_dropped.emit()

func _reset_input() -> void:
	super()
	_dragging_view = false
	_close_stroke(false)

func _on_input(event: InputEvent) -> void:
	if not visible or not is_instance_valid(scene) or not NativeFramebuffer.projection_ready(holder,preview,camera):
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		holder.accept_event()
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
		_dragging_view = event.pressed
		_mouse_last = event.position
		holder.accept_event()
		return
	if event is InputEventMouseMotion and _dragging_view:
		_pan_by(event.position-_mouse_last)
		_mouse_last = event.position
		holder.accept_event()
		return
	if not drawing:
		super(event)
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_touch_points[event.index] = event.position
			if _touch_points.size() == 1:
				_touch_origin = event.position
				_touch_suppressed = false
				_begin_stroke(event.position)
			else:
				# A second finger that comes at once means zoom, not paint.
				_close_stroke(_touch_origin.distance_to(_touch_points.values()[0]) > DOT)
				_begin_pinch()
		elif _touch_points.has(event.index):
			_touch_points.erase(event.index)
			if _touch_points.is_empty():
				_close_stroke(not event.canceled)
				_touch_suppressed = false
				_pinch_distance = 0.0
			else:
				_begin_pinch()
		holder.accept_event()
	elif event is InputEventScreenDrag and _touch_points.has(event.index):
		if _touch_points.size() == 1 and not _touch_suppressed:
			_touch_points[event.index] = event.position
			_follow_stroke(event.position)
			holder.accept_event()
		else:
			super(event)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_stroke(event.position)
		else:
			_close_stroke(true)
		holder.accept_event()
	elif event is InputEventMouseMotion and _stroke:
		_follow_stroke(event.position)
		holder.accept_event()
	elif event is InputEventMouseButton:
		super(event)
