extends SceneTree

# Pixel comparison of same-named PNGs in two directories (headless is fine):
#   Godot --headless --path . --script res://tools/qa/compare_png_dirs.gd -- <a> <b> [diff dir]
# Per file: size match, share of pixels whose max channel delta exceeds 8/255,
# mean absolute delta, max delta. Optional diff images highlight changes.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("COMPARE: two directories required after --")
		quit(2)
		return
	var diff_dir: String = args[2] if args.size() > 2 else ""
	if not diff_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(diff_dir)
	var names: PackedStringArray = DirAccess.get_files_at(args[0])
	var compared := 0
	for name in names:
		if not name.ends_with(".png") or not FileAccess.file_exists(args[1].path_join(name)):
			continue
		var a := Image.load_from_file(args[0].path_join(name))
		var b := Image.load_from_file(args[1].path_join(name))
		if a == null or b == null:
			print("COMPARE %s unreadable" % name)
			continue
		if a.get_size() != b.get_size():
			print("COMPARE %s size %s vs %s" % [name, str(a.get_size()), str(b.get_size())])
			continue
		a.convert(Image.FORMAT_RGB8)
		b.convert(Image.FORMAT_RGB8)
		var diff := Image.create(a.get_width(), a.get_height(), false, Image.FORMAT_RGB8)
		var changed := 0
		var total_delta := 0.0
		var max_delta := 0.0
		for y in range(a.get_height()):
			for x in range(a.get_width()):
				var ca: Color = a.get_pixel(x, y)
				var cb: Color = b.get_pixel(x, y)
				var delta: float = maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
				total_delta += delta
				max_delta = maxf(max_delta, delta)
				if delta > 8.0 / 255.0:
					changed += 1
					diff.set_pixel(x, y, Color(1, 0.1, 0.1))
				else:
					diff.set_pixel(x, y, ca.darkened(0.7))
		var pixels: int = a.get_width() * a.get_height()
		print("COMPARE %s changed=%.3f%% mean=%.4f max=%.3f" % [name, 100.0 * changed / pixels, total_delta / pixels, max_delta])
		if not diff_dir.is_empty():
			diff.save_png(diff_dir.path_join("diff_" + name))
		compared += 1
	print("PASS COMPARE: %d files" % compared)
	quit(0)
