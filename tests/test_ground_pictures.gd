extends SceneTree

# The grounds, the rock and the mist of a battle are read, not drawn point by
# point: each file must be what its drawing gives today.
const Baker = preload("res://tools/bake_ground_pictures.gd")
const Grain = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
var checks := 0

func _initialize() -> void:
	_go.call_deferred()

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL "+what)
		quit(1)

func _go() -> void:
	var all: Dictionary = Baker.pictures()
	for name in all:
		var kept := Grain.ready_made(name) as ImageTexture
		_check(kept != null,"there is a file for "+name)
		if kept == null:
			return
		var read: Image = kept.get_image()
		var drawn: Image = all[name].call()
		_check(read.get_size() == drawn.get_size() and read.get_format() == drawn.get_format() and read.has_mipmaps(),name+": same size and format")
		_check(read.get_data() == drawn.get_data(),name+" is old: run tools/bake_ground_pictures.gd")
	for choice in Biomes.CHOICES:
		_check(choice in Grain.BIOMES or (choice is Array and choice[0] in Grain.BIOMES) or (choice is Dictionary and choice.values().any(func(v): return v in Grain.BIOMES)),"every biome of the game is there: "+str(choice))
	# The battle takes them from the file, once.
	var from := Time.get_ticks_usec()
	for sharp in [false,true]:
		for style in Grain.STYLES:
			_check(Grain.texture(style,sharp) == Grain.texture(style,sharp),style+": one for all")
			_check(Grain.texture(style,sharp).get_width() == (Grain.HIGH_TILE_SIZE if sharp else Grain.TILE_SIZE),style+": its size")
		for biome in Grain.BIOMES:
			_check(Grain.biome_texture(biome,sharp).resource_path.begins_with(Grain.FOLDER),biome+": read from its file")
	print("GROUND PICTURES read in %.1f ms" % ((Time.get_ticks_usec()-from)/1000.0))
	# Without the file it is drawn in the moment, as before.
	_check(Grain.ready_made("nothing_like_this") == null,"a file that is missing is told")
	_check(Grain.texture("rock").get_width() == Grain.TILE_SIZE,"a grain without a file is drawn")
	print("PASS ground pictures: %d checks" % checks)
	quit()