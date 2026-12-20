extends Control

# Edwin (S23 Ultra, 20-dic): "there is no simple, clear indicator of how much
# life my units and the enemy's have" and "with infantry on a building it
# should show how far it is from being conquered". One flat 2D layer over the
# 3D map draws, above every VISIBLE unit model, a health bar with its hit
# points, and above every building that will change hands at the end of the
# current turn, a capture badge. It only reads the public scene (fog-filtered
# models) and the state; it never decides anything and never takes input.
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Domains = preload("res://scripts/core/Domains.gd")

const FRIEND := Color("#4FC3F7")
const FOE := Color("#FF5A4F")
const FULL := Color("#43D17A")
const HALF := Color("#F2C14E")
const LOW := Color("#FF5A4F")
const BACK := Color(0.03, 0.06, 0.09, 0.86)
const INFANTRY := ["line", "scout", "assault", "piercer", "engineer"]

var _holder: Control
var _preview: SubViewport
var _camera: Camera3D
var _units: Array = []
var _captures: Array = []
var show_enemy_health := true

func _ready() -> void:
	name = "EstadoUnidades3D"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func bind(holder: Control, preview: SubViewport, camera: Camera3D) -> void:
	_holder = holder
	_preview = preview
	_camera = camera

func clear() -> void:
	_units.clear()
	_captures.clear()
	queue_redraw()

static func max_hp(unit: Dictionary) -> int:
	var role: String = str(unit.get("role", ""))
	var profile: Dictionary = Roles.PROFILES.get(role, {}) if Roles.PROFILES.has(role) else Roles.Arsenal.profile(role)
	return maxi(int(profile.get("hp", 0)), int(unit.get("hp", 0)))

# Rebuilt after every scene build: which models exist (fog already applied),
# their hit points and which sites change owner when the turn ends.
func refresh(scene: Node3D, state: Dictionary, viewer: int) -> void:
	_units.clear()
	_captures.clear()
	if not is_instance_valid(scene) or not state.get("units") is Array:
		queue_redraw()
		return
	var by_id := {}
	for unit in state["units"]:
		if unit is Dictionary and int(unit.get("hp", 0)) > 0:
			by_id[str(unit.get("id", ""))] = unit
	var seen_cells := {}
	for child in scene.get_children():
		if not child is Node3D or not str(child.name).begins_with("Unidad3D_"):
			continue
		var model := child as Node3D
		var unit: Dictionary = by_id.get(str(child.name).substr(9), {})
		if unit.is_empty():
			continue
		var friendly: bool = int(unit.get("faction", -1)) == viewer
		var layer: String = Domains.layer(unit)
		var lift: float = 0.95 if layer == "air" else (1.3 if str(unit.get("role", "")) in INFANTRY else 1.65)
		_units.append({"model": model, "hp": int(unit["hp"]), "max": max_hp(unit),
			"friendly": friendly, "lift": lift})
		if layer != "air":
			seen_cells[unit.get("pos")] = unit
	var economy: Variant = state.get("economy")
	if economy is Dictionary and economy.get("sites") is Array:
		for site in economy["sites"]:
			if not site is Dictionary or not site.get("pos") is Vector2i:
				continue
			var holder_unit: Dictionary = seen_cells.get(site["pos"], {})
			if holder_unit.is_empty() or not Economy.can_capture(holder_unit):
				continue
			var side: int = int(holder_unit.get("faction", -1))
			if int(site.get("owner", -1)) == side:
				continue
			var anchor: Node3D = _site_anchor(scene, site["pos"])
			# Only the side moving now completes the capture at its turn end.
			var now: bool = side == int(state.get("faction", -1))
			_captures.append({"model": anchor, "friendly": side == viewer, "now": now})
	queue_redraw()

static func _site_anchor(scene: Node3D, cell: Vector2i) -> Node3D:
	for child in scene.get_children():
		if child is Node3D and child.get_meta("cell", Vector2i(-9999, -9999)) == cell and str(child.name).begins_with("Unidad3D_"):
			return child
	return null

func _process(_delta: float) -> void:
	if is_visible_in_tree() and (not _units.is_empty() or not _captures.is_empty()):
		queue_redraw()

