extends RefCounted

# A short film of the map where the mission will be played, with the camera of
# its own board (CampaignNativeBoard3D) among the troops instead of over them:
# the land, the places of the orders and the units arriving at their tiles.
# Nothing is built for it and nothing of it stays: stop() leaves the board as
# it was. Presentation only; no rule knows about it.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const FullBoard = preload("res://scripts/ui/FullBoardCamera.gd")
const Timeline = preload("res://scripts/ui/ActionTimeline.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Landmarks = preload("res://scripts/ui/MissionLandmarks3D.gd")
const FIELD_OF_VIEW := 34.0
# The land that goes on around the map, until the haze covers it.
const BEYOND := 90.0
const HAZE := 42.0
# Over the plain, which lies higher than the sea.
const AIR := Terrain.EDGE_HEIGHT+0.03
# Tiles between the edge of the map and what the camera looks at.
const MARGIN := 3.0
# The last tiles that the troops cover in front of the camera.
const MARCH := 3

var takes: Array[Dictionary] = []
var _board: Control
var _scene: Node3D
var _length := 0.0
var _now := -1
var _background := Color.BLACK
# Where everybody looked before walking for the film.
var _headings := {}
var _land: Node3D

# Something to be seen: the map is up and the player has troops on it.
static func possible(board: Control) -> bool:
	return is_instance_valid(board) and board.is_visible_in_tree() and is_instance_valid(board.scene) and not board._battery_saver and not _own(board).is_empty()

static func _own(board: Control) -> Array:
	return board._saved_field.get("units",[]).filter(func(unit): return int(unit.get("faction",-1)) == 0 and int(unit.get("hp",0)) > 0 and board.cells.has(unit["pos"]))

# "hero" is the unit that the chapter brings, when it brings one.
func _init(board: Control, seconds: float, hero: String = "") -> void:
	_board = board
	_scene = board.scene
	_length = maxf(seconds,6.0)
	var own: Array = _own(board)
	var star: Dictionary = own[0]
	for unit in own:
		if unit.get("role","") == hero:
			star = unit
	var home: Vector2i = star["pos"]
	var goals: Array[Vector2i] = _goals(home)
	var last: Vector2i = goals[-1]
	var way: float = atan2(float(last.x-home.x),float(last.y-home.y))
	var wide: float = clampf(Vector2(last-home).length()*1.5,13.0,24.0)*Terrain.CELL*0.62
	# Each take: from, to (what is looked at), the distance, the height of the
	# camera as an angle, and where it looks, all at the start and at the end.
	_take(0.30,_at(last),_at(home).lerp(_at(last),0.45),wide,wide*0.86,44.0,38.0,way-0.32,way-0.05)
	for i in goals.size():
		_take(0.34/goals.size(),_at(goals[i]),_at(goals[i]),15.5,12.5,36.0,31.0,way+0.35-0.9*i,way+0.75-0.9*i)
		takes[-1]["name"] = str(board._marked.get(goals[i],""))
		takes[-1]["spot"] = Terrain.world_at(goals[i])+Vector3.UP*Terrain.model_surface_y(board.cells,goals[i])
	# A star that flies is looked at where it is, not where its shadow falls.
	var aloft: float = 0.0
	var model: Node3D = _scene.get_node_or_null(NodePath("Unidad3D_"+str(star["id"])))
	if model != null and Domains.domain(star) == Domains.AIR:
		aloft = maxf(0.0,model.position.y-_at(home).y)
	_take(0.36,_at(home).lerp(_at(last),0.06)+Vector3.UP*aloft,_at(home)+Vector3.UP*aloft,11.5+aloft,8.5+aloft,27.0,24.0,way-0.95,way-0.55)
	_headings = board.motion._headings.duplicate(true)
	_march(own,star,(1.0-0.36)*_length)
	_dress(true)

func _take(part: float, from: Vector3, to: Vector3, far: float, near: float, high: float, low: float, turn: float, turned: float) -> void:
	takes.append({"part":part,"from":from,"to":to,"far":far,"near":near,"high":deg_to_rad(high),"low":deg_to_rad(low),"turn":turn,"turned":turned})

# Up to two of the places that the briefing names, the nearest one first.
func _goals(home: Vector2i) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for cell: Vector2i in _board._marked:
		if maxi(absi(cell.x-home.x),absi(cell.y-home.y)) > 2:
			found.append(cell)
	if found.is_empty():
		for unit in _board._saved_field.get("units",[]):
			if int(unit.get("faction",-1)) != 0 and int(unit.get("hp",0)) > 0 and _scene.has_node(NodePath("Unidad3D_"+str(unit["id"]))):
				found.append(unit["pos"])
	if found.is_empty():
		found.append(_board.dimensions/2 if home != _board.dimensions/2 else home+Vector2i.RIGHT)
	found.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a-home).length_squared() < (b-home).length_squared())
	if found.size() > 2:
		found = [found[0],found[-1]]
	return found

