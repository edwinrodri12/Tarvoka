extends SceneTree

# Edwin (S23 Ultra, 20-dic): menus only scrolled with their thin scrollbar.
# A finger swipe that starts on a card button must scroll the list (with
# momentum) and must NOT press the button; a plain tap must still press it.
func _initialize() -> void:
	call_deferred("_run")

func _win(at: Vector2) -> Vector2:
	return root.get_final_transform() * at

func _touch(at: Vector2, pressed: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = _win(at)
	t.pressed = pressed
	Input.parse_input_event(t)

func _drag(at: Vector2, rel: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = _win(at)
	d.relative = rel * root.get_final_transform().get_scale()
	Input.parse_input_event(d)

func _scrollable(node: Node) -> ScrollContainer:
	# The visible list with the most content to scroll (the unit catalog).
	var best: ScrollContainer = null
	var best_range := 120.0
	for box in node.find_children("*", "ScrollContainer", true, false):
		var sc := box as ScrollContainer
		var extra: float = sc.get_v_scroll_bar().max_value - sc.get_v_scroll_bar().page
		if sc.is_visible_in_tree() and extra > best_range:
			best = sc
			best_range = extra
	return best

func _button_in(box: ScrollContainer) -> Button:
	var area: Rect2 = box.get_global_rect()
	for b in box.find_children("*", "Button", true, false):
		var button := b as Button
		var center: Vector2 = button.get_global_rect().get_center()
		if button.is_visible_in_tree() and not button.disabled and area.has_point(center) and center.y < area.position.y + area.size.y * 0.6:
			return button
	return null

func _run() -> void:
	root.size = Vector2i(1280, 600)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	assert(main.find_child("DesplazamientoTactil", false, false) != null)
	var board = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.new_game(0, false, true, false, false, true, true, 0, 7)
	await process_frame
	main._open_command_menu()
	main.command_menu.tabs.current_tab = 2
	for i in range(6):
		await process_frame
	var box: ScrollContainer = _scrollable(main.command_menu)
	assert(box != null)
	# Touch screens show no scroll bars at all (Edwin: "sin estos scrollbar").
	var assist = main.find_child("DesplazamientoTactil", false, false)
	var bar_before: float = box.get_v_scroll_bar().get_combined_minimum_size().x
	assist.hide_scroll_bars()
	await process_frame
	await process_frame
	var bar: ScrollBar = box.get_v_scroll_bar()
	assert(bar_before > 1.0)
	assert(bar.get_combined_minimum_size().x <= 1.0)
	assert(bar.get_theme_stylebox("grabber") is StyleBoxEmpty and bar.get_theme_stylebox("scroll") is StyleBoxEmpty)
	assert(bar.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(bar.max_value - bar.page > 120.0) # still scrollable
	# Lists created later (another menu) lose their bars too.
	var later := ScrollContainer.new()
	main.add_child(later)
	assert(later.get_v_scroll_bar().get_theme_stylebox("grabber") is StyleBoxEmpty)
	later.queue_free()
	box.scroll_vertical = 0
	await process_frame
	var button: Button = _button_in(box)
	assert(button != null)
	var presses := []
	button.pressed.connect(func(): presses.append(1))
	var start: Vector2 = button.get_global_rect().get_center()
	# Swipe up 220 px starting on the button.
	_touch(start, true)
	await process_frame
	var at := start
	for i in range(11):
		at += Vector2(0, -20)
		_drag(at, Vector2(0, -20))
		await process_frame
	var during: int = box.scroll_vertical
	_touch(at, false)
	for i in range(20):
		await process_frame
	assert(during >= 150)
	assert(box.scroll_vertical >= during) # momentum never jumps back
	assert(presses.is_empty())
	# A plain tap on a visible button still presses it.
	box.scroll_vertical = 0
	await process_frame
	var tap_button: Button = _button_in(box)
	var taps := []
	tap_button.pressed.connect(func(): taps.append(1))
	var tap_at: Vector2 = tap_button.get_global_rect().get_center()
	_touch(tap_at, true)
	await process_frame
	var held: int = box.scroll_vertical # the press also stops any momentum
	_touch(tap_at, false)
	await process_frame
	await process_frame
	assert(taps.size() == 1)
	assert(box.scroll_vertical == held)
	print("PASS touch swipe scroll: swipe on a card button scrolled %d px without pressing it; tap still presses" % during)
	main.queue_free()
	await process_frame
	quit(0)