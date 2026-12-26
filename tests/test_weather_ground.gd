extends SceneTree
# What rain and snow leave on the ground: one sheet without steps, under the
# rim of the mountains, that also wets and covers the rock; and the same light
# on the map with the shadows switched off.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Mountains = preload("res://scripts/ui/BattleStudioMountain3D.gd")
const Climate = preload("res://scripts/ui/BattleWeather3D.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const LAND := [
	"....rr..ww",
	"....r...ww",
	".MM.rrrrrr",
	".MMMr...ww",
	"..M.r.f.ww",
	"rrrrr.f...",
	"....r.....",
	"....rrr..."]
const KINDS := {".":"plain","f":"forest","r":"road","w":"water","M":"mountain"}
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(right: bool, what: String) -> void:
	checks += 1
	if not right:
		failures += 1
		print("FAIL ",what)

func _screen(light: float) -> float:
	return Color(light,0,0).linear_to_srgb().r

func _run() -> void:
	var terrain: Array = []
	for line: String in LAND:
		var row: Array = []
		for letter in line:
			row.append(KINDS[letter])
		terrain.append(row)
	var units: Array = [Roles.make_unit("A",0,Vector2i(0,7),"line"),Roles.make_unit("B",1,Vector2i(9,6),"line")]
	for biome: String in Biomes.CHOICES:
		var state: Dictionary = Session.start(units,terrain,0,false,false,false,true)
		state["visual_biome"] = biome
		var scene: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
		root.add_child(scene)
		_sheet(scene.get_meta("public_cells"),biome)
		_rock(scene,biome)
		scene.free()
	_shadows()
	print("%s weather on the ground: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures > 0 else 0)

# No tile stands over or under its neighbour: along every road there was a
# line of bare ground, and stripes on the asphalt because it looked down.
func _sheet(cells: Dictionary, biome: String) -> void:
	var sheet: ArrayMesh = Terrain.weather_geometry(cells,biome)["surface"]
	var arrays: Array = sheet.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var down := 0
	for normal in normals:
		down += int(normal.y <= 0.0)
	_check(down == 0,"%s: the sheet faces down in %d points" % [biome,down])
	var heights := {}
	var steps := 0
	var corners := 0
	for point in points:
		var at := Vector2(point.x,point.z)/Terrain.CELL+Vector2(0.5,0.5)
		if at.distance_to(at.round()) > 0.001:
			continue
		corners += 1
		var key := Vector2i(at.round())
		if heights.has(key):
			steps += int(absf(heights[key]-point.y) > 0.0005)
		else:
			heights[key] = point.y
	_check(corners > 200 and steps == 0,"%s: %d steps between tiles" % [biome,steps])
	# And it clears the asphalt it has to wet.
	for cell: Vector2i in cells:
		if str(cells[cell]["kind"]) != "road":
			continue
		for corner in [Vector2i.ZERO,Vector2i(1,0),Vector2i(0,1),Vector2i.ONE]:
			if heights.has(cell+corner):
				_check(heights[cell+corner] > Terrain._vertex_height(cells,cell+corner)+Terrain.ROAD_LIFT,"%s: dry road at %s" % [biome,cell])

func _rock(scene: Node3D, biome: String) -> void:
	var rock := scene.get_node("MacizosErosionadosContinuosV7") as MeshInstance3D
	var rim := scene.get_node("TaludesTransicionV11") as MeshInstance3D
	var air := Environment.new()
	air.ambient_light_color = Color("#dce8ef")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56,-36,0)
	root.add_child(sun)
	var origins: Array[Vector3] = [Vector3.ZERO]
	var fx := Climate.new()
	scene.add_child(fx)
	for mode: String in [Weather.SNOW,Weather.RAIN,Weather.CLEAR]:
		var weights := Vector2(float(mode == Weather.RAIN),float(mode == Weather.SNOW))
		fx.configure(origins,Terrain.weather_geometry(scene.get_meta("public_cells"),biome)["surface"],air,sun,Color.WHITE,mode,weights)
		_check(fx._surface_mat.render_priority < rim.material_override.render_priority,"%s: the sheet hides the rim" % biome)
		for part: MeshInstance3D in [rock,rim]:
			var layer: Vector4 = part.material_override.get_shader_parameter("sky")
			_check(is_equal_approx(layer.w,fx._surface_mat.albedo_color.a),"%s %s: the rock got %.2f" % [biome,mode,layer.w])
			_check(is_equal_approx(part.material_override.get_shader_parameter("snowfall"),weights.y),"%s %s: snow on the rock" % [biome,mode])
			if mode == Weather.SNOW:
				# Level snow is as white as the screen can show, not more.
				var white: float = _screen(Color(layer.y,0,0).srgb_to_linear().r*air.ambient_light_color.srgb_to_linear().g*air.ambient_light_energy)
				white += _screen(Color(layer.y,0,0).srgb_to_linear().r*sun.light_color.srgb_to_linear().g*sun.light_energy*sun.basis.z.y)
				_check(white > 0.90 and white < 1.04,"%s: snow %.2f" % [biome,white])
	fx.free()
	sun.free()

func _shadows() -> void:
	var air := Environment.new()
	air.ambient_light_color = Color("#dce8ef")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56,-36,0)
	root.add_child(sun)
	var none: Array[Vector3] = []
	for night in [false,true]:
		for mode: String in [Weather.CLEAR,Weather.RAIN,Weather.SNOW]:
			var fx := Climate.new()
			root.add_child(fx)
			fx.configure(none,null,air,sun,Color.WHITE,mode,Vector2(float(mode == Weather.RAIN),float(mode == Weather.SNOW)),night)
			var seen: Array = []
			for shadows in [true,false]:
				fx.advance(0.0,false,shadows)
				_check(sun.shadow_enabled == shadows,"the option rules the shadows")
				var grey: float = Color(0.5,0,0).srgb_to_linear().r
				var shade: float = grey*air.ambient_light_color.srgb_to_linear().get_luminance()*air.ambient_light_energy
				var shine: float = grey*sun.light_energy*sun.basis.z.y
				seen.append(_screen(shade)+_screen(shine) if shadows else _screen(shade+shine))
			_check(absf(seen[0]-seen[1]) < 0.01,"%s night %s: ground %.2f with shadows and %.2f without" % [mode,night,seen[0],seen[1]])
			# Saving battery is the same case.
			fx.advance(0.0,true,true)
			_check(not sun.shadow_enabled and sun.light_energy > (0.5 if night else 1.2),"battery: energy %.2f" % sun.light_energy)
			fx.free()
	sun.free()