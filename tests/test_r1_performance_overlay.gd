extends SceneTree

# R1 #1857: real-device measurement panel of the live 3D battle.
# - Not created until requested; never persisted; ignores input.
# - Three-finger touch toggles it; two fingers (pinch) never do.
# - The gesture never issues an order or a selection.
# - Reports frame times, the last full 3D rebuild, render counters, device.
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("R1 PERF OVERLAY: " + label)

func _initialize() -> void:
	call_deferred("_run")

func _touch(view: Control, index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	view._on_viewport_input(event)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.require_order_confirmation = true
	board.new_game(0, false, true, false, false, true, true, 0, 7, Vector2i(10, 8))
	main._open_battle_3d()
	var view: Control = main.battle_3d_view
	check(is_instance_valid(view) and view.visible, "live 3D view opens")
	for i in range(4):
		await process_frame
	check(view._perf_overlay == null and view.find_child("RendimientoPruebas", true, false) == null, "panel not created by default")
	var before: Dictionary = board.state.duplicate(true)
	var selected_before: String = str(board.selected_id)
	var center: Vector2 = view.holder.global_position + view.holder.size * 0.5
	# Two fingers: pinch only, never the panel.
	_touch(view, 0, center, true)
	_touch(view, 1, center + Vector2(80, 0), true)
	_touch(view, 1, center + Vector2(80, 0), false)
	_touch(view, 0, center, false)
	check(view._perf_overlay == null, "two-finger pinch does not open the panel")
	# Three fingers: panel on.
	_touch(view, 0, center, true)
	_touch(view, 1, center + Vector2(60, 0), true)
	_touch(view, 2, center + Vector2(0, 60), true)
	for index in [2, 1, 0]:
		_touch(view, index, center, false)
	var panel: Label = view._perf_overlay
	check(panel != null and panel.visible, "three-finger touch opens the panel")
	check(panel != null and panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "panel never takes input")
	check(board.state == before and str(board.selected_id) == selected_before, "gesture issues no order or selection")
	view._refresh_from_board(true)
	for i in range(45):
		await process_frame
	var text: String = panel.text if panel != null else ""
	print("R1_PERF_OVERLAY\n", text)
	for needle in ["FPS", "cuadro p50", "Reconstrucción 3D: última", "1 veces", "llamadas", "Memoria", "Mapa 10x8"]:
		check(text.contains(needle), "panel reports " + needle)
	# Three fingers again: panel off; still no order.
	_touch(view, 0, center, true)
	_touch(view, 1, center + Vector2(60, 0), true)
	_touch(view, 2, center + Vector2(0, 60), true)
	for index in [0, 1, 2]:
		_touch(view, index, center, false)
	check(panel != null and not panel.visible and not panel.is_processing(), "second three-finger touch hides it and stops sampling")
	check(board.state == before, "state untouched by the panel")
	view.close_view(false)
	main.free()
	await process_frame
	if failures == 0:
		print("PASS R1 performance overlay: %d checks" % checks)
		quit(0)
	else:
		push_error("R1 PERF OVERLAY: %d of %d checks failed" % [failures, checks])
		quit(1)
