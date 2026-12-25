extends SceneTree
# Woods of the battle (BattleWoods3D): every biome has its own, they stand on the
# ground, make room for whoever is drawn there and never tell of anybody hidden.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Woods = preload("res://scripts/ui/BattleWoods3D.gd")
const Ranges = preload("res://scripts/ui/BattleRanges3D.gd")
const Climate = preload("res://scripts/ui/BattleWeather3D.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Sampler = preload("res://scripts/ui/TerrainSurfaceSampler3D.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const LAND := [
	"fff.....ff......",
	".fff...ffff.....",
	".fffff..ff......",
	"..ff.f...M......",
	"....f....MM..f..",
	".............ff.",
	"..rrrrrrrr....f.",
	"..f......r......",
	".fff..f..r..www.",
	"..f......r..www.",
	"......ff....www.",
	"......ff......ff"]
const KINDS := {".":"plain","f":"forest","r":"road","w":"water","M":"mountain"}
var checks := 0
var failures := 0

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",what)

func _initialize() -> void:
	_go.call_deferred()

func _terrain() -> Array:
	return LAND.map(func(line: String) -> Array: return Array(line.split("")).map(func(letter: String) -> String: return KINDS[letter]))

func _state(biome: String, units: Array, fog: bool = false) -> Dictionary:
	var state: Dictionary = Session.start(units,_terrain(),0,fog,false,false,true)
	state["visual_biome"] = biome
	return state

