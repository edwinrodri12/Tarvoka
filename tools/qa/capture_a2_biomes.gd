extends SceneTree

# A2 #1857 evidence: the six visual biomes through the real Main -> 3D battle
# path with a fixed seed, map, faction, weather and camera, so two commits
# can be compared pixel by pixel. Needs a renderer (not --headless):
#   Godot --rendering-method gl_compatibility --resolution 1280x720 --path . \
#     --script res://tools/qa/capture_a2_biomes.gd -- <output dir> [seed] [camera size]
# Writes a2_<biome>.png from the 3D preview viewport and a2_frame_ms.txt with
# the median frame time of 30 frames per biome (desktop, not Android).
# Never saves the game: autosave off, AI off, no orders.
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const SETTLE_FRAMES := 24
const TIMED_FRAMES := 30

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("A2 CAPTURE: output directory required after --")
		quit(2)
		return
	var out_dir: String = args[0]
	var map_seed: int = int(args[1]) if args.size() > 1 else 7341
	# Same zoom across commits whose default framing differs (V21 vs overview).
	var camera_size: float = float(args[2]) if args.size() > 2 else 0.0
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.ai_enabled = false
	board.autosave_enabled = false
	var timings: PackedStringArray = []
	var written := 0
	for biome in Biomes.CHOICES:
		board.new_game(1,true,false,false,true,true,false,0,map_seed,Vector2i(24,18),{},"clear",false,biome)
		main._continue_from_home()
		main._open_battle_3d()
		var view: Control = main.battle_3d_view
		if view == null or not view.visible:
			push_error("A2 CAPTURE: 3D view not open for %s" % biome)
			continue
		if camera_size > 0.0:
			view._camera_size = camera_size
			view._refresh_camera()
		for i in range(SETTLE_FRAMES):
			await process_frame
		var samples: Array = []
		for i in range(TIMED_FRAMES):
			var start: int = Time.get_ticks_usec()
			await process_frame
			samples.append((Time.get_ticks_usec() - start) / 1000.0)
		samples.sort()
		await RenderingServer.frame_post_draw
		var image: Image = view.preview.get_texture().get_image()
		var path: String = out_dir.path_join("a2_%s.png" % biome)
		if image == null or image.is_empty() or image.save_png(path) != OK:
			push_error("A2 CAPTURE: could not write %s" % path)
			continue
		written += 1
		var meta_biome: String = str(view._scene.get_meta("visual_biome", ""))
		timings.append("%s median_ms=%.2f p90_ms=%.2f size=%s camera=%.2f scene_biome=%s" % [biome, samples[TIMED_FRAMES / 2], samples[int(TIMED_FRAMES * 0.9)], str(image.get_size()), float(view._camera_size), meta_biome])
		print("A2 CAPTURE ", timings[-1])
		# Older references (V21) predate this helper; hiding is enough there.
		if main.has_method("_close_live_3d_for_navigation"):
			main._close_live_3d_for_navigation()
		else:
			view.hide()
		await process_frame
	var file := FileAccess.open(out_dir.path_join("a2_frame_ms.txt"), FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(timings) + "\n")
		file.close()
	print("PASS A2 biome captures: %d of %d" % [written, Biomes.CHOICES.size()])
	quit(0 if written == Biomes.CHOICES.size() else 1)
