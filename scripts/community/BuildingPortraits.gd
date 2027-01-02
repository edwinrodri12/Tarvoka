extends Node

# Pictures of the approved 3D buildings for the palette of the map editor.
# All of them are drawn once per nation, in a row, by the same builder as the
# battle; every button shows its part of that picture.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Map = preload("res://scripts/community/PlayerMap.gd")
const SIDE := 128
const ORDER := ["headquarters","city","factory","armor_plant","artillery_depot","drone_center","airbase","shipyard"]

var _strips: Dictionary = {}

# "tint" is the state whose nation "seat" lends the colours; owner -1 neutral.
func picture(kind: String, state: Dictionary, command: int, nation: String) -> Texture2D:
	var slot: int = ORDER.find(kind)
	if slot < 0:
		return null
	if not _strips.has(nation):
		_strips[nation] = _draw(state,command)
	var part := AtlasTexture.new()
	part.atlas = _strips[nation].get_texture()
	part.region = Rect2(slot*SIDE,0,SIDE,SIDE)
	return part

func _draw(state: Dictionary, command: int) -> SubViewport:
	var data: Dictionary = Map.blank(Vector2i(10,8))
	data["match"] = state.get("match","")
	data["credits"] = state.get("credits",[0,0]).duplicate()
	for i in range(ORDER.size()):
		var x: int = i+1
		if ORDER[i] == "shipyard":
			data["terrain"][4][x] = "water"
		data["sites"].append({"kind":"city" if command < 0 and ORDER[i] == Map.HEADQUARTERS else ORDER[i],"owner":command,"x":x,"y":4})
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(SIDE*ORDER.size(),SIDE)
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#263f50")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#dce8ef")
	world.environment.ambient_light_energy = 0.6
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-34,0)
	view.add_child(sun)
	var scene: Node3D = Terrain.build(Map.picture(data),"",0,false,false,false,false,false,true)
	view.add_child(scene)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = Terrain.CELL
	view.add_child(camera)
	var middle: Vector3 = (Terrain.world_at(Vector2i(1,4))+Terrain.world_at(Vector2i(ORDER.size(),4)))*0.5+Vector3.UP*0.55
	camera.position = middle+Vector3(0,sin(0.72),cos(0.72))*20.0
	camera.look_at(middle,Vector3.UP)
	camera.current = true
	return view
