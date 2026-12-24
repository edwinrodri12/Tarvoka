extends SceneTree
# The ground of every biome keeps its texture under the midday sun, as the
# phone draws it by default. Snow, desert and pale sand used to go past full
# white over 70 %, 47 % and 28 % of the picture.
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",what)

func _run() -> void:
	for biome in Biomes.CHOICES:
		if biome == Biomes.TEMPERATE: continue
		for kind in ["plain","forest","mountain","road","water"]:
			var painted: Color = Biomes.tile_color(kind,3,4,biome)
			var lit: Color = Terrain._biome_color(kind,Vector2i(3,4),biome)
			check(absf(painted.h-lit.h) < 0.01 and absf(painted.s-lit.s) < 0.01,"%s %s keeps its hue" % [biome,kind])
			check(lit.get_luminance() <= painted.get_luminance()+0.0001,"%s %s never brighter" % [biome,kind])
			if painted.get_luminance() <= Terrain.SUNLIT_KNEE:
				check(painted.is_equal_approx(lit),"%s %s untouched" % [biome,kind])
	if DisplayServer.get_name() != "headless":
		await _pictures()
	print("%s ground sunlight: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)

func _pictures() -> void:
	Mode.play_as_player()
	root.size = Vector2i(1544,720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	board.ai_enabled = true
	main._default_high_quality_3d = true
	main._default_live_3d = true
	for biome in Biomes.CHOICES:
		main.home_menu.hide()
		board.new_game(5,true,false,false,true,true,true,0,777,Vector2i(24,18),{},"clear",false,biome,true,true)
		main._open_battle_3d()
		var view = main.battle_3d_view
		for i in 40: await process_frame
		view._zoom_anchored(0.6,view.holder.size*0.5)
		for i in 30: await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		var burnt := 0
		var total := 0
		for y in range(100,660,4):
			for x in range(300,1140,4):
				var pixel := image.get_pixel(x,y)
				total += 1
				if pixel.r > 0.985 and pixel.g > 0.985: burnt += 1
		check(burnt*100 < total*5,"%s: %.1f %% burnt" % [biome,100.0*burnt/total])
		view.close_view(false)
		await process_frame
	main.queue_free()
	await process_frame