func _to_screen(world: Vector3) -> Vector2:
	if not is_instance_valid(_camera) or not is_instance_valid(_preview) or not is_instance_valid(_holder):
		return Vector2.INF
	if _camera.is_position_behind(world) or _preview.size.x < 2 or _preview.size.y < 2:
		return Vector2.INF
	var point: Vector2 = _camera.unproject_position(world) * (_holder.size / Vector2(_preview.size))
	return _holder.position + point

func _draw() -> void:
	if not is_instance_valid(_holder):
		return
	var area := Rect2(_holder.position, _holder.size)
	var unit_scale: float = clampf(_holder.size.y / 720.0, 0.8, 1.6)
	var font: Font = get_theme_default_font()
	for entry in _units:
		var model: Node3D = entry["model"]
		if not is_instance_valid(model) or not model.is_visible_in_tree():
			continue
		if not entry["friendly"] and not show_enemy_health:
			continue
		var at: Vector2 = _to_screen(model.global_position + Vector3.UP * float(entry["lift"]))
		if not at.is_finite() or not area.grow(-4.0).has_point(at):
			continue
		_draw_health(at, int(entry["hp"]), int(entry["max"]), bool(entry["friendly"]), unit_scale, font)
	for entry in _captures:
		var anchor: Node3D = entry["model"]
		if not is_instance_valid(anchor):
			continue
		var at: Vector2 = _to_screen(anchor.global_position + Vector3.UP * 2.35)
		if at.is_finite() and area.has_point(at):
			_draw_capture(at, bool(entry["friendly"]), bool(entry["now"]), unit_scale, font)

func _draw_health(at: Vector2, hp: int, top: int, friendly: bool, k: float, font: Font) -> void:
	var ratio: float = clampf(float(hp) / float(maxi(top, 1)), 0.0, 1.0)
	var fill: Color = FULL if ratio > 0.6 else (HALF if ratio > 0.3 else LOW)
	var edge: Color = FRIEND if friendly else FOE
	var w: float = 38.0 * k
	var h: float = 6.0 * k
	var badge: float = 15.0 * k
	var bar := Rect2(at.x - w * 0.5 + badge * 0.5, at.y - h * 0.5, w, h)
	draw_rect(bar.grow(1.5 * k), BACK)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), fill)
	if top > 1 and top <= 16:
		for i in range(1, top):
			var x: float = bar.position.x + bar.size.x * float(i) / float(top)
			draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), BACK, maxf(1.0, k))
	draw_rect(bar.grow(1.5 * k), edge, false, maxf(1.0, k))
	# Hit points in a small team-coloured badge left of the bar.
	var box := Rect2(bar.position.x - badge - 2.0 * k, at.y - badge * 0.5, badge, badge)
	draw_rect(box, edge.darkened(0.55))
	draw_rect(box, edge, false, maxf(1.0, k))
	var size: int = int(round(11.0 * k))
	var text := str(hp)
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(box.get_center().x - tw * 0.5, box.get_center().y + size * 0.36), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)

func _draw_capture(at: Vector2, friendly: bool, now: bool, k: float, font: Font) -> void:
	var tint: Color = FULL if friendly else FOE
	var text: String
	if friendly:
		text = "⚑ CONQUISTA AL TERMINAR ESTE TURNO" if now else "⚑ CONQUISTA AL TERMINAR TU PRÓXIMO TURNO"
	else:
		text = "⚠ EL ENEMIGO LA CONQUISTA AL TERMINAR SU TURNO" if now else "⚠ SI NO LO EXPULSAS, LA PIERDES EN SU PRÓXIMO TURNO"
	var size: int = int(round(12.0 * k))
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var box := Rect2(at.x - tw * 0.5 - 8.0 * k, at.y - size - 6.0 * k, tw + 16.0 * k, size + 10.0 * k)
	draw_rect(box, BACK)
	draw_rect(box, tint, false, maxf(1.0, 1.5 * k))
	draw_string(font, Vector2(box.position.x + 8.0 * k, box.position.y + size + 3.0 * k), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
