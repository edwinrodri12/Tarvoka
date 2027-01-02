extends SceneTree

# The map in relief of the menus and the radar: the right tile in its place,
# a palette for every biome, and nothing told about ground nobody has seen.
const Relief = preload("res://scripts/ui/ReliefMap.gd")
const Preview = preload("res://scripts/ui/BattlefieldPreview.gd")
const Recon = preload("res://scripts/ui/MissionReconMap.gd")
const Mini = preload("res://scripts/ui/BattleMinimap.gd")
const Saved = preload("res://scripts/ui/SavedMatchMinimap.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
var checks := 0
var failed := 0

func _check(right: bool, what: String) -> void:
	checks += 1
	if not right:
		failed += 1
		printerr("RELIEF: ",what)

func _ground(relief: ColorRect) -> Image:
	return relief.material.get_shader_parameter("ground").get_image()

func _value(image: Image, cell: Vector2i) -> int:
	return roundi(image.get_pixelv(cell).r*255.0)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var biomes := [Winter.TEMPERATE,Winter.WINTER,Winter.CANYON,Winter.COASTAL,Winter.DESERT,
		Winter.TROPICAL,Winter.WETLAND,Winter.URBAN,Winter.ARCHIPELAGO]
	for biome in biomes:
		_check(Winter.valid(biome) and Relief.PALETTES.has(biome),"palette of "+biome)
		_check(Relief.PALETTES.get(biome,[]).size() == Relief.NAMES.size(),"colours of "+biome)
	_check(Relief.PALETTES.size() == biomes.size(),"no palette without a biome")
	var uniforms: Array = Relief.LOOK.get_shader_uniform_list().map(func(one): return one["name"])
	if not uniforms.is_empty():
		for one in Relief.NAMES:
			_check(one in uniforms,"the shader has "+one)

	var preview = Preview.new()
	root.add_child(preview)
	preview.size = Vector2(700,200)
	for i in biomes.size():
		preview.configure(6,i%Preview.SIZES.size(),9000+i,biomes[i])
		await process_frame
		await process_frame
		var dims: Vector2i = preview.grid_size
		var image := _ground(preview.relief)
		_check(image.get_size() == dims,"one pixel for each tile of "+biomes[i])
		var same := true
		for y in dims.y:
			for x in dims.x:
				same = same and _value(image,Vector2i(x,y)) == Relief.KINDS[str(preview.preview_map[y][x])]
		_check(same,"every tile of "+biomes[i])
		var tile: Vector2 = preview.relief.size/Vector2(dims)
		_check(absf(tile.x-tile.y) < 0.01,"square tiles")
		_check(Rect2(Vector2.ZERO,preview.size).encloses(Rect2(preview.relief.position,preview.relief.size)),"inside its frame")
	preview.queue_free()

	var recon = Recon.new()
	root.add_child(recon)
	recon.size = Vector2(520,290)
	await process_frame
	await process_frame
	_check(_ground(recon.relief).get_size() == recon.map_size() and recon.relief.visible,"the map of the first mission")
	recon.queue_free()

	# A battle with fog.
	var board = Board.new()
	root.add_child(board)
	board.size = Vector2(900,600)
	board.new_game(6,true,true,false,true,true,true,0,77,Vector2i(24,18),{"0":"alianza_norte","1":"pacto_escarlata"},"clear",false,Winter.DESERT,true,true)
	board.ai_enabled = true
	var mini = Mini.new()
	root.add_child(mini)
	mini.size = Vector2(230,160)
	mini.set_board(board)
	var saved = Saved.new()
	root.add_child(saved)
	saved.size = Vector2(370,270)
	saved.set_snapshot(board.state)
	await process_frame
	await process_frame
	var known: Dictionary = Mini.safe_snapshot(board.state,0,true)
	for control in [mini,saved]:
		var image := _ground(control.relief)
		var hidden := 0
		var right := true
		for tile in known["tiles"]:
			var value := _value(image,tile["pos"])
			if not tile["explored"]:
				hidden += 1
				right = right and value == 16
			else:
				right = right and value%8 == Relief.KINDS[tile["kind"]] and value/8 == (0 if tile["visible"] else 1)
		_check(right,"only what the side knows")
		_check(hidden > 100,"most of it still unknown")
		_check(Rect2(control.relief.position,control.relief.size).is_equal_approx(Mini.local_bounds(control.size,Vector2i(24,18))),"where the marks are")
	var painted: Texture2D = mini.relief.material.get_shader_parameter("ground")
	mini.queue_redraw()
	await process_frame
	await process_frame
	_check(mini.relief.material.get_shader_parameter("ground") == painted,"not painted again without a change")
	saved.set_snapshot({})
	await process_frame
	await process_frame
	_check(not saved.relief.visible,"nothing for an empty slot")
	mini.queue_free()
	saved.queue_free()
	board.queue_free()
	await process_frame
	if failed == 0:
		print("PASS relief map: ",checks," checks")
	quit(1 if failed > 0 else 0)