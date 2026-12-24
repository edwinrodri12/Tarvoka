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
var grid := false
var _hinted: Array[Vector2i] = []
var _hint: Node3D
var _hint_tint := HINT
var _under: Dictionary = {}
var _grid_node: Node3D
var _stroke := false
var _stroke_cell := Vector2i(-1,-1)
var _dragging_view := false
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
	zoom_factor = _whole()
	_update_camera()

func set_zoom_factor(value: float) -> void:
	if not is_finite(value) or value <= 0.0 or not NativeFramebuffer.projection_ready(holder,preview,camera):
		return
	zoom_factor = clampf(value,_whole(),3.5)
	_update_camera()

func show_grid(enabled: bool) -> void:
	grid = enabled
	_draw_grid()

func busy() -> bool:
	return _stroke

func _overlay(old: Node3D, wanted: Array[Vector2i], tint: Color, label: String) -> Node3D:
	if is_instance_valid(old):
		old.free()
	if not is_instance_valid(scene) or wanted.is_empty():
		return null
	var fresh := Node3D.new()
	fresh.name = label
	scene.add_child(fresh)
	_tiles(fresh,wanted,tint,label+"Tiles")
	return fresh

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

func _draw_grid() -> void:
	var dark: Array[Vector2i] = []
	if grid:
		for cell: Vector2i in cells:
			if (cell.x+cell.y)%2 == 0:
				dark.append(cell)
	_grid_node = _overlay(_grid_node,dark,GRID,"EditorGrid")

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
