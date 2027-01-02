extends SceneTree

# Takes the eight views behind the prologue (assets/ui/story/prologueN.res):
# small scenes set up with the maps, buildings and units of the game and looked
# at with the camera of its films. Kept compressed, they weigh little.
#   godot --path . --resolution 1544x720 --script res://tools/art/prologue_views.gd
# ONLY "0,3" takes some of them; SHEET_OUT "folder" keeps pictures to look at
# instead, WIDE pixels wide.
const Board = preload("res://scripts/ui/CampaignNativeBoard3D.gd")
const Film = preload("res://scripts/ui/CampaignFilm3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const LAND := {".":"plain","#":"road","~":"water","f":"forest","^":"mountain"}
const PLACES := {"C":"city","F":"factory","A":"armor_plant","G":"artillery_depot","D":"drone_center","B":"airbase","S":"shipyard"}
# land, biome, night; units: role, nation, x, y, degrees; camera: what it looks
# at (x, y), how far, its height and its turn in degrees.
var scenes: Array[Dictionary] = [
	{"biome":"temperate","camera":[9.3,5.5,25.0,26.0,-38.0],"land":[
		".f..#....~~..f.f",
		"f.C.#.C..~~..C..",
		"..C.#....~~.C.C.",
		"..C.#.C.~~~.C...",
		".f..#...~~..#..f",
		"################",
		"....#...~~..#..f",
		"..C.#.C.~~..#.C.",
		".f..#..~~~..#.C.",
		"..C.#..~~.C.#.C.",
		"f...#..~~...#..f",
		".ff.#..~~.f.#.ff"],
		"units":[["apc",0,6.0,5.0,90],["apc",2,11.4,5.0,-90]]},
	{"biome":"coastal","camera":[7.6,8.6,25.0,24.0,-155.0],"land":[
		"f..#...C.f..C..f",
		".C.#.C...#....f.",
		"...#.....#..C...",
		"################",
		".C...#..C..#...C",
		"..C..#..C..#.C..",
		"..A..#..F..#.C..",
		".....#.....#....",
		"~~~~~S~~~~~S~~~~",
		"~~~~~~~~~~~~~~~~",
		"~~~~~~~~~~~~~~~~",
		"~~~~~~~~~~~~~~~~"],
		"units":[["destroyer",6,8.0,9.4,90],["landing_ship",6,3.4,10.2,80],["patrol",6,12.6,9.8,-70]]},
	{"biome":"desert","camera":[8.0,5.6,23.0,25.0,-32.0],"land":[
		"^^..#......^^^..",
		"^...#..f....^^..",
		"..G.#.G...C.....",
		"....#.....C..f..",
		"..G.#.D...#.....",
		"################",
		"....#.....#...C.",
		"..C.#.F.A.#...C.",
		".f..#.....#..f..",
		"....#..f..#.....",
		"^...#.....#...^^",
		"^^..#...^.#..^^^"],
		"units":[["sam",3,5.4,5.0,90],["mobile_aa",3,7.4,5.0,90],["apc",3,9.2,5.0,90]]},
	{"biome":"winter","camera":[7.2,6.2,21.0,24.0,-30.0],"land":[
		"^^^^.^^^.f^^^^^^",
		"^^.f...^^...^^^^",
		"^..C.C...f....^^",
		"f....#.......f.^",
		"..B..#..B..C...f",
		"################",
		".....#..D..C..f.",
		"f.C..#.........f",
		"ff...#..C.f..^^.",
		"^f...#....ff^^^^",
		"^^f..#.f..f^^^^^",
		"^^^f.#.ff^^^^^^^"],
		"units":[["transport_heli",7,7.0,5.9,70],["attack_heli",7,5.2,3.4,80]]},
	{"biome":"temperate","camera":[8.8,4.8,18.0,21.0,-40.0],"land":[
		"ffff.ff.fffff.ff",
		"f^^ff..ff..fff^f",
		".f..f.....f..ff.",
		"f......f......f.",
		"................",
		"################",
		"................",
		".f....f....f....",
		"ff..f....f..ff.f",
		"f^ff..ff..fff^ff",
		"^^^fff.ffff^^^^f",
		"^^^^ffffff^^^^^^"],
		"units":[["tank",0,5.9,5.0,90],["apc",0,4.5,5.0,90],["mobile_aa",0,3.1,5.0,90],["tank",1,9.9,5.0,-90],["apc",1,11.3,5.0,-90],["sam",1,12.7,5.0,-90],
			["line",0,6.3,4.1,90],["line",0,5.5,4.0,90],["line",1,9.5,4.1,-90],["line",1,10.3,4.0,-90]]},
	{"biome":"temperate","camera":[7.6,4.9,10.5,13.0,-12.0],"land":[
		"ffff.ff.fffff.ff",
		"f..............f",
		"................",
		"................",
		"................",
		"################",
		"................",
		"................",
		"....f.....f.....",
		"ff.ff..f.fff.fff",
		"^^fff.ffff^^^^ff",
		"^^^^ffffff^^^^^^"],
		"units":[["relay",-1,7.6,5.9,0],["line",0,6.7,4.2,125],["scout",0,5.8,4.5,140],["line",1,8.5,4.2,-125],["scout",1,9.4,4.5,-140],["apc",0,5.0,6.4,115],["apc",1,10.4,6.4,-115]]},
	{"biome":"temperate","camera":[7.6,7.2,19.5,17.0,178.0],"land":[
		"ff^^^ff^^^^ff^^f",
		"f.f^f..ff^f..f^f",
		"..C..C...C..C...",
		"....C..C..C.....",
		"................",
		"################",
		"................",
		"................",
		"................",
		".f............f.",
		"ff............ff",
		"fff..........fff"],
		"units":[["tank",0,3.4,6.6,20],["tank",1,4.6,6.6,16],["tank",2,5.8,6.6,12],["tank",3,7.0,6.6,6],["tank",4,8.2,6.6,-6],["tank",5,9.4,6.6,-12],["tank",6,10.6,6.6,-16],["tank",7,11.8,6.6,-20]]},
	{"biome":"temperate","night":true,"camera":[8.4,6.0,15.0,17.0,-38.0],"land":[
		".f..#....~~..f.f",
		"f.C.#.C..~~..C..",
		"..C.#....~~.C.C.",
		"..C.#.C.~~~.C...",
		".f..#...~~..#..f",
		"################",
		"....#...~~..#..f",
		"..C.#.C.~~..#.C.",
		".f..#..~~~..#.C.",
		"..C.#..~~.C.#.C.",
		"f...#..~~...#..f",
		".ff.#..~~.f.#.ff"],
		"units":[["line",0,6.9,5.9,-30],["line",0,7.5,6.1,-55]]}
]

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	load("res://scripts/ui/BattleViewMode.gd").play_as_player()
	var only := OS.get_environment("ONLY")
	for index in scenes.size():
		if only.is_empty() or str(index) in only.split(","):
			await _take(index)
	print("PASS prologue views")
	quit()

func _take(index: int) -> void:
	var what: Dictionary = scenes[index]
	var terrain: Array = []
	var sites: Array = []
	for y in what["land"].size():
		var row: Array = []
		for x in what["land"][y].length():
			var letter: String = what["land"][y][x]
			if PLACES.has(letter):
				sites.append({"kind":PLACES[letter],"pos":Vector2i(x,y),"owner":-1})
			row.append("water" if letter == "S" else LAND.get(letter,"plain"))
		terrain.append(row)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.scenery = sites
	await process_frame
	# The film needs somebody to follow; they do not appear.
	var field := {"terrain":terrain,"visual_biome":what["biome"],"units":[Roles.make_unit("nobody",0,Vector2i(0,0),"line")]}
	board.sync_board(field,"",Vector2i(-1,-1),{},{},{},true,0,{},what.get("night",false))
	# The first ones wait for their cover: the looks are prepared under it.
	for i in 600:
		await process_frame
		if i > 10 and not is_instance_valid(board._cover):
			break
	var film := Film.new(board,10.0)
	film.show_at(0.0)
	board.set_process(false)
	(board.scene.get_node("Unidad3D_nobody") as Node3D).hide()
	board.unit_status.hide()
	for one in what["units"]:
		var model: Node3D = Terrain.build_relay_visual(Color("#FFD44A"),true) if one[0] == "relay" else Terrain.finished_model(one[0],one[1])
		if model == null:
			push_error("No model for "+str(one))
			continue
		board.scene.add_child(model)
		var at := Vector2(one[2],one[3])
		model.position = Vector3(at.x*Terrain.CELL,Terrain.model_surface_y(board.cells,Vector2i(at.round())),at.y*Terrain.CELL)
		model.rotation_degrees.y = one[4]+180.0 # They are modelled looking at -Z.
	var view: Array = what["camera"]
	var look := Vector3(view[0]*Terrain.CELL,0.8,view[1]*Terrain.CELL)
	var high := deg_to_rad(view[3])
	var turn := deg_to_rad(view[4])
	board.camera.position = look-Vector3(sin(turn)*cos(high),-sin(high),cos(turn)*cos(high))*view[2]
	board.camera.look_at(look,Vector3.UP)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var picture: Image = board.preview.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	var folder := OS.get_environment("SHEET_OUT")
	if folder != "":
		var wide := int(OS.get_environment("WIDE"))
		picture.resize(wide,wide*picture.get_height()/picture.get_width(),Image.INTERPOLATE_LANCZOS)
		picture.save_png("%s/prologue%d.png" % [folder,index])
	else:
		picture.resize(1544,720,Image.INTERPOLATE_LANCZOS)
		var kept := PortableCompressedTexture2D.new()
		kept.keep_compressed_buffer = true # Or there would be nothing to save.
		kept.create_from_image(picture,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,0.82)
		ResourceSaver.save(kept,"res://assets/ui/story/prologue%d.res" % index)
	print("VIEW ",index," ",picture.get_size())
	film = null
	board.free()
	await process_frame