func _at(cell: Vector2i) -> Vector3:
	var dims: Vector2i = _board.dimensions
	var inside := Vector2(cell).clamp(Vector2.ONE*MARGIN,(Vector2(dims)-Vector2.ONE*(MARGIN+1.0)).max(Vector2.ONE*MARGIN))
	return Vector3(inside.x*Terrain.CELL,Terrain.model_surface_y(_board.cells,cell)+0.5,inside.y*Terrain.CELL)

# The troops come in while the camera waits for them, those of the chapter first.
func _march(own: Array, star: Dictionary, start: float) -> void:
	var taken := {}
	for unit in _board._saved_field["units"]:
		taken[unit["pos"]] = true
	var order: Array = [star]+own.filter(func(unit): return unit != star)
	for i in order.size():
		var unit: Dictionary = order[i]
		var path: Array[Vector2i] = _way_in(unit,taken)
		if path.size() < 2:
			continue
		for cell in path:
			taken[cell] = true
		_board.actions.motion_effects.append({"id":str(unit["id"]),"from":path[0],"to":path[-1],"path":path,
			"duration":Timeline.walk(path.size()-1,true)*1.35,"elapsed":-start-0.35*i,"viewer":0,"side":0,
			"role":unit["role"],"ai":false,"enters":false,"boards":false})

# In a straight line to its tile, from the side where its own border is.
func _way_in(unit: Dictionary, taken: Dictionary) -> Array[Vector2i]:
	var home: Vector2i = unit["pos"]
	var dims: Vector2i = _board.dimensions
	var terrain: Array = _board._saved_field["terrain"]
	var sides: Array[Vector2i] = [Vector2i.LEFT if home.x*2 < dims.x else Vector2i.RIGHT,Vector2i.UP if home.y*2 < dims.y else Vector2i.DOWN]
	var best: Array[Vector2i] = [home]
	for side in sides:
		var path: Array[Vector2i] = [home]
		for i in range(1,MARCH+1):
			var cell: Vector2i = home+side*i
			if not _board.cells.has(cell) or taken.has(cell) or Rules.movement_cost_for(str(terrain[cell.y][cell.x]),Domains.domain(unit)) <= 0 or str(terrain[cell.y][cell.x]) == "mountain":
				break
			path.push_front(cell)
		if path.size() > best.size():
			best = path
	return best

# The map ends; the country does not. The sea goes on where the border of the
# map is water. With fog of war the dark of what is unknown is enough.
func _surround() -> void:
	var dims: Vector2i = _board.dimensions
	var terrain: Array = _board._saved_field["terrain"]
	var biome: String = Biomes.from_state(_board._saved_field)
	var low := -Vector2.ONE*Terrain.CELL*0.5
	var high := Vector2(dims)*Terrain.CELL+low
	var inner: Array[Vector2] = [low,Vector2(high.x,low.y),high,Vector2(low.x,high.y)]
	var outer: Array[Vector2] = [low-Vector2.ONE*BEYOND,Vector2(high.x+BEYOND,low.y-BEYOND),high+Vector2.ONE*BEYOND,Vector2(low.x-BEYOND,high.y+BEYOND)]
	var borders: Array = [range(dims.x).map(func(x): return Vector2i(x,0)),range(dims.y).map(func(y): return Vector2i(dims.x-1,y)),
		range(dims.x).map(func(x): return Vector2i(x,dims.y-1)),range(dims.y).map(func(y): return Vector2i(0,y))]
	_land = Node3D.new()
	_land.name = "TierraDeAlrededor"
	for side in 4:
		var wet: bool = borders[side].filter(func(cell): return str(terrain[cell.y][cell.x]) == "water").size()*2 > borders[side].size()
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		tool.set_color(Terrain._tint({"kind":"water" if wet else "plain"},biome))
		var next: int = (side+1)%4
		for point: Vector2 in [outer[side],outer[next],inner[next],outer[side],inner[next],inner[side]]:
			tool.set_uv(point*0.06)
			tool.add_vertex(Vector3(point.x,Terrain._cell_height({"kind":"water" if wet else "plain"})-(0.01 if wet else 0.05),point.y))
		var sheet := MeshInstance3D.new()
		sheet.mesh = tool.commit()
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if wet and _scene.has_meta("water_material_v40"):
			sheet.material_override = _scene.get_meta("water_material_v40")
		else:
			var style: String = "sand" if biome == Biomes.DESERT else "pavement" if biome == Biomes.URBAN else "soil"
			sheet.material_override = Terrain._look("water" if wet else style,true,biome if style == "soil" and not wet else "")
		_land.add_child(sheet)
	_land.add_child(_air(low,high))
	_scene.add_child(_land)

