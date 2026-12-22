extends ColorRect

# Shown while the first 3D battle prepares its unit models, one per frame, and
# then while the graphics driver sees the finished scene for the first time.
# After an install that first drawing compiles every shader (10 s in a single
# frame on the reference PC, under 1 s later on): its meshes are drawn
# little by little so no frame holds all of it. This screen covers and blocks the
# board; it never names what is being prepared.
const DRAWN_FRAMES := 2
const MODELS_SHARE := 0.6
# A step this quick means its shaders were ready: uncover more next time.
const QUICK_MS := 60.0
var bar: ProgressBar
var _total := 0
var _shown := 0
# [mesh, its render layers]. Layers and not visibility: effects, model reuse
# and picking read `visible`, and nothing else in the battle uses layers.
var _pieces: Array = []
var _piece_total := 0
var _batch := 1
var _step_since := 0
var _done_once := false

func _init() -> void:
	name = "PreparandoBatalla"
	color = Color("#0c1520")
	z_index = 40
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	var title := Label.new()
	title.text = "Preparando la batalla"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#e8eef4"))
	box.add_child(title)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(320, 10)
	bar.show_percentage = false
	bar.max_value = 1.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color("#1e2f41")
	back.set_corner_radius_all(5)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#efab42")
	fill.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	hide()

func revealing() -> bool:
	return not _pieces.is_empty()

# Once per session, right after the first battle opened under this screen.
func reveal(scene: Node3D) -> bool:
	if _done_once or not visible or not is_instance_valid(scene):
		return false
	_done_once = true
	for mesh in scene.find_children("*", "GeometryInstance3D", true, false):
		if mesh.is_visible_in_tree():
			_pieces.append([mesh, mesh.layers])
			mesh.layers = 0
	_piece_total = _pieces.size()
	_step_since = Time.get_ticks_usec()
	move_to_front()
	return revealing()

# One drawn frame has passed since the previous step.
func step_reveal() -> void:
	var ms := (Time.get_ticks_usec() - _step_since) / 1000.0
	_batch = mini(_batch * 2, 256) if ms < QUICK_MS else 1
	_step_since = Time.get_ticks_usec()
	for i in mini(_batch, _pieces.size()):
		_restore(_pieces.pop_back())
	bar.value = maxf(bar.value, 1.0 - (1.0 - MODELS_SHARE) * float(_pieces.size()) / float(maxi(1, _piece_total)))

# Leaving the battle early: nothing may stay hidden.
func finish() -> void:
	for piece in _pieces:
		_restore(piece)
	_pieces.clear()
	hide()

static func _restore(piece: Array) -> void:
	if is_instance_valid(piece[0]):
		piece[0].layers = piece[1]

# Report how many models are left. True when the screen has already been on
# display long enough for the caller to do one long step.
func advance(left: int) -> bool:
	if not visible:
		_total = left
		_shown = 0
		show()
		move_to_front()
	# An enemy turn can bring new units into view: never run backwards.
	_total = maxi(_total, left)
	bar.value = maxf(bar.value if _shown > 0 else 0.0, MODELS_SHARE * (1.0 - float(left) / float(_total)))
	_shown += 1
	return _shown > DRAWN_FRAMES