func _go() -> void:
	_species()
	_layouts()
	await _room()
	await _marks()
	_weather()
	await _detail()
	print("%s battle woods: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures > 0 else 0)

func _species() -> void:
	var looks: Dictionary = {}
	for biome in Biomes.CHOICES:
		_check(Woods.GROWTH.has(biome),"no wood for "+biome)
		looks[str(Woods.GROWTH[biome])] = true
	_check(looks.size() == 9,"two biomes share their wood")
	for kind: String in Woods.TINTS:
		var before := 1000000
		for level in [Woods.NEAR,Woods.AFAR,Woods.TINY]:
			var made: ArrayMesh = Woods.mesh(kind,level)
			_check(made == Woods.mesh(kind,level),kind+" is made twice")
			var arrays: Array = made.surface_get_arrays(0)
			var triangles: int = arrays[Mesh.ARRAY_INDEX].size()/3
			_check(triangles < before and triangles <= [340,160,64][level],"%s has %d triangles at %d" % [kind,triangles,level])
			before = triangles
			var low := INF
			var high := -INF
			var wide := 0.0
			var brightest := 0.0
			for i in range(arrays[Mesh.ARRAY_VERTEX].size()):
				var point: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
				low = minf(low,point.y)
				high = maxf(high,point.y)
				wide = maxf(wide,Vector2(point.x,point.z).length())
				brightest = maxf(brightest,arrays[Mesh.ARRAY_COLOR][i].get_luminance())
				if not is_equal_approx(arrays[Mesh.ARRAY_NORMAL][i].length(),1.0):
					_check(false,kind+" has a normal of another length")
					break
			_check(low > -0.25 and low < (0.20 if kind == "fir" else 0.12),"%s starts at %.2f" % [kind,low])
			_check(high > 0.2 and high < 1.85,"%s is %.2f high" % [kind,high])
			_check(wide < 1.25,"%s is %.2f wide" % [kind,wide])
			_check(brightest < 0.75,"%s is nearly white" % kind)

func _cells(scene: Node3D) -> Dictionary:
	return scene.get_meta("public_cells")

func _layouts() -> void:
	var units: Array = [Roles.make_unit("A",0,Vector2i(6,6),"line"),Roles.make_unit("B",1,Vector2i(15,3),"line")]
	var forests := 0
	for line: String in LAND:
		forests += line.count("f")
	for biome in Biomes.CHOICES:
		var laid: Array = []
		for high in [true,false]:
			Terrain._ground_cache.clear()
			Woods._grown.clear()
			var scene: Node3D = Terrain.build(_state(biome,units),"",0,false,false,false,false,false,high)
			var stats: Dictionary = scene.get_meta("render_stats")
			var woods: Dictionary = scene.get_meta(Woods.PLANTS)
			var each: int = Woods.PARK.size() if biome == Biomes.URBAN else Woods.PLACES.size()
			_check(woods["tiles"].size() == forests and stats["trees"] == forests*each,"%s: %d plants in %d tiles" % [biome,stats["trees"],woods["tiles"].size()])
			_check(stats["wood_batches"] == woods["groups"].size() and woods["groups"].size() == woods["buffers"].size(),biome+": draws")
			laid.append(woods["buffers"])
			var cells: Dictionary = _cells(scene)
			var known: Array = []
			for group: PackedFloat32Array in woods["buffers"]:
				known.append(PackedByteArray())
				known[-1].resize(group.size()/Woods.FLOATS)
			for cell: Vector2i in woods["tiles"]:
				var starts: PackedInt32Array = woods["tiles"][cell][1]
				for plant: Array in woods["tiles"][cell][0]:
					var group: int = starts[plant[0]*2]
					var index: int = starts[plant[0]*2+1]+plant[1]
					known[group][index] += 1
					var from: int = index*Woods.FLOATS
					var buffer: PackedFloat32Array = woods["buffers"][group]
					var foot := Vector3(buffer[from+3],buffer[from+7],buffer[from+11])
					var here: Vector3 = foot-Terrain.world_at(cell)
					if absf(here.x) > Terrain.CELL*0.52 or absf(here.z) > Terrain.CELL*0.52:
						_check(false,"%s: a plant of %s stands in another tile" % [biome,cell])
					if absf(foot.y-Terrain.height_at(cells,cell,here.x,here.z)) > 0.001:
						_check(false,"%s: a plant of %s floats" % [biome,cell])
					if not woods["groups"][group].multimesh.custom_aabb.has_point(foot):
						_check(false,"%s: a plant of %s is out of its box" % [biome,cell])
			_check(known.all(func(seen: PackedByteArray) -> bool: return seen.count(1) == seen.size()),biome+": a plant without tile or with two")
			for i in range(woods["groups"].size()):
				var draw: MultiMeshInstance3D = woods["groups"][i]
				_check(draw.multimesh.instance_count*Woods.FLOATS == woods["buffers"][i].size(),biome+": plants not drawn")
				_check(draw.multimesh.mesh == Woods.mesh(draw.get_meta("species"),Woods.NEAR if high else Woods.AFAR),biome+": detail of "+draw.name)
				_check(draw.material_override == Woods._material(biome),biome+": material")
			scene.free()
		_check(laid[0] == laid[1],biome+": the quality moves the trees")
	# What nobody has explored, or carries a building, has no trees.
	var state: Dictionary = _state(Biomes.TEMPERATE,units)
	state["economy"] = {"sites":[{"kind":"city","pos":Vector2i(6,8),"owner":-1}]}
	var built: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
	_check(not built.get_meta(Woods.PLANTS)["tiles"].has(Vector2i(6,8)) and built.get_meta(Woods.PLANTS)["tiles"].size() == forests-1,"trees through a building")
	built.free()
	var fogged: Node3D = Terrain.build(_state(Biomes.TEMPERATE,units,true),"",0,false,false,false,false,false,true)
	var seen: Dictionary = _cells(fogged)
	var wooded: Dictionary = fogged.get_meta(Woods.PLANTS)["tiles"]
	_check(not wooded.is_empty() and wooded.size() < forests,"fog hides no wood")
	for cell: Vector2i in seen:
		if wooded.has(cell):
			_check(bool(seen[cell]["seen"]) and seen[cell]["kind"] == "forest","a wood told what is not explored")
	fogged.free()
	# A ground without woods leaves nothing behind.
	var bare := Node3D.new()
	_check(Terrain._make_woods(bare,{Vector2i.ZERO:{"kind":"plain","details":true}},"temperate",true) == 0 and bare.get_child_count() == 0 and not bare.has_meta(Woods.PLANTS),"trees on the plain")
	Woods.make_room(bare)
	_check(bare.get_child_count() == 0,"room without woods")
	bare.free()

# Sizes really drawn, in tenths, of the plants of a tile by what gives way.
func _sizes(scene: Node3D, cell: Vector2i) -> Dictionary:
	var woods: Dictionary = scene.get_meta(Woods.PLANTS)
	var starts: PackedInt32Array = woods["tiles"][cell][1]
	var result: Dictionary = {}
	for plant: Array in woods["tiles"][cell][0]:
		var group: int = starts[plant[0]*2]
		var index: int = starts[plant[0]*2+1]+plant[1]
		var grown: float = woods["buffers"][group][index*Woods.FLOATS+5]
		var size: float = woods["groups"][group].multimesh.get_instance_transform(index).basis.get_scale().y/grown
		var place: int = plant[2]
		var name: String = "middle" if place & Woods.MIDDLE else "east" if place & Woods.EASTERN else "west" if place & Woods.SIDES else "back" if place & Woods.BACK else "front"
		if not result.has(name):
			result[name] = []
		result[name].append(roundi(size*10.0))
	return result

func _all(sizes: Dictionary, name: String, size: int) -> bool:
	return sizes.has(name) and sizes[name].all(func(value: int) -> bool: return value == size)

func _room() -> void:
	var drawn: bool = DisplayServer.get_name() != "headless"
	var units: Array = [Roles.make_unit("A",0,Vector2i(2,2),"tank"),Roles.make_unit("C",0,Vector2i(9,1),"line"),Roles.make_unit("D",0,Vector2i(7,11),"fighter"),Roles.make_unit("B",1,Vector2i(14,5),"line")]
	var state: Dictionary = _state(Biomes.TEMPERATE,units,true)
	var scene: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
	root.add_child(scene)
	var room: Node = scene.get_node("HuecoEnBosques")
	var open: Dictionary = room._open
	_check(open.has(Vector2i(2,2)) and open[Vector2i(2,2)] == PackedFloat32Array([0,1,0,0,0]),"the tank has no room: %s" % open)
	_check(open.has(Vector2i(1,2)) and open[Vector2i(1,2)] == PackedFloat32Array([0,0,1,0,0]),"west of the tank")
	_check(open.has(Vector2i(3,2)) and open[Vector2i(3,2)] == PackedFloat32Array([0,0,0,1,0]),"east of the tank")
	_check(open.has(Vector2i(2,3)) and open[Vector2i(2,3)] == PackedFloat32Array([0,0,0,0,1]),"in front of the tank")
	_check(open.has(Vector2i(9,1)) and open[Vector2i(9,1)] == PackedFloat32Array([1,0,0,0,0]),"the guard has no room")
	_check(not open.has(Vector2i(8,1)) and not open.has(Vector2i(10,1)),"a guard needs only its tile")
	_check(not open.has(Vector2i(7,11)),"an aircraft opens the wood under it")
	_check(scene.find_child("Unidad3D_B",true,false) == null and not open.has(Vector2i(14,5)),"the wood tells of a hidden enemy")
	if drawn:
		var tank: Dictionary = _sizes(scene,Vector2i(2,2))
		_check(_all(tank,"middle",0) and _all(tank,"back",7) and _all(tank,"front",10),"trees of the tank: %s" % tank)
		var guard: Dictionary = _sizes(scene,Vector2i(9,1))
		_check(_all(guard,"middle",0) and guard.keys().all(func(name: String) -> bool: return name == "middle" or _all(guard,name,10)),"trees of the guard: %s" % guard)
		var alone: Vector2i = scene.get_meta(Woods.PLANTS)["tiles"].keys().filter(func(cell: Vector2i) -> bool: return not open.has(cell))[0]
		var free_tile: Dictionary = _sizes(scene,alone)
		_check(free_tile.keys().all(func(name: String) -> bool: return _all(free_tile,name,10)),"an empty wood is cut: %s" % free_tile)
	# On its way the trees behind it grow again, those in front of it move away.
	var model: Node3D = scene.get_node("Unidad3D_A")
	model.position.x += Terrain.CELL
	room.follow(room.SECONDS*0.5)
	_check(is_equal_approx(room._open[Vector2i(2,2)][1],0.5) and is_equal_approx(room._open[Vector2i(3,2)][1],0.5),"half way: %s" % room._open)
	for i in range(3):
		room.follow(room.SECONDS*0.5)
	_check(room._open[Vector2i(3,2)] == PackedFloat32Array([0,1,0,0,0]) and room._open[Vector2i(2,2)] == PackedFloat32Array([0,0,1,0,0]) and not room._open.has(Vector2i(1,2)),"arrived: %s" % room._open)
	if drawn:
		var left: Dictionary = _sizes(scene,Vector2i(1,2))
		_check(left.keys().all(func(name: String) -> bool: return _all(left,name,10)),"the wood stays open: %s" % left)
	# The next scene of the same moment begins as this one ends.
	scene.free()
	var next: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
	root.add_child(next)
	var after: Node = next.get_node("HuecoEnBosques")
	_check(after._open.has(Vector2i(3,2)) and after._open[Vector2i(3,2)] == PackedFloat32Array([0,1,0,0,0]),"the trees jump when the scene is built again")
	for i in range(6):
		after.follow(after.SECONDS*0.5)
	_check(after._open[Vector2i(2,2)] == PackedFloat32Array([0,1,0,0,0]) and after._settled,"the wood does not settle")
	# Somebody who leaves the board leaves no gap.
	next.get_node("Unidad3D_C").free()
	next.get_node("Unidad3D_A").hide()
	for i in range(6):
		after.follow(after.SECONDS*0.5)
	_check(after._open.is_empty(),"gaps without anybody: %s" % after._open)
	next.free()
	await process_frame
	await process_frame
	# Another day, another battle: nothing is left from before.
	var later: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
	root.add_child(later)
	_check(later.get_node("HuecoEnBosques")._open.has(Vector2i(2,2)),"a new battle opens with trees over the units")
	later.free()
	await process_frame

func _marks() -> void:
	var units: Array = [Roles.make_unit("A",0,Vector2i(2,2),"line"),Roles.make_unit("B",1,Vector2i(15,3),"line")]
	var scene: Node3D = Terrain.build(_state(Biomes.CANYON,units),"",0,false,false,false,false,false,true)
	root.add_child(scene)
	var guides := Node3D.new()
	scene.add_child(guides)
	var reach: Array[Vector2i] = [Vector2i(1,2),Vector2i(1,3),Vector2i(3,2)]
	var aim: Array[Vector2i] = [Vector2i(2,0)]
	Ranges.paint(guides,reach,_cells(scene),scene,Ranges.MOVEMENT,"Azul")
	Ranges.paint(guides,aim,_cells(scene),scene,Ranges.COVERAGE,"Naranja")
	await process_frame
	var woods: Dictionary = scene.get_meta(Woods.PLANTS)
	_check(woods["marked"].size() == 3 and not woods["marked"].has(Vector2i(1,3)),"marked trees: %s" % [woods["marked"].keys()])
	_check(woods["marked"][Vector2i(1,2)] == woods["marked"][Vector2i(3,2)] and woods["marked"][Vector2i(1,2)] != woods["marked"][Vector2i(2,0)],"both orders have one colour")
	guides.get_node("Azul").hide()
	await process_frame
	_check(woods["marked"].keys() == [Vector2i(2,0)],"the blue stays: %s" % [woods["marked"].keys()])
	guides.get_node("Azul").show()
	await process_frame
	_check(woods["marked"].size() == 3,"the blue does not come back")
	guides.free()
	await process_frame
	_check(woods["marked"].is_empty() and woods["sheets"].is_empty(),"the colours stay without order")
	if DisplayServer.get_name() != "headless":
		var plant: Array = woods["tiles"][Vector2i(1,2)][0][0]
		var starts: PackedInt32Array = woods["tiles"][Vector2i(1,2)][1]
		_check(woods["groups"][starts[plant[0]*2]].multimesh.get_instance_custom_data(starts[plant[0]*2+1]+plant[1]).a == 0.0,"a plant keeps its colour")
	scene.free()
	await process_frame

func _weather() -> void:
	var green: ShaderMaterial = Woods._material(Biomes.TEMPERATE)
	var frost: ShaderMaterial = Woods._material(Biomes.WINTER)
	_check(green != frost and green == Woods._material(Biomes.TROPICAL),"materials")
	_check(green.get_shader_parameter("frost") == 0.0 and frost.get_shader_parameter("frost") > 0.8,"snow of the winter woods")
	Woods.set_weather(Color(0.8,0.9,1.0,0.5),1.0,0.0)
	for material: ShaderMaterial in [green,frost]:
		_check(material.get_shader_parameter("sky") == Vector4(0.8,0.9,1.0,0.5) and material.get_shader_parameter("snowfall") == 1.0 and material.get_shader_parameter("wind") == 0.0,"weather does not reach the leaves")
	Woods.set_weather(Color(0,0,0,0),0.0,1.0)
	_check(green.get_shader_parameter("wind") == 1.0 and green.get_shader_parameter("sky").w == 0.0,"the weather stays")

func _detail() -> void:
	var units: Array = [Roles.make_unit("A",0,Vector2i(2,2),"line"),Roles.make_unit("B",1,Vector2i(15,3),"line")]
	for high in [true,false]:
		var view := SubViewport.new()
		view.size = Vector2i(1200,1080)
		root.add_child(view)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 14.0
		view.add_child(camera)
		camera.make_current()
		var scene: Node3D = Terrain.build(_state(Biomes.COASTAL,units),"",0,false,false,false,false,false,high)
		view.add_child(scene)
		var room: Node = scene.get_node("HuecoEnBosques")
		var groups: Array = scene.get_meta(Woods.PLANTS)["groups"]
		for step in [[14.0,Woods.NEAR],[22.5,Woods.NEAR],[27.0,Woods.AFAR],[22.5,Woods.AFAR],[20.0,Woods.NEAR],[60.0,Woods.TINY],[42.0,Woods.TINY],[38.0,Woods.AFAR],[7.0,Woods.NEAR]]:
			camera.size = step[0]
			room.choose_detail()
			var wanted: int = step[1] if high else maxi(step[1],Woods.AFAR)
			_check(groups.all(func(draw: MultiMeshInstance3D) -> bool: return draw.multimesh.mesh == Woods.mesh(draw.get_meta("species"),wanted)),"camera %.1f high %s" % [step[0],high])
		view.free()
	await process_frame