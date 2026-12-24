extends ColorRect

# Shown while the first 3D battle prepares its unit models, one per frame, and
# then while the graphics driver sees the finished scene for the first time.
# After an install that first drawing compiles every shader (10 s in a single
# frame on the reference PC, under 1 s later on): its meshes are drawn
# little by little so no frame holds all of it. This screen covers and blocks the
# board; it never names what is being prepared. The card behind the bar
# presents the battle (BattleLoadingCard).
const DRAWN_FRAMES := 2
const MODELS_SHARE := 0.6
# A step this quick found its shaders ready: take several kinds next time.
const QUICK_MS := 60.0
const Card = preload("res://scripts/ui/BattleLoadingCard.gd")
const TIP_MS := 3800
var card: Control
var stage: Label
var _tip_since := 0
var bar: ProgressBar
var _total := 0
var _shown := 0
# [mesh, its render layers]. Layers and not visibility: effects, model reuse
# and picking read `visible`, and nothing else in the battle uses layers.
var _pieces: Array = []
var _piece_total := 0
var _rest: Array = []
var _batch := 1
var _step_since := 0
var _done_once := false

func _init() -> void:
	name = "PreparandoBatalla"
	color = Color("#0c1520")
	z_index = 40
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	card = Card.new()
	add_child(card)
	var box := VBoxContainer.new()
	box.name = "Progreso"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = -62
	box.offset_bottom = -20
	stage = Label.new()
	stage.text = "Preparando la batalla"
	stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_theme_font_size_override("font_size", 16)
	stage.add_theme_color_override("font_color", Color("#e8eef4"))
	box.add_child(stage)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(320, 12)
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

# Both stages are the same for every battle: they say nothing about it.
func _narrate() -> void:
	stage.text = "%s  ·  %d %%" % ["Iluminando el campo de batalla" if revealing() else "Preparando la batalla", roundi(bar.value * 100.0)]
	if Time.get_ticks_msec() - _tip_since >= TIP_MS:
		_tip_since = Time.get_ticks_msec()
		# From the one on screen, so that the next is always another.
		card.turn_tip(card._shown_tip+1)

func present(state: Dictionary, viewer: int, against_ai: bool) -> void:
	card.present(state, viewer, against_ai)
	_tip_since = Time.get_ticks_msec()

func revealing() -> bool:
	return not _pieces.is_empty()

# Once per session, right after the first battle opened under this screen.
# Shaders depend on the kind of material and geometry, not on each mesh: one
# mesh of every kind is drawn first, one per frame, and all the others follow
# together. The number of steps is the number of kinds (a few dozen), however
# slow the device is.
func reveal(scene: Node3D) -> bool:
	if _done_once or not visible or not is_instance_valid(scene):
		return false
	_done_once = true
	var kinds: Dictionary = {}
	var materials: Dictionary = {}
	for mesh in scene.find_children("*", "GeometryInstance3D", true, false):
		if not mesh.is_visible_in_tree():
			continue
		var piece: Array = [mesh, mesh.layers]
		var fresh := false
		for kind in _kinds(mesh, materials):
			if not kinds.has(kind):
				kinds[kind] = true
				fresh = true
		(_pieces if fresh else _rest).append(piece)
		mesh.layers = 0
	_piece_total = _pieces.size() + 1
	_step_since = Time.get_ticks_usec()
	move_to_front()
	return revealing()

# What decides the shader of each surface: switches, modes and which textures
# exist. Colours, numbers and the textures themselves do not.
static func _kinds(node: GeometryInstance3D, materials: Dictionary) -> Array:
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D and node.multimesh != null:
		mesh = node.multimesh.mesh
	var how: Array = [node.get_class(), node.cast_shadow, node.transparency > 0.0]
	if mesh == null:
		return [how]
	var out: Array = []
	for i in mesh.get_surface_count():
		var material: Material = node.material_override
		if material == null and node is MeshInstance3D:
			material = node.get_surface_override_material(i)
		if material == null:
			material = mesh.surface_get_material(i)
		var format: int = mesh.surface_get_format(i) if mesh is ArrayMesh else -1
		out.append(how + [format, _material_kind(material, materials), _material_kind(node.material_overlay, materials)])
	return out

static func _material_kind(material: Material, known: Dictionary) -> int:
	if material == null:
		return 0
	if known.has(material):
		return known[material]
	var parts: Array = [material.get_class()]
	if material is ShaderMaterial:
		parts.append(material.shader)
	else:
		for property in material.get_property_list():
			if property.type == TYPE_BOOL or (property.type == TYPE_INT and property.hint == PROPERTY_HINT_ENUM):
				parts.append(material.get(property.name))
			elif property.type == TYPE_OBJECT and property.name != "next_pass":
				parts.append(material.get(property.name) != null)
	parts.append(_material_kind(material.next_pass, known))
	known[material] = hash(parts)
	return known[material]

# One drawn frame has passed since the previous step.
func step_reveal() -> void:
	var ms := (Time.get_ticks_usec() - _step_since) / 1000.0
	_step_since = Time.get_ticks_usec()
	_batch = mini(_batch * 2, 16) if ms < QUICK_MS else 1
	for i in mini(_batch, _pieces.size()):
		_restore(_pieces.pop_back())
	if _pieces.is_empty():
		for piece in _rest:
			_restore(piece)
		_rest.clear()
	bar.value = maxf(bar.value, 1.0 - (1.0 - MODELS_SHARE) * float(_pieces.size()) / float(maxi(1, _piece_total)))
	_narrate()

# Leaving the battle early: nothing may stay hidden.
func finish() -> void:
	for piece in _pieces + _rest:
		_restore(piece)
	_pieces.clear()
	_rest.clear()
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
	_narrate()
	_shown += 1
	return _shown > DRAWN_FRAMES