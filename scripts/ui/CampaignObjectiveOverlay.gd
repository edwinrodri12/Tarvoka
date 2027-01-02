extends Control
const Language = preload("res://scripts/lang/Language.gd")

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
# The health written over the units (UnitStatusOverlay3D).
var status: Control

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

# places: [{"text", "at": the ground just before the name, "middle" and "far":
# the middle of the tile and its far side, "taken": somebody stands on it}]
func show_places(places: Array) -> void:
	_places = places
	queue_redraw()

# A name goes under its place. Where the health of a unit would cover it, on
# the tile if it is empty, and if not beyond it or above whoever is there;
# with no room anywhere else, before them.
static func spot(box: Rect2, middle: float, far: float, taken: bool, covered: Array[Rect2]) -> Rect2:
	var tops: Array[float] = [box.position.y, far - box.size.y]
	for other in covered:
		if other.position.y < middle + box.size.y * 0.5 and other.position.y > far - 2.0 * (middle - far):
			tops.append(other.position.y - box.size.y - 1.0)
	tops.insert(tops.size() if taken else 1, middle - box.size.y * 0.5)
	for top in tops:
		var choice := Rect2(Vector2(box.position.x, top), box.size)
		if not covered.any(func(other): return other.intersects(choice)):
			return choice
	return box

func _seen(world: Vector3) -> Vector2:
	return _holder.position + _camera.unproject_position(world) * (_holder.size / Vector2(_preview.size))

func _process(_delta: float) -> void:
	if is_visible_in_tree() and not _places.is_empty():
		queue_redraw()

func _scale() -> float:
	return clampf(_holder.size.y / 720.0, 0.8, 1.6)

func _letters() -> int:
	return int(round(13.0 * _scale()))

# Every name that can be seen now and its box; "at" only where it goes under
# its place, with the arrow that points to it.
func layout() -> Array[Dictionary]:
	var names: Array[Dictionary] = []
	if not is_instance_valid(_holder) or not is_instance_valid(_camera) or _preview.size.x < 2 or _preview.size.y < 2:
		return names
	var k: float = _scale()
	var area := Rect2(_holder.position, _holder.size)
	var covered: Array[Rect2] = []
	if status != null:
		covered = status.badges()
	var moved: Array[Dictionary] = []
	for place in _places:
		if _camera.is_position_behind(place["at"]):
			continue
		var at: Vector2 = _seen(place["at"])
		if not at.is_finite() or not area.has_point(at):
			continue
		var width: float = get_theme_default_font().get_string_size(Language.say(place["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, _letters()).x
		var box := Rect2(at.x - width * 0.5 - 6.0 * k, at.y + 5.0 * k, width + 12.0 * k, _letters() + 7.0 * k)
		box.position.x = clampf(box.position.x, area.position.x, maxf(area.position.x, area.end.x - box.size.x))
		if covered.any(func(other): return other.intersects(box)):
			moved.append({"text": place["text"], "box": box, "place": place})
		else:
			names.append({"text": place["text"], "box": box, "at": at})
	covered.append_array(names.map(func(name): return name["box"]))
	for name in moved:
		var place: Dictionary = name["place"]
		name["box"] = spot(name["box"], _seen(place["middle"]).y, _seen(place["far"]).y, place["taken"], covered)
		covered.append(name["box"])
	names.append_array(moved)
	return names

func _draw() -> void:
	var names: Array[Dictionary] = layout()
	if names.is_empty():
		return
	var k: float = _scale()
	var size: int = _letters()
	for name in names:
		var ink: Color = tint(name["text"])
		var box: Rect2 = name["box"]
		if name.has("at"):
			draw_colored_polygon(PackedVector2Array([name["at"], name["at"] + Vector2(-5.0, 6.0) * k, name["at"] + Vector2(5.0, 6.0) * k]), ink)
		draw_rect(box, BACK)
		draw_rect(box, ink, false, maxf(1.0, 1.5 * k))
		draw_string(get_theme_default_font(), Vector2(box.position.x + 6.0 * k, box.position.y + size + 1.0 * k), Language.say(name["text"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
