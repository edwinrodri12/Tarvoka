extends SceneTree
# Roads and bridges of the board: the parts of neighbouring tiles meet, a block
# of road has no holes, only what is known makes a bridge, and what stands on a
# tile is never covered by its ground.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Roads = preload("res://scripts/ui/BattleRoads3D.gd")
const Sampler = preload("res://scripts/ui/TerrainSurfaceSampler3D.gd")
const Adapter = preload("res://scripts/ui/TerrainVisualMapBridge3D.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const LETTERS := {"~":"water",".":"plain","^":"mountain","=":"road","*":"forest"}
var checks := 0
var failures := 0

func _check(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL "+what)

func _initialize() -> void:
	call_deferred("_run")

func _land(rows: Array) -> Array:
	return rows.map(func(row): return Array(row.split("")).map(func(letter): return LETTERS[letter]))

func _cells(terrain: Array, known: Dictionary = {}, fog: bool = false) -> Dictionary:
	var cells := {}
	for y in range(0,terrain.size(),Adapter.CHUNK_SIDE):
		for x in range(0,terrain[0].size(),Adapter.CHUNK_SIDE):
			for tile in Adapter.collect(terrain,Vector2i(x,y),Vector2i(8,8),known,known,fog)["cells"]:
				cells[tile["cell"]] = tile
	return cells

func _shape(cells: Dictionary, cell: Vector2i, width: float) -> PackedVector2Array:
	var open: int = Roads.arms(cells[cell])
	return Roads.outline(open,Roads.squares(cells,cell,open),width)

# The stretch of one side of the tile that the road takes.
func _side(points: PackedVector2Array, out: Vector2i) -> Vector2:
	var along := Vector2(absi(out.y),absi(out.x))
	var taken := Vector2(INF,-INF)
	for point in points:
		if absf(point.dot(Vector2(out))-Roads.HALF) < 0.0001:
			taken = Vector2(minf(taken.x,point.dot(along)),maxf(taken.y,point.dot(along)))
	return taken

func _run() -> void:
	_check(is_equal_approx(Roads.HALF,Terrain.CELL*0.5) and is_equal_approx(Roads.LIFT,Terrain.ROAD_LIFT),"the board and its roads agree")
	_shapes_are_sound()
	_neighbours_meet()
	_bridges()
	_buildings_stand_clear()
	_nothing_is_told()
	print("%s battle roads: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)

func _shapes_are_sound() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 43
	for open in range(16):
		for square in range(16):
			if range(4).any(func(k): return square & 1 << k and not (open & 1 << k and open & 1 << (k+1)%4)):
				continue
			for width in [Roads.WIDTH,Roads.WIDTH+Roads.SHOULDER,Roads.DECK]:
				var name := "sides %d squares %d width %.2f" % [open,square,width]
				var edge := Roads.outline(open,square,width)
				var turned := 0.0
				var folds := 0
				for i in range(edge.size()):
					var a := edge[i]
					var b := edge[(i+1)%edge.size()]
					_check(maxf(absf(a.x),absf(a.y)) < Roads.HALF+0.0001,name+" stays in its tile")
					_check(a.cross(b) > 0.0,name+" goes around the centre once, clockwise")
					# The ground folds at the diagonals: no triangle may cross one.
					_check((a.x-a.y)*(b.x-b.y) > -0.0001 and (a.x+a.y)*(b.x+b.y) > -0.0001,name+" bends where the ground does")
					turned += a.angle_to(b)
					folds += int(absf(absf(a.x)-absf(a.y)) < 0.0001)
				_check(absf(turned-TAU) < 0.001 and folds >= 4,name+" is closed")
			for fan in [Roads._shapes(open,square)["asphalt"],Roads._shapes(open,square)["shoulder"]]+Roads._shapes(open,square)["lines"]:
				var top := random.randf_range(0.0,0.8)
				var corners := PackedFloat32Array([random.randf(),random.randf(),random.randf(),random.randf()])
				var slope := Vector4(corners[0]-top,corners[1]-top,corners[2]-top,corners[3]-top)
				for i in range(fan[0].size()):
					var place: Vector2 = fan[0][i]
					_check(absf(top+slope.dot(fan[1][i])-Sampler.height(top,corners,place.x,place.y,Roads.HALF)) < 0.0001,"the road lies on the ground")
	# A dash is on the asphalt of its road, never on a junction.
	for open in range(16):
		var sides: int = [0,1,2,3].filter(func(k): return open & 1 << k).size()
		var lines: Array = Roads.dashes(open,0)
		_check(lines.is_empty() == (sides == 0 or sides > 2),"lines of a road with %d sides" % sides)
		for line in lines:
			for spot in line:
				_check(Geometry2D.is_point_in_polygon(spot*0.999,Roads.outline(open,0,Roads.WIDTH)),"a line stays on the road")
	_check(Roads.dashes(3,1).is_empty(),"no lines on a square")
	# The paint of a wide place: on its asphalt, and only where it is wide.
	for open in range(16):
		_check(Roads.yard(open,0).is_empty(),"a narrow road has no yard")
		for square in range(1,16):
			if range(4).any(func(k): return square & 1 << k and not (open & 1 << k and open & 1 << (k+1)%4)):
				continue
			var asphalt := Roads.outline(open,square,Roads.WIDTH)
			for line in Roads.yard(open,square):
				for spot: Vector2 in [line[0],line[1]]:
					_check(Geometry2D.is_point_in_polygon(spot*0.999,asphalt),"paint inside the yard %d %d" % [open,square])
				_check((line[0].x-line[0].y)*(line[1].x-line[1].y) > -0.0001 and (line[0].x+line[0].y)*(line[1].x+line[1].y) > -0.0001,"paint bends where the ground does")
	# An avenue, two tiles wide, has its dashes in the middle and a line on its edge.
	var half := Roads.yard(7,3)
	_check(half.filter(func(line): return line.size() == 3 and is_equal_approx(line[2],0.02)).size() == 3 and half.size() > 3,"an avenue is painted")

func _neighbours_meet() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1943
	for round in range(12):
		var terrain: Array = []
		for y in range(12):
			var row: Array = []
			for x in range(16):
				row.append("road" if random.randf() < 0.35+0.05*round else "plain")
			terrain.append(row)
		var cells := _cells(terrain)
		for cell: Vector2i in cells:
			if cells[cell]["kind"] != "road":
				continue
			for width in [Roads.WIDTH,Roads.WIDTH+Roads.SHOULDER]:
				var mine := _shape(cells,cell,width)
				for out in [Vector2i.RIGHT,Vector2i.DOWN]:
					if cells.get(cell+out,{}).get("kind","") != "road":
						continue
					var here := _side(mine,out)
					var there := _side(_shape(cells,cell+out,width),-out)
					_check(here.is_equal_approx(there) and here.y-here.x > 2.0*width-0.001,"%s and %s meet: %s %s" % [cell,cell+out,here,there])
	# Rows of road side by side: every tile of the middle is asphalt whole.
	var block := _cells(_land(["..........",".====.....",".====.....",".====.....","..........","..........","..........",".........."]))
	for cell in [Vector2i(2,2),Vector2i(3,2)]:
		var area := 0.0
		var edge := _shape(block,cell,Roads.WIDTH)
		for i in range(edge.size()):
			area += edge[i].cross(edge[(i+1)%edge.size()])*0.5
		_check(absf(area-Terrain.CELL*Terrain.CELL) < 0.001,"no hole at %s" % cell)

func _bridges() -> void:
	var rows := ["..~~~.....","==~~~.....","==========","..~~~.....","..~=~.....","..~~~.....","...=......","...=......"]
	var cells := _cells(_land(rows))
	for x in range(10):
		_check(Roads.bridge(cells,Vector2i(x,2)) == (1 if x in [2,3,4] else -1),"row, tile %d" % x)
	_check(Roads.bridge(cells,Vector2i(3,4)) == -1,"an islet of road is not a bridge")
	_check(Roads.bridge(cells,Vector2i(3,6)) == -1,"a road on land is not a bridge")
	var cross := _cells(_land(["..........","...=......","..~=~.....","..~=~.....","...=......","..........","..........",".........."]))
	_check(Roads.bridge(cross,Vector2i(3,2)) == 0 and Roads.bridge(cross,Vector2i(3,3)) == 0,"from north to south")
	for cell in [Vector2i(3,2),Vector2i(3,3)]:
		cross[cell]["building"] = true
		_check(Roads.bridge(cross,cell) == -1,"under a building there is ground")
		cross[cell].erase("building")
	for biome in Biomes.CHOICES:
		var parent := Node3D.new()
		var counts: Dictionary = Terrain._build_chunk(parent,{"origin":Vector2i.ZERO,"tile_count":80,"cells":cross.values()},cross,{},biome,true)
		var chunk := parent.get_child(0)
		_check(counts["roads"] == 4 and counts["land"] == 76 and counts["water"] == 4,"a bridge counts as road and as land")
		_check(chunk.get_child_count() <= 4,"no pieces of its own")
		# The river goes on under the bridge and there is no ground there.
		var ground: PackedVector3Array = chunk.get_node("SueloVisible").mesh.get_faces()
		var sea: PackedVector3Array = chunk.get_node("AguaVisible").mesh.get_faces()
		var spot := Vector2(3,2)*Terrain.CELL+Vector2(0.31,0.17)
		_check(not _covers(ground,spot) and _covers(sea,spot),"%s: water under the bridge" % biome)
		_check(_covers(chunk.get_node("CaminosVisibles").mesh.get_faces(),spot),"%s: asphalt over it" % biome)
		parent.free()
	var dry := Node3D.new()
	var only := _cells(_land(range(8).map(func(_i): return "~~~~~~~~~~")))
	Terrain._build_chunk(dry,{"origin":Vector2i.ZERO,"tile_count":80,"cells":only.values()},only,{},"winter",true)
	_check(dry.get_child(0).get_node_or_null("SueloVisible") == null,"a sector of sea has no ground")
	dry.free()

func _covers(faces: PackedVector3Array, spot: Vector2) -> bool:
	for i in range(0,faces.size(),3):
		if Geometry2D.point_is_inside_triangle(spot,Vector2(faces[i].x,faces[i].z),Vector2(faces[i+1].x,faces[i+1].z),Vector2(faces[i+2].x,faces[i+2].z)):
			return true
	return false

func _battle(rows: Array, sites: Array) -> Dictionary:
	return {"terrain":_land(rows),"units":[],"visual_biome":"desert","economy":{"sites":sites.map(func(pos): return {"kind":"city","pos":pos,"owner":-1})}}

func _buildings_stand_clear() -> void:
	var rows := ["^^^.......","^.^.^^....","^^^.^=....","...====...","....^=....","~.~.......","~~~.......",".........."]
	var places := [Vector2i(1,1),Vector2i(5,3),Vector2i(5,2),Vector2i(1,5),Vector2i(6,6)]
	for biome in Biomes.CHOICES:
		var state := _battle(rows,places)
		state["visual_biome"] = biome
		var scene: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
		var cells: Dictionary = scene.get_meta("public_cells")
		for pos: Vector2i in places:
			_check(cells[pos].has("building"),"%s building at %s" % [biome,pos])
			var floor_y: float = Terrain._site_floor(cells,pos).y
			var paved: float = Roads.LIFT+0.012 if cells[pos]["kind"] == "road" else 0.0
			for x in [-1.2,-0.6,0.0,0.6,1.2]:
				for z in [-1.2,-0.6,0.0,0.6,1.2]:
					_check(Terrain.height_at(cells,pos,x,z)+paved < floor_y-0.01,"%s: the ground covers the floor of the building at %s" % [biome,pos])
		var dunes := scene.get_node_or_null("DunasArena3D") as MeshInstance3D
		_check((dunes != null) == (biome == Biomes.DESERT),"dunes only in the desert: %s" % biome)
		if dunes != null:
			for pos: Vector2i in places:
				_check(not _covers(dunes.mesh.get_faces(),Vector2(pos)*Terrain.CELL),"no dune inside a building")
		scene.free()

# The ground says nothing about what the player has not explored.
func _nothing_is_told() -> void:
	var rows := ["^^^^^^^^^^","^^.^^^^^^^","^^^^^^^^^^","==========","~~~=~~~~~~","...=......","..........",".........."]
	var known := {}
	for y in range(8):
		for x in range(10):
			if x < 2 or y > 2 and x != 2 and Vector2i(x,y) != Vector2i(4,4):
				known[Vector2i(x,y)] = true
	var hidden := _battle(rows,[Vector2i(2,1)])
	var empty := _battle(rows,[])
	var sight := {"explored":known,"visible":known}
	var one: Node3D = Terrain.build(hidden,"",0,false,false,false,false,false,true,sight)
	var other: Node3D = Terrain.build(empty,"",0,false,false,false,false,false,true,sight)
	_check(one.get_meta("public_cells") == other.get_meta("public_cells"),"an unexplored town leaves no trace")
	var cells: Dictionary = one.get_meta("public_cells")
	_check(Roads.bridge(cells,Vector2i(3,4)) == -1,"a river that is not known makes no bridge")
	_check(not cells[Vector2i(3,3)]["roads"]["west"],"nor does the road go on")
	known[Vector2i(4,4)] = true
	known[Vector2i(2,4)] = true
	var clear: Node3D = Terrain.build(empty,"",0,false,false,false,false,false,true,sight)
	_check(Roads.bridge(clear.get_meta("public_cells"),Vector2i(3,4)) == 0,"once both sides are known, it does")
	for scene in [one,other,clear]:
		scene.free()