# The haze lies over that land, not in the engine: its fog would need a second
# version of every material of the map, and a stop to prepare them.
func _air(low: Vector2, high: Vector2) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = [[0.0,0.0],[12.0,0.35],[HAZE,1.0],[BEYOND,1.0]]
	for ring in rings.size()-1:
		for side in 4:
			for corner: Array in [[ring+1,side],[ring+1,side+1],[ring,side+1],[ring+1,side],[ring,side+1],[ring,side]]:
				var out: float = rings[corner[0]][0]
				var right: bool = corner[1]%4 in [1,2]
				var down: bool = corner[1]%4 in [2,3]
				tool.set_color(Color(_haze(),rings[corner[0]][1]))
				tool.add_vertex(Vector3(high.x+out if right else low.x-out,AIR,high.y+out if down else low.y-out))
	var air := MeshInstance3D.new()
	air.mesh = tool.commit()
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	air.material_override = look
	return air

# The air in the distance.
func _haze() -> Color:
	if _scene.has_meta(Terrain.Sight.FOG):
		return Color("#1f2938") # That of its clouds.
	if _board._night:
		return Color("#0f1a2b")
	match Weather.from_state(_board._saved_field):
		Weather.RAIN: return Color("#7f8d96")
		Weather.SNOW: return Color("#c2ced6")
	match Biomes.from_state(_board._saved_field):
		Biomes.DESERT,Biomes.CANYON: return Color("#d2b893")
		Biomes.WINTER: return Color("#c2ced6")
		Biomes.URBAN: return Color("#a3adb3")
	return Color("#a5bfca")

func _dress(filming: bool) -> void:
	var camera: Camera3D = _board.camera
	var env: Environment = (_board.preview.get_node("CampaignWorld") as WorldEnvironment).environment
	FullBoard.apply(_scene,_board.full_board and not filming)
	_board.feedback.transform = _scene.transform
	_board._climate.void_color = _haze() if filming else FullBoard.VOID if _board.full_board else Color.TRANSPARENT
	if is_instance_valid(_board.annotations):
		_board.annotations.visible = not filming
	if filming:
		if not _scene.has_meta(Terrain.Sight.FOG):
			_surround()
		_background = env.background_color
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = FIELD_OF_VIEW
		env.background_color = _haze()
	else:
		if is_instance_valid(_land):
			_land.free()
		env.background_color = _background
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_board._update_camera()

func alive() -> bool:
	return is_instance_valid(_board) and is_instance_valid(_scene) and _board.scene == _scene

# Where the camera is at this moment of the film.
func show_at(seconds: float) -> void:
	if not alive():
		return
	var left: float = clampf(seconds/_length,0.0,1.0)
	var index := 0
	while index < takes.size()-1 and left > takes[index]["part"]:
		left -= takes[index]["part"]
		index += 1
	var take: Dictionary = takes[index]
	if index != _now: # Behind the blink: the signs face whoever looks at them.
		_face((take["turn"]+take["turned"])*0.5+PI)
	_now = index
	var along: float = clampf(left/take["part"],0.0,1.0)
	# It never stops, and it starts and ends softly.
	var soft: float = lerpf(along,smoothstep(0.0,1.0,along),0.5)
	var look: Vector3 = take["from"].lerp(take["to"],soft)
	var away: float = lerpf(take["far"],take["near"],soft)
	var high: float = lerpf(take["high"],take["low"],soft)
	var turn: float = lerpf(take["turn"],take["turned"],soft)
	var camera: Camera3D = _board.camera
	camera.position = look-Vector3(sin(turn)*cos(high),-sin(high),cos(turn)*cos(high))*away
	camera.look_at(look,Vector3.UP)

func _face(heading: float) -> void:
	if is_instance_valid(_board.landmarks):
		Landmarks.place(_board.landmarks,_board.cells,heading)

# The place that this take is about, where it is seen: [name, point from 0 to 1,
# how much of it is there]. Empty when there is none.
func sign_at(seconds: float) -> Array:
	if not alive() or _now < 0 or takes[_now].get("name","").is_empty():
		return []
	var from := 0.0
	for i in _now:
		from += takes[i]["part"]*_length
	var age: float = seconds-from
	var left: float = takes[_now]["part"]*_length-age
	return [takes[_now]["name"],_board.camera.unproject_position(_scene.transform*takes[_now]["spot"])/Vector2(_board.preview.size),
		clampf(minf(age-0.3,left-0.1)/0.3,0.0,1.0)]

# How dark the picture is: a blink between one take and the next.
func cut(seconds: float) -> float:
	var at := 0.0
	var dark := 0.0
	for i in takes.size()-1:
		at += takes[i]["part"]*_length
		dark = maxf(dark,1.0-absf(seconds-at)/0.22)
	return clampf(dark,0.0,1.0)

func picture() -> Texture2D:
	return _board.preview.get_texture() if alive() else null

func stop() -> void:
	if alive():
		_board.actions.motion_effects.clear()
		_board.motion._headings = _headings
		_dress(false)
		_face(_board._heading())
	_board = null
	_scene = null