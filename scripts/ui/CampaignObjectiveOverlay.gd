extends Control

# Names of the mission places over the 3D board, always at a readable size.
# It only writes what the briefing already tells: cell -> text.
const GOLD := Color("#FFD44A")
const ALLY := Color("#8FF0B0")
const RIVAL := Color("#FF9C7A")
const BACK := Color(0.03, 0.08, 0.13, 0.9)

var _holder: Control
var _preview: SubViewport
var _camera: Camera3D
var _places: Array = []

func _init() -> void:
	name = "ObjetivosDeMision"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func bind(holder: Control, preview: SubViewport, camera: Camera3D) -> void:
	_holder = holder
	_preview = preview
	_camera = camera

static func tint(text: String) -> Color:
	return ALLY if text.ends_with("ALIADO") or text.ends_with("✓") else (RIVAL if text.ends_with("RIVAL") else GOLD)

# places: [{"text", "at": world position on the ground}]
func show_places(places: Array) -> void:
	_places = places
	queue_redraw()

func _process(_delta: float) -> void:
	if is_visible_in_tree() and not _places.is_empty():
		queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_holder) or not is_instance_valid(_camera) or _preview.size.x < 2 or _preview.size.y < 2:
		return
	var k: float = clampf(_holder.size.y / 720.0, 0.8, 1.6)
	var font: Font = get_theme_default_font()
	var size: int = int(round(13.0 * k))
	var area := Rect2(_holder.position, _holder.size)
	for place in _places:
		if _camera.is_position_behind(place["at"]):
			continue
		var at: Vector2 = _holder.position + _camera.unproject_position(place["at"]) * (_holder.size / Vector2(_preview.size))
		if not at.is_finite() or not area.has_point(at):
			continue
		var text: String = place["text"]
		var ink: Color = tint(text)
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var box := Rect2(at.x - width * 0.5 - 6.0 * k, at.y + 5.0 * k, width + 12.0 * k, size + 7.0 * k)
		box.position.x = clampf(box.position.x, area.position.x, maxf(area.position.x, area.end.x - box.size.x))
		draw_colored_polygon(PackedVector2Array([at, at + Vector2(-5.0, 6.0) * k, at + Vector2(5.0, 6.0) * k]), ink)
		draw_rect(box, BACK)
		draw_rect(box, ink, false, maxf(1.0, 1.5 * k))
		draw_string(font, Vector2(box.position.x + 6.0 * k, box.position.y + size + 1.0 * k), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)