extends SceneTree

# U1 #1857 evidence: real Main scene, real full unit card opened through
# Main._open_unit_detail, scrolled to the second view, captured in the
# landscape sizes from the order. Needs a renderer (not --headless):
#   Godot --rendering-method gl_compatibility --path . \
#     --script res://tools/qa/capture_u1_second_view.gd -- <output dir>
# Writes u1_second_view_<w>x<h>_<role>_<top|range|rules>.png and prints one
# line per capture. Never saves the game (autosave disabled, no input).
const Roles = preload("res://scripts/core/UnitRoles.gd")
const SIZES := [Vector2i(960,540), Vector2i(1280,720), Vector2i(1600,720), Vector2i(640,300)]
const PREFERRED_ROLES := ["artillery", "line", "recon", "tank"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("u1_captures")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.autosave_enabled = false
	board.ai_enabled = true
	board.new_game(0,false,false,false,true,true,true)
	await process_frame
	var picked: Array = []
	for role in PREFERRED_ROLES:
		for unit in board.state["units"]:
			if int(unit["faction"]) == 0 and str(unit.get("role","")) == role and int(unit.get("hp",0)) > 0:
				picked.append(unit)
				break
		if picked.size() >= 2:
			break
	if picked.is_empty():
		for unit in board.state["units"]:
			if int(unit["faction"]) == 0 and int(unit.get("hp",0)) > 0:
				picked.append(unit)
				break
	var written := 0
	for window_size in SIZES:
		DisplayServer.window_set_size(window_size)
		root.size = window_size
		for unit in picked:
			board.selected_id = str(unit["id"])
			main._open_unit_detail(str(unit["id"]))
			for i in range(4):
				await process_frame
			var panel: Control = main.unit_detail_panel
			if not panel.is_visible_in_tree():
				push_error("U1 CAPTURE: card not visible for %s" % unit["id"])
				continue
			var stem: String = "u1_second_view_%dx%d_%s" % [window_size.x, window_size.y, str(unit.get("role",""))]
			panel.detail_scroll.scroll_vertical = 0
			written += await _shot(out_dir, stem + "_top", panel)
			panel.detail_scroll.ensure_control_visible(panel.range_section)
			written += await _shot(out_dir, stem + "_range", panel)
			panel.detail_scroll.ensure_control_visible(panel.weaknesses_label)
			written += await _shot(out_dir, stem + "_rules", panel)
			main._close_unit_detail()
	print("PASS U1 second view captures: %d files in %s" % [written, out_dir])
	quit(0 if written > 0 else 1)

func _shot(out_dir: String, stem: String, panel: Control) -> int:
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = out_dir.path_join(stem + ".png")
	if image == null or image.is_empty() or image.save_png(path) != OK:
		push_error("U1 CAPTURE: could not write %s" % path)
		return 0
	var rect: Rect2 = panel.get_global_rect()
	print("U1 CAPTURE %s window=%s card=%s scroll=%d" % [stem, str(image.get_size()), str(rect), panel.detail_scroll.scroll_vertical])
	return 1
