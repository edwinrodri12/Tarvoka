extends SceneTree

# R1 #1857: the 2D board is not drawn while the opaque full-screen live 3D
# view covers it, and is always restored when the view hides or leaves.
# Draw counters need a real renderer: run with gl_compatibility.
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 BOARD OCCLUSION: " + label)

func _initialize() -> void:
	call_deferred("_run")

func _draws() -> int:
	for i in range(5):
		await process_frame
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.new_game(0, false, true, false, false, true, true, 0, 7, Vector2i(40, 30))
	await process_frame
	check(board.is_visible_in_tree(), "2D board visible before 3D")
	main._open_battle_3d()
	var view: Control = main.battle_3d_view
	check(is_instance_valid(view) and view.visible, "live 3D view opens")
	check(not board.visible and view._occluded_board == board, "covered board hidden")
	check(board.is_processing(), "board keeps processing while covered")
	var covered: int = await _draws()
	board.visible = true
	var drawn: int = await _draws()
	board.visible = false
	print("R1_BOARD_OCCLUSION draws covered=%d with_board=%d" % [covered, drawn])
	check(covered > 0 and covered * 2 < drawn, "40x30 draw calls at least halved")
	# A real order still flows while the board is hidden.
	var before_turn: int = int(board.state.get("turn", 0))
	main._end_turn()
	for i in range(3):
		await process_frame
	check(int(board.state.get("turn", 0)) != before_turn or int(board.state.get("faction", 0)) != 0, "turn advances with board hidden")
	# Closing restores it.
	view.close_view(false)
	check(board.visible and view._occluded_board == null, "close restores board")
	# Reopen, then the command menu closes the 3D view first.
	main._open_battle_3d()
	check(view.visible and not board.visible, "reopen hides board again")
	# Real HUD path: the view closes itself, then Main opens the menu.
	view._open_3d_command_center()
	await process_frame
	check(not view.visible and board.visible and main.command_menu.is_visible_in_tree(), "command menu: view hidden and board restored")
	if main.command_menu.has_method("close"):
		main.command_menu.call("close")
	await process_frame
	# Leaving the tree while covering also restores it.
	if not view.visible:
		main._open_battle_3d()
	check(not board.visible, "covered again before exit")
	main.remove_child(view)
	check(board.visible, "view exiting the tree restores board")
	view.free()
	main.battle_3d_view = null
	main.free()
	await process_frame
	if failures == 0:
		print("PASS R1 board occlusion: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 BOARD OCCLUSION: %d of %d checks failed" % [failures, checks])
		quit(1)
