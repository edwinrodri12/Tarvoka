extends SceneTree
# How the fog of war looks (BattleSight3D): what was explored stays drawn and
# goes darker, the mist covers all the rest, and nothing of what is drawn tells
# what lies under it.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Sight = preload("res://scripts/ui/BattleSight3D.gd")
const Woods = preload("res://scripts/ui/BattleWoods3D.gd")
const Mountains = preload("res://scripts/ui/BattleStudioMountain3D.gd")
const Climate = preload("res://scripts/ui/BattleWeather3D.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const LAND := [
	"~~~...^^^...ff..",
	"~~.....^^..fff..",
	"~..f.......ff...",
	"==========......",
	".~~~.....=..^^..",
	".~~~..f..=.^^^..",
	"..~...ff.=..^...",
	"......f..=......",
	"..^^.....=..~~~~",
	".^^^..ff.====~~~",
	"..^...fff....~~~",
	"..........ff...~"]
const LETTERS := {"~":"water",".":"plain","^":"mountain","=":"road","*":"forest","f":"forest"}
const SIZE := Vector2i(16,12)
var checks := 0
var failures := 0

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL "+what)

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	_nothing_is_told()
	_dots()
	_mist_lies_where_it_must()
	_mountains()
	await _changes()
	_buildings()
	_only_exploring_builds()
	_materials()
	_weather()
	print("%s battle sight: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)

func _terrain() -> Array:
	return LAND.map(func(line: String) -> Array: return Array(line.split("")).map(func(letter: String) -> String: return LETTERS[letter]))

func _around(centre: Vector2i, reach: int) -> Dictionary:
	var out := {}
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			if absi(x-centre.x)+absi(y-centre.y) <= reach:
				out[Vector2i(x,y)] = true
	return out

# What was walked and what is seen now: somebody came from the west.
func _sight(at := Vector2i(6,5)) -> Dictionary:
	var explored := _around(at,4)
	explored.merge(_around(Vector2i(2,3),3))
	return {"explored":explored,"visible":_around(at,2)}

func _build(sight: Dictionary, biome := "temperate", high := true, terrain: Array = _terrain(), sites: Array = [], viewer := 0) -> Node3D:
	var state := {"terrain":terrain,"units":[],"visual_biome":biome,"economy":{"sites":sites}}
	return Terrain.build(state,"",viewer,false,false,false,false,false,high,sight)

func _forget() -> void:
	Terrain.clear_chunk_cache()
	Terrain._ground_cache.clear()
	Terrain._weather_sheet = [[],null,0]

func _mist(scene: Node3D) -> Sight:
	return scene.get_node_or_null("NieblaDeGuerra3D")

# All that is drawn, number by number.
func _drawn(scene: Node3D) -> Array:
	var out: Array = []
	for part in scene.find_children("*","GeometryInstance3D",true,false):
		if part is MeshInstance3D and part.mesh != null:
			for i in range(part.mesh.get_surface_count()):
				out.append([String(part.name),part.position,part.mesh.surface_get_arrays(i)])
	out.append(scene.get_meta(Woods.PLANTS)["buffers"] if scene.has_meta(Woods.PLANTS) else [])
	out.append(scene.get_meta("public_cells"))
	return out

func _nothing_is_told() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 43
	for biome in Biomes.CHOICES:
		for high in [true,false]:
			# The second one looks at half a mountain.
			var sight := _sight(Vector2i(6,5) if high else Vector2i(12,8))
			_forget()
			var one := _build(sight,biome,high)
			var drawn := _drawn(one)
			var sheet: Array = Terrain.weather_geometry(one.get_meta("public_cells"),biome,true)["surface"].surface_get_arrays(0)
			# The same with any other thing where nobody has been.
			var other_land := _terrain()
			for y in range(SIZE.y):
				for x in range(SIZE.x):
					if not sight["explored"].has(Vector2i(x,y)):
						other_land[y][x] = ["plain","forest","mountain","road","water"][random.randi_range(0,4)]
			_forget()
			var other := _build(sight,biome,high,other_land,[{"kind":"city","pos":Vector2i(14,2),"owner":1}])
			_check(_drawn(other) == drawn,"%s, high %s: the board tells what is under the mist" % [biome,high])
			_check(Terrain.weather_geometry(other.get_meta("public_cells"),biome,true)["surface"].surface_get_arrays(0) == sheet,"%s: the snow tells what is under the mist" % biome)
			_check(_mist(other).dim == _mist(one).dim and _mist(other).known == _mist(one).known,biome+": the pictures tell it")
			one.free()
			other.free()

# The two pictures: one dot per tile and a row more on each side.
func _dots() -> void:
	var sight := _sight()
	var scene := _build(sight)
	var veil := _mist(scene)
	_check(veil != null and scene.has_meta(Sight.FOG),"a board with fog has mist")
	_check(veil.side == SIZE+Vector2i(2,2) and veil.known.size() == 18*14 and veil.dim.size() == 18*14*4,"size of the pictures")
	for y in range(-1,SIZE.y+1):
		for x in range(-1,SIZE.x+1):
			# Out of the board, as its nearest tile.
			var cell := Vector2i(clampi(x,0,SIZE.x-1),clampi(y,0,SIZE.y-1))
			var dot: int = (y+1)*18+x+1
			var seen: bool = sight["visible"].has(cell)
			if not sight["explored"].has(cell):
				for dy in [-1,0,1]:
					for dx in [-1,0,1]:
						seen = seen or sight["visible"].has(cell+Vector2i(dx,dy))
			_check(veil.known[dot] == (255 if sight["explored"].has(cell) else 0),"explored at %d,%d" % [x,y])
			_check(veil.dim[dot*4+3] == (0 if seen else 255),"light at %d,%d" % [x,y])
	var memory := Color8(veil.dim[0],veil.dim[1],veil.dim[2])
	_check(absf(memory.r-Sight.MEMORY.r)+absf(memory.g-Sight.MEMORY.g)+absf(memory.b-Sight.MEMORY.b) < 0.012,"colour of what is remembered")
	# Every place of the board falls in the middle of its dot.
	for dims in [SIZE,Vector2i(48,36),Vector2i(10,8)]:
		Sight._place(dims)
		for cell in [Vector2i.ZERO,Vector2i(3,5),dims-Vector2i.ONE]:
			var at: Vector3 = Terrain.world_at(cell)
			var spot := Vector2(at.x*Sight._frame.x+Sight._frame.z,at.z*Sight._frame.y+Sight._frame.w)*Vector2(dims+Vector2i(2,2))
			_check(spot.distance_to(Vector2(cell)+Vector2(1.5,1.5)) < 0.001,"%s of %s falls at %s" % [cell,dims,spot])
		for follower in Sight._followers:
			_check(follower.get_shader_parameter("sight_frame") == Sight._frame,"a shader reads the picture of another board")
		for twin in Sight._twins.values():
			_check(is_equal_approx(twin.uv2_scale.x,Sight._frame.x) and is_equal_approx(twin.uv2_offset.y,Sight._frame.w),"a ground reads the picture of another board")
	scene.free()

# Triangles of the sheet of each tile, without the curtains that hang from it.
func _pieces(veil: Sight) -> Dictionary:
	var out := {}
	if veil.mesh == null:
		return out
	var faces: PackedVector3Array = veil.mesh.get_faces()
	for i in range(0,faces.size(),3):
		if absf((faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).y) < 0.0001:
			continue
		var middle: Vector3 = (faces[i]+faces[i+1]+faces[i+2])/(3.0*Terrain.CELL)
		var cell := Vector2i(roundi(middle.x),roundi(middle.z))
		out[cell] = out.get(cell,[])+[[faces[i],faces[i+1],faces[i+2]]]
	return out

func _height(triangles: Array, spot: Vector2) -> float:
	for points: Array in triangles:
		var a := Vector2(points[0].x,points[0].z)
		var b := Vector2(points[1].x,points[1].z)
		var c := Vector2(points[2].x,points[2].z)
		if Geometry2D.point_is_inside_triangle(spot,a,b,c):
			return Plane(points[0],points[1],points[2]).intersects_ray(Vector3(spot.x,20,spot.y),Vector3.DOWN).y
	return -INF

func _mist_lies_where_it_must() -> void:
	for at in [Vector2i(6,5),Vector2i(0,0),Vector2i(12,8)]:
		var sight := _sight(at)
		var scene := _build(sight)
		var cells: Dictionary = scene.get_meta("public_cells")
		var pieces := _pieces(_mist(scene))
		for cell: Vector2i in cells:
			var near := false
			for dy in [-1,0,1]:
				for dx in [-1,0,1]:
					near = near or cells.has(cell+Vector2i(dx,dy)) and not sight["explored"].has(cell+Vector2i(dx,dy))
			_check(pieces.has(cell) == near,"mist at %s: %s" % [cell,not near])
			if not near:
				continue
			var lowest := INF
			for x in [-1.17,-0.61,0.03,0.58,1.16]:
				for z in [-1.15,-0.57,0.02,0.63,1.18]:
					var spot := Vector2(cell)*Terrain.CELL+Vector2(x,z)
					lowest = minf(lowest,_height(pieces[cell],spot)-Terrain.height_at(cells,cell,x,z))
			_check(lowest > 0.06,"the sheet of %s cuts the ground: %.3f" % [cell,lowest])
			# In one piece with the ones beside it.
			for way: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
				if not pieces.has(cell+way):
					continue
				for step in [-0.93,-0.41,0.07,0.52,0.88]:
					var spot: Vector2 = (Vector2(cell)+Vector2(way)*0.5)*Terrain.CELL+Vector2(way.y,way.x)*step
					var gap: float = _height(pieces[cell],spot-Vector2(way)*0.0004)-_height(pieces[cell+way],spot+Vector2(way)*0.0004)
					_check(absf(gap) < 0.01,"the sheet is broken between %s and %s: %.3f" % [cell,cell+way,gap])
		_curtains(_mist(scene),cells,pieces)
		_check(_mist(scene).material_override.shader == Sight.MIST and _mist(scene).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"mist without shadow")
		scene.free()
	# All explored: no sheet at all.
	var clear := _build({"explored":_around(Vector2i(8,6),99),"visible":_around(Vector2i(8,6),3)})
	_check(_mist(clear).mesh == null,"no mist over a board without secrets")
	clear.free()

# Where the sheet leaves the land over a sea that is seen, it hangs to the water.
func _curtains(veil: Sight, cells: Dictionary, pieces: Dictionary) -> void:
	var hung := {}
	var faces: PackedVector3Array = veil.mesh.get_faces()
	for i in range(0,faces.size(),3):
		if absf((faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).y) >= 0.0001:
			continue
		var low := minf(faces[i].y,minf(faces[i+1].y,faces[i+2].y))
		var high := maxf(faces[i].y,maxf(faces[i+1].y,faces[i+2].y))
		var middle := (faces[i].min(faces[i+1]).min(faces[i+2])+faces[i].max(faces[i+1]).max(faces[i+2]))*0.5/Terrain.CELL
		var side := Vector2i(roundi(middle.x*2.0),roundi(middle.z*2.0))
		hung[side] = hung.get(side,0)+1
		_check(is_equal_approx(low,Terrain.WATER_LEVEL) and high > low+0.05,"the curtain at %s goes from %.2f to %.2f" % [side,low,high])
	for cell: Vector2i in pieces:
		if cells[cell]["kind"] == "water":
			continue
		for way: Vector2i in Sight.WAYS:
			var water: bool = cells.has(cell+way) and cells[cell+way]["kind"] == "water"
			_check(hung.get(cell*2+way,0) == (2 if water else 0),"curtain of %s towards %s: %d" % [cell,way,hung.get(cell*2+way,0)])
			hung.erase(cell*2+way)
	_check(hung.is_empty(),"curtains with nothing to hide: %s" % [hung])

# A mountain on the border of the mist stands out of it whole: no ledge where
# the known ends, and the sheet goes over its rock.
func _mountains() -> void:
	for biome in ["temperate","winter"]:
		for high in [true,false]:
			_forget()
			var sight := _sight(Vector2i(12,8))
			var scene := _build(sight,biome,high)
			var cells: Dictionary = scene.get_meta("public_cells")
			var reliefs: Dictionary = scene.get_meta(Mountains.RELIEF)
			var pieces := _pieces(_mist(scene))
			var looked := 0
			for cell: Vector2i in reliefs:
				var steps: int = reliefs[cell]["steps"]
				for way: Vector2i in Sight.WAYS:
					if not cells.has(cell+way) or sight["explored"].has(cell+way):
						continue
					looked += 1
					for points: PackedVector3Array in reliefs[cell]["points"]:
						for point: Vector3 in points:
							var away: float = (Vector2(point.x,point.z)/Terrain.CELL-Vector2(cell)-Vector2(way)*0.5).dot(Vector2(way))
							if absf(away) < 0.001:
								var foot: float = Terrain.height_at(cells,cell,point.x-cell.x*Terrain.CELL,point.z-cell.y*Terrain.CELL)
								_check(absf(point.y-foot) < 0.03,"%s, high %s: a ledge of %.2f in %s towards %s" % [biome,high,point.y-foot,cell,way])
				if not pieces.has(cell):
					continue
				var lowest := INF
				var rock: PackedFloat32Array = Terrain.rocky_ground(cells,cell,reliefs[cell])
				for z in range(steps):
					for x in range(steps):
						# The two triangles of that part of the rock.
						var at: int = z*(steps+1)+x
						var fold: float = (rock[at+1]+rock[at+steps+1])*0.35
						for half: Array in [[0.35,rock[at]],[0.65,rock[at+steps+2]]]:
							var spot: Vector2 = (Vector2(cell)+(Vector2(x,z)+Vector2.ONE*float(half[0]))/steps-Vector2(0.5,0.5))*Terrain.CELL
							lowest = minf(lowest,_height(pieces[cell],spot)-fold-0.3*float(half[1]))
				_check(lowest > 0.06,"%s, high %s: the rock of %s comes through the mist: %.3f" % [biome,high,cell,lowest])
			_check(looked >= 4,"%s: only %d borders with the mist" % [biome,looked])
			scene.free()

func _changes() -> void:
	var here := _sight(Vector2i(6,5))
	var there := _sight(Vector2i(8,5))
	there["explored"].merge(here["explored"])
	await process_frame
	var first := _build(here)
	root.add_child(first)
	_check(Sight._known == _mist(first).known and Sight._dim == _mist(first).dim and not _mist(first).is_processing(),"a battle opens as it is")
	await process_frame
	_check(not _mist(first).is_processing(),"nothing to do while nobody moves")
	# The next board, in the same moment.
	var before := Sight._known.duplicate()
	var second := _build(there)
	root.remove_child(first)
	first.free()
	root.add_child(second)
	var veil := _mist(second)
	_check(Sight._known == before and veil.is_processing() and not veil._changing.is_empty(),"what is uncovered starts under the mist")
	var pieces := _pieces(veil)
	for cell: Vector2i in there["explored"]:
		if not here["explored"].has(cell):
			_check(pieces.has(cell),"mist to clear at %s" % cell)
	var steps := 0
	var last := Sight._known.duplicate()
	while steps < 100:
		steps += 1
		var more := veil.advance(Sight.STEP)
		for dot in range(last.size()):
			if Sight._known[dot] < last[dot]:
				_check(false,"the mist comes back at %d" % dot)
		last = Sight._known.duplicate()
		if not more:
			break
	_check(absf(steps*Sight.STEP-Sight.SECONDS) < 0.1,"it takes %.2f s" % (steps*Sight.STEP))
	_check(Sight._known == veil.known and Sight._dim == veil.dim and not veil.is_processing(),"it ends as it must")
	# What one player sees is never shown to the other, nor to another battle.
	await process_frame
	var turns := [
		["another player",_build(there,"temperate",true,_terrain(),[],1),false],
		["another battle",_build(here),true],
		["another moment",_build(there),true]]
	for turn: Array in turns:
		var now := _mist(turn[1])
		if turn[0] == "another battle":
			# Same viewer as the one that leaves, with less explored.
			var full := _build(there)
			root.remove_child(second)
			second.free()
			root.add_child(full)
			second = full
			await process_frame
		root.remove_child(second)
		second.free()
		if turn[0] == "another moment":
			await process_frame
			await process_frame
		root.add_child(turn[1])
		second = turn[1]
		_check(Sight._known == now.known and Sight._dim == now.dim and now._changing.is_empty() and not now.is_processing(),turn[0]+" starts as it is")
		await process_frame
	root.remove_child(second)
	second.free()
	# Another size, in the same moment.
	var little: Array = _terrain().slice(0,8).map(func(row: Array) -> Array: return row.slice(0,10))
	var small := _build({"explored":_around(Vector2i(4,4),3),"visible":_around(Vector2i(4,4),1)},"temperate",true,little)
	var big := _build(there)
	root.add_child(big)
	root.remove_child(big)
	big.free()
	root.add_child(small)
	_check(Sight._known == _mist(small).known and Sight._side == Vector2i(12,10),"another size starts as it is")
	_check(Sight._known_picture.get_width() == 12 and Sight._dim_picture.get_width() == 48,"size of the pictures of a small board")
	root.remove_child(small)
	small.free()

func _parts(model: Node) -> Array:
	return ([model]+model.find_children("*","GeometryInstance3D",true,false)).filter(func(part: Node) -> bool: return part is GeometryInstance3D)

func _buildings() -> void:
	var sight := _sight()
	var kinds := ["hq","city","factory","armor_plant","airbase","shipyard","drone_center"]
	var places := [Vector2i(2,3),Vector2i(3,2),Vector2i(3,5),Vector2i(4,6),Vector2i(6,8),Vector2i(1,3),Vector2i(6,2)]
	for high in [true,false]:
		for k in range(kinds.size()):
			for here in [true,false]:
				var pos: Vector2i = Vector2i(6,5) if here else places[k]
				var scene := _build(sight,"temperate",high,_terrain(),[{"kind":kinds[k],"pos":pos,"owner":0}])
				var models: Array = scene.get_children().filter(func(node: Node) -> bool: return node.has_meta("battle_cell"))
				if models.is_empty():
					scene.free()
					continue
				_check(sight["explored"].has(pos) and sight["visible"].has(pos) == here and models.size() == 1,"%s at %s" % [kinds[k],pos])
				var parts := _parts(models[0])
				_check(not parts.is_empty() and parts.all(func(part: GeometryInstance3D) -> bool: return (part.material_overlay == null) == here),"%s, seen %s, high %s: light" % [kinds[k],here,high])
				# The parts it changes when the camera comes near.
				root.add_child(scene)
				var other := MeshInstance3D.new()
				var inside := MeshInstance3D.new()
				other.add_child(inside)
				models[0].add_child(other)
				_check((other.material_overlay == null) == here and (inside.material_overlay == null) == here,"%s: parts that come later" % kinds[k])
				scene.free()

# Looking elsewhere builds nothing again; walking, only what is around.
func _only_exploring_builds() -> void:
	for biome in ["desert","winter","archipelago"]:
		_forget()
		var sight := _sight()
		var one := _build(sight,biome)
		var white: Mesh = Terrain.weather_geometry(one.get_meta("public_cells"),biome,true)["surface"]
		var misses: int = Terrain.chunk_cache_misses
		sight["visible"] = _around(Vector2i(3,4),1)
		var other := _build(sight,biome)
		_check(Terrain.chunk_cache_misses == misses,biome+": looking elsewhere builds ground")
		_check(Terrain.weather_geometry(other.get_meta("public_cells"),biome,true)["surface"] == white,biome+": or its snow")
		for label in ["DunasArena3D","BosqueInstanciado3D"]:
			var before := one.get_node_or_null(label)
			var after := other.get_node_or_null(label)
			_check((before == null) == (after == null),biome+": "+label)
			if before is MeshInstance3D:
				_check(before.mesh == after.mesh,"%s: %s is built again" % [biome,label])
		_check(one.get_meta(Woods.PLANTS)["buffers"] == other.get_meta(Woods.PLANTS)["buffers"],biome+": same trees")
		for scene in [one,other]:
			scene.free()
		# A tile more changes its sector and the ones that come within two tiles.
		for step: Array in [[Vector2i(11,5),1],[Vector2i(9,2),2],[Vector2i(9,8),4]]:
			_check(not sight["explored"].has(step[0]),"%s was known" % step[0])
			var farther: Dictionary = sight.duplicate(true)
			farther["explored"][step[0]] = true
			misses = Terrain.chunk_cache_misses
			_build(farther,biome).free()
			_check(Terrain.chunk_cache_misses == misses+step[1],"%s: %s builds %d sectors" % [biome,step[0],Terrain.chunk_cache_misses-misses])

func _materials() -> void:
	_forget()
	var foggy := _build(_sight())
	var open := _build({})
	_check(_mist(open) == null and not open.has_meta(Sight.FOG),"no mist without fog of war")
	for scene: Node3D in [foggy,open]:
		var fog: bool = scene == foggy
		var grounds := 0
		for part: MeshInstance3D in scene.find_children("*Visible*","MeshInstance3D",true,false):
			var paint: StandardMaterial3D = part.material_override
			var arrays: Array = part.mesh.surface_get_arrays(0)
			grounds += 1
			_check(paint.detail_enabled == fog and (arrays[Mesh.ARRAY_TEX_UV2] != null) == fog,"%s with fog %s: picture" % [part.name,fog])
			if fog:
				_check(paint.detail_albedo == Sight._dim_picture and paint.detail_blend_mode == BaseMaterial3D.BLEND_MODE_MUL,"%s darkens" % part.name)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var spots: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
				var right := points.size() == spots.size()
				for i in range(0,points.size(),7):
					right = right and spots[i].is_equal_approx(Vector2(points[i].x,points[i].z))
				_check(right,"%s knows its places" % part.name)
		_check(grounds >= 6,"grounds looked at")
	for biome in ["temperate","winter"]:
		for made in [[Woods._material(biome),Woods._material(biome,true)],[Mountains._material(biome,false),Mountains._material(biome,false,true)],[Mountains._material(biome,true),Mountains._material(biome,true,true)]]:
			_check(made[0].shader != made[1].shader and made[1].get_shader_parameter("sight") == Sight._dim_picture,biome+": rock and leaves read the picture")
			_check(made[0].shader.code.contains("// FOG: ") and not made[1].shader.code.contains("// FOG: ") and made[1].shader.code.contains("\nuniform sampler2D sight"),"its lines are awake")
			_check(made[0].render_priority == made[1].render_priority,"same order")
	_check(Mountains._material("winter",true,true).shader.code.contains("\n\tALPHA = COLOR.a;"),"the rim still fades")
	foggy.free()
	open.free()

func _weather() -> void:
	var sight := _sight()
	for biome in ["winter","desert"]:
		var scene := _build(sight,biome)
		var cells: Dictionary = scene.get_meta("public_cells")
		var made: Dictionary = Terrain.weather_geometry(cells,biome,true)
		var drops := {}
		for origin: Vector3 in made["origins"]:
			drops[Vector2i(roundi(origin.x/Terrain.CELL),roundi(origin.z/Terrain.CELL))] = true
		_check(drops == sight["visible"],biome+": it falls where somebody looks")
		var white := {}
		var faces: PackedVector3Array = made["surface"].get_faces()
		for i in range(0,faces.size(),3):
			var middle: Vector3 = (faces[i]+faces[i+1]+faces[i+2])/(3.0*Terrain.CELL)
			white[Vector2i(roundi(middle.x),roundi(middle.z))] = true
		for cell: Vector2i in cells:
			_check(white.has(cell) == (sight["explored"].has(cell) and cells[cell]["kind"] != "water"),"%s: white ground at %s" % [biome,cell])
		_check(made["surface"].surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] != null and Terrain.weather_geometry(cells,biome)["surface"].surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] == null,"only with fog it reads the picture")
		var climate := Climate.new()
		scene.add_child(climate)
		var sun := DirectionalLight3D.new()
		scene.add_child(sun)
		climate.configure(made["origins"],made["surface"],Environment.new(),sun,Color.BLACK,"snow",Vector2(0,1),false)
		_check(climate._surface_mat.detail_enabled and climate._surface_mat.detail_albedo == Sight._dim_picture,"the snow is remembered darker")
		climate.advance(0.0,false)
		_check(Sight._drift == 1.0 and Sight._light == 1.0,"by day the mist moves")
		climate.advance(0.0,true)
		_check(Sight._drift == 0.0,"and rests while the battery is saved")
		scene.free()