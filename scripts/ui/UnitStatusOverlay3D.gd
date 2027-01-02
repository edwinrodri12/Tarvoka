extends Control
const Language = preload("res://scripts/lang/Language.gd")

# Edwin (S23 Ultra, 20-dic): "there is no simple, clear indicator of how much
# life my units and the enemy's have" and "with infantry on a building it
# should show how far it is from being conquered". One flat 2D layer over the
# 3D map draws, above every VISIBLE unit model, a health bar with its hit
# points and a capture badge over each visible occupying unit. The scene
# already contains the visibility mask used to render those models.
# Each bar is drawn when what it says changes, and then only carried to where
# its unit is: drawing them all in every frame took longer than all the rest.
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")

const FRIEND := Color("#4FC3F7")
const FOE := Color("#FF5A4F")
const FULL := Color("#43D17A")
const HALF := Color("#F2C14E")
const LOW := Color("#FF5A4F")
const BACK := Color(0.03, 0.06, 0.09, 0.86)

var _holder: Control
var _preview: SubViewport
var _camera: Camera3D
var _units: Array = []
var _captures: Array = []
# From the back to the front: the bars, the captures, and the numbers that this
# control draws itself.
var _bars := Node2D.new()
var _cards := Node2D.new()
# For each unit, in their order: its bar, what it says and where it is.
var _plates: Array[Dictionary] = []
# The captures as they are written now, and when they were drawn.
var _written: Array[Dictionary] = []
var _written_at := -1000
var _area: Rect2
var _stale := true
const PULSE := 50 # ms
# The screen of a flat camera: a point of it and one step along each axis.
var _flat := false
var _origin: Vector2
var _along_x: Vector2
var _along_y: Vector2
var _along_z: Vector2
var show_enemy_health := true
# Story missions name their units in the briefing ("G1", "E"): unit id -> name.
var names: Dictionary = {}
# BattleHitFeedback3D: when each hit lands and what it took.
var feedback: Node3D
# These draw their own damage (their models have damage stages in battle).
const OWN_DAMAGE := ["fighter","loitering","ucav","bomber","missile_boat","submarine",
	"transport_heli","patrol","corvette","usv","frigate","landing_ship"]

func _ready() -> void:
	name = "EstadoUnidades3D"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for part in [_bars, _cards]:
		part.show_behind_parent = true
		add_child(part)
	_cards.draw.connect(_draw_cards)

func bind(holder: Control, preview: SubViewport, camera: Camera3D) -> void:
	_holder = holder
	_preview = preview
	_camera = camera

func clear() -> void:
	_units.clear()
	_captures.clear()
	_stale = true
	queue_redraw()

static func max_hp(unit: Dictionary) -> int:
	var role: String = str(unit.get("role", ""))
	var profile: Dictionary = Roles.PROFILES.get(role, {}) if Roles.PROFILES.has(role) else Roles.Arsenal.profile(role)
	return maxi(int(profile.get("hp", 0)), int(unit.get("hp", 0)))

# Rebuilt after every scene build: which models exist (fog already applied),
# their hit points and which sites can gain points at turn end. The board of
# the story also draws who is lost, or gets into a transport, in the order on
# show ("leaves"): the bar of the former goes down with each hit and is gone.
func refresh(scene: Node3D, state: Dictionary, viewer: int) -> void:
	_units.clear()
	_captures.clear()
	_stale = true
	if not is_instance_valid(scene) or not state.get("units") is Array:
		queue_redraw()
		return
	var by_id := {}
	for unit in state["units"]:
		if unit is Dictionary and int(unit.get("hp", 0)) > 0:
			by_id[str(unit.get("id", ""))] = unit
	var seen_cells := {}
	var anchors := {}
	for child in scene.get_children():
		if not child is Node3D or not str(child.name).begins_with("Unidad3D_"):
			continue
		var model := child as Node3D
		var unit: Dictionary = by_id.get(str(child.name).substr(9), {})
		if unit.is_empty():
			continue
		var friendly: bool = int(unit.get("faction", -1)) == viewer
		var layer: String = Domains.layer(unit)
		var lift: float = 0.95 if layer == "air" else (1.3 if str(unit.get("role", "")) in Roles.INFANTRY else 1.65)
		_units.append({"model": model, "id": str(unit.get("id", "")), "role": str(unit.get("role", "")),
			"hp": 0 if unit.get("leaves") == "fallen" else int(unit["hp"]), "max": max_hp(unit),
			"friendly": friendly, "lift": lift, "nation": nation_tint(state, unit)})
		if layer != "air" and not unit.has("leaves"):
			seen_cells[unit.get("pos")] = unit
			anchors[unit.get("pos")] = model
	var economy: Variant = state.get("economy")
	if state.get("winner",-1)==-1 and economy is Dictionary and economy.get("sites") is Array:
		var piers: Dictionary = {}
		var cells: Dictionary = scene.get_meta("public_cells",{})
		for site in economy["sites"]:
			if not site is Dictionary or not site.get("pos") is Vector2i:
				continue
			var cell: Vector2i = site["pos"]
			if not cells.get(cell,{}).get("visible",false):
				continue
			if site.get("kind") == "shipyard":
				# At sea the infantry stays ashore. Give each badge the
				# same pier and blocker rules used by end_turn.
				for faction in [0,1]:
					if not piers.has(faction):
						piers[faction] = Economy.coastal_capture_cells(state,faction)
					var pier: Variant = piers[faction].get(cell)
					if pier is Vector2i and seen_cells.get(pier,{}).get("faction") == faction:
						cell = pier
						break
			var holder_unit: Dictionary = seen_cells.get(cell, {})
			if holder_unit.is_empty() or not Economy.can_capture(holder_unit):
				continue
			var side: int = int(holder_unit.get("faction", -1))
			if int(site.get("owner", -1)) == side:
				continue
			var anchor: Node3D = anchors[cell]
			# Only the active side adds points at the end of this turn.
			var now: bool = side == int(state.get("faction", -1)) and Economy.Commands.same(economy, holder_unit, Economy.Commands.active(economy))
			var left: int = Economy.capture_left(site, side, str(holder_unit.get("id", "")))
			_captures.append({"model": anchor, "rest": Vector2(anchor.position.x, anchor.position.z),
				"friendly": side == viewer, "now": now,
				"mine": int(site.get("owner", -1)) == viewer,
				"left": left, "strength": Economy.capture_strength(holder_unit)})
	queue_redraw()

# With several commands the frame still tells friend from foe and the badge
# of the hit points takes the colour of the nation, so three rivals can be
# told apart. Transparent in a duel.
static func nation_tint(state: Dictionary, unit: Dictionary) -> Color:
	if not Economy.Commands.present(state.get("economy")):
		return Color.TRANSPARENT
	return Identity.color_for(state, Identity.seat_of(state, unit, int(unit["faction"])))

# Vehicles whose public health is low enough to smoke. With enemy health
# switched off in the skirmish options, theirs is not given away here either.
func wounded() -> Array:
	return _units.filter(func(entry: Dictionary) -> bool:
		return entry["hp"] > 0 and entry["hp"] * 2 <= entry["max"] and entry["role"] not in Roles.INFANTRY \
			and entry["role"] not in OWN_DAMAGE and (entry["friendly"] or show_enemy_health))

func _process(_delta: float) -> void:
	if is_visible_in_tree() and (not _units.is_empty() or not _captures.is_empty() or (feedback != null and feedback.busy())):
		queue_redraw()

# With a flat camera, where a point is on the screen is a sum. Asking the
# engine for every unit in every frame is several times dearer.
func _aim() -> void:
	_flat = is_instance_valid(_camera) and is_instance_valid(_preview) and is_instance_valid(_holder) and _camera.is_inside_tree() \
		and _camera.projection == Camera3D.PROJECTION_ORTHOGONAL and _preview.size.x >= 2 and _preview.size.y >= 2
	if not _flat:
		return
	var grow: Vector2 = _holder.size / Vector2(_preview.size)
	var origin: Vector2 = _camera.unproject_position(Vector3.ZERO)
	_origin = _holder.position + origin * grow
	_along_x = (_camera.unproject_position(Vector3.RIGHT) - origin) * grow
	_along_y = (_camera.unproject_position(Vector3.UP) - origin) * grow
	_along_z = (_camera.unproject_position(Vector3.BACK) - origin) * grow

func _to_screen(world: Vector3) -> Vector2:
	if _flat:
		return _origin + _along_x * world.x + _along_y * world.y + _along_z * world.z
	if not is_instance_valid(_camera) or not is_instance_valid(_preview) or not is_instance_valid(_holder):
		return Vector2.INF
	if _camera.is_position_behind(world) or _preview.size.x < 2 or _preview.size.y < 2:
		return Vector2.INF
	var point: Vector2 = _camera.unproject_position(world) * (_holder.size / Vector2(_preview.size))
	return _holder.position + point

func _scale() -> float:
	return clampf(_holder.size.y * get_window().content_scale_factor / 720.0, 0.8, 1.6)

# What its bar shows now: the hit points, and those that the last hit took.
func _shown(entry: Dictionary) -> Array:
	if feedback == null:
		return [float(entry["hp"]), float(entry["hp"])]
	return feedback.health(entry["id"], entry["hp"])

# Where the health of a unit is written; infinite when it is not.
func _health_at(entry: Dictionary) -> Vector2:
	if not is_instance_valid(entry["model"]) or not entry["model"].is_visible_in_tree():
		return Vector2.INF
	if (not entry["friendly"] and not show_enemy_health) or (entry["hp"] <= 0 and _shown(entry)[0] <= 0.0):
		return Vector2.INF
	var model: Node3D = entry["model"]
	var at: Vector2 = _to_screen(model.global_position + Vector3.UP * float(entry["lift"]) * model.get_parent_node_3d().scale.y)
	if minf(_holder.size.x, _holder.size.y) < 8.0: # Not laid out yet.
		return Vector2.INF
	return at if at.is_finite() and Rect2(_holder.position, _holder.size).grow(-4.0).has_point(at) else Vector2.INF

# What the health and the names cover now, for whoever writes on the map too.
func badges() -> Array[Rect2]:
	var covered: Array[Rect2] = []
	if not is_instance_valid(_holder):
		return covered
	_aim()
	var k: float = _scale()
	for entry in _units:
		var at: Vector2 = _health_at(entry)
		if at.is_finite():
			var up: float = 25.0 if names.has(entry["id"]) else (8.0 if entry["friendly"] else 12.0)
			covered.append(Rect2(at - Vector2(30.0, up) * k, Vector2(60.0, up + (8.0 if entry["friendly"] else 12.0)) * k))
	return covered

func _draw() -> void:
	if not is_instance_valid(_holder):
		return
	var area := Rect2(_holder.position, _holder.size)
	var unit_scale: float = _scale()
	var font: Font = get_theme_default_font()
	_aim()
	# In whole dots of the real screen, for the letters to stay sharp.
	var dot: float = 1.0 / maxf(get_viewport().get_final_transform().get_scale().x, 0.1)
	for i in maxi(_units.size(), _plates.size()):
		if i == _plates.size():
			var bar := Node2D.new()
			_bars.add_child(bar)
			bar.draw.connect(_draw_plate.bind(i))
			_plates.append({"bar": bar, "said": [], "at": Vector2.INF})
		var plate: Dictionary = _plates[i]
		var entry: Dictionary = _units[i] if i < _units.size() else {}
		var at: Vector2 = _health_at(entry) if not entry.is_empty() else Vector2.INF
		if at.is_finite():
			at = at.snapped(Vector2(dot, dot))
			var shown: Array = _shown(entry)
			var said: Array = [shown[0], shown[1], entry["max"], entry["friendly"], entry["nation"], names.get(entry["id"], ""), unit_scale]
			if said != plate["said"]:
				plate["said"] = said
				plate["bar"].queue_redraw()
		if at != plate["at"]:
			plate["at"] = at
			plate["bar"].visible = at.is_finite()
			if at.is_finite():
				plate["bar"].position = at
			_stale = true
	if _stale or area != _area:
		_stale = false
		_area = area
		_written = _tags(area, unit_scale, font)
		_cards.queue_redraw()
		_written_at = Time.get_ticks_msec()
	elif Time.get_ticks_msec() - _written_at >= PULSE and _written.any(func(tag: Dictionary) -> bool: return tag["entry"]["now"]):
		_cards.queue_redraw()
		_written_at = Time.get_ticks_msec()
	if feedback != null:
		for number in feedback.numbers_now():
			var at: Vector2 = _to_screen(number["world"])
			if at.is_finite() and area.has_point(at):
				_draw_number(at, number, unit_scale, font)

func _draw_plate(i: int) -> void:
	var said: Array = _plates[i]["said"]
	if said.is_empty():
		return
	var bar: Node2D = _plates[i]["bar"]
	var font: Font = get_theme_default_font()
	_draw_health(bar, said[0], said[1], int(said[2]), said[3], said[6], font, said[4])
	if not said[5].is_empty():
		_draw_name(bar, said[5], said[6], font)

func _draw_cards() -> void:
	for tag in _written:
		_draw_capture(tag["box"], tag["entry"], _scale(), get_theme_default_font(), tag["brief"])

# The captures that are written now, each with its place. Whoever is still on
# its way to the building has not taken anything yet (a recoil is not a walk).
# A card that would cover another one, or another unit, is a short one; so are
# those that hide more tiles than this of a map seen from afar. The loss of a
# building of one's own may take more room.
const ON_ITS_WAY := 0.6
const TILE := 2.4 # BattleTerrain3D.CELL
const WIDEST := 2.4
const WIDEST_LOSS := 3.2
func _tags(area: Rect2, k: float, font: Font) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _captures.is_empty():
		return out
	_aim()
	for entry in _captures:
		if not is_instance_valid(entry["model"]):
			continue
		var anchor: Node3D = entry["model"]
		if Vector2(anchor.position.x, anchor.position.z).distance_to(entry["rest"]) > ON_ITS_WAY:
			continue
		var at: Vector2 = _to_screen(anchor.global_position + Vector3.UP * 2.35 * anchor.get_parent_node_3d().scale.y)
		if at.is_finite() and area.has_point(at):
			var full: Rect2 = _capture_box(entry, at, area, k, font, false)
			var tile: float = (_to_screen(anchor.global_position + anchor.get_parent_node_3d().global_basis.x * TILE) - _to_screen(anchor.global_position)).length()
			var widest: float = WIDEST_LOSS if bool(entry.get("mine", true)) and not bool(entry["friendly"]) else WIDEST
			out.append({"entry": entry, "at": at, "box": full, "brief": full.size.x > tile * widest})
	if out.is_empty():
		return out
	var bars: Array = []
	for entry in _units:
		var at: Vector2 = _health_at(entry)
		if at.is_finite():
			bars.append([entry["model"], Rect2(at - Vector2(30.0, 8.0) * k, Vector2(60.0, 16.0) * k)])
	for tag in out:
		tag["brief"] = tag["brief"] or out.any(func(other: Dictionary) -> bool: return not is_same(other, tag) and tag["box"].intersects(other["box"])) \
			or bars.any(func(bar: Array) -> bool: return bar[0] != tag["entry"]["model"] and tag["box"].intersects(bar[1]))
	for tag in out:
		if tag["brief"]:
			tag["box"] = _capture_box(tag["entry"], tag["at"], area, k, font, true)
	return out

# Over the unit, and whole: those of the edge of the map do not leave the screen.
func _capture_box(entry: Dictionary, at: Vector2, area: Rect2, k: float, font: Font, brief: bool) -> Rect2:
	var size: Vector2 = _capture_size(entry, k, font, brief)
	var room: Rect2 = area.grow(-3.0 * k)
	return Rect2((at - Vector2(size.x * 0.5, size.y)).clamp(room.position, (room.end - size).max(room.position)), size)

func _draw_name(bar: Node2D, text: String, k: float, font: Font) -> void:
	var size: int = int(round(14.0 * k))
	text = Language.say(text)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var place := Vector2(-width * 0.5, -11.0 * k)
	bar.draw_string_outline(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(round(6.0 * k)), Color(0.02, 0.05, 0.08, 0.95))
	bar.draw_string(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)

# Pops up over the unit when the shot lands, holds, rises and fades.
func _draw_number(at: Vector2, number: Dictionary, k: float, font: Font) -> void:
	var age: float = number["age"]
	var fade: float = 1.0 - smoothstep(0.70, 1.0, age)
	var pop: float = 1.0 + 0.55 * (1.0 - clampf(age / 0.14, 0.0, 1.0))
	var hurt: bool = int(number["damage"]) > 0
	var mend: bool = number["mend"]
	var size: int = int(round((30.0 if hurt or mend else 15.0) * k * pop))
	var tint: Color = Color("#FF5E3A") if hurt else (Color("#7DF5A6") if mend else Color("#D5DDE3"))
	var text: String = Language.say(number["text"])
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var place := Vector2(at.x - width * 0.5, at.y - (8.0 + 30.0 * ease(age, 0.45)) * k)
	draw_string_outline(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(round(7.0 * k)), Color(0.04, 0.02, 0.02, 0.92 * fade))
	draw_string(font, place, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(tint, fade))
	var note: String = number["note"]
	if bool(number["destroyed"]):
		note = "¡DESTRUIDO!" if number["structure"] else ("¡DESTRUIDA!" if note.is_empty() else "¡DESTRUIDA! · "+note)
	if not note.is_empty():
		note = Language.say(note)
		var note_size: int = int(round(14.0 * k))
		var note_width: float = font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, note_size).x
		var under := Vector2(at.x - note_width * 0.5, place.y + 17.0 * k)
		draw_string_outline(font, under, note, HORIZONTAL_ALIGNMENT_LEFT, -1, note_size, int(round(6.0 * k)), Color(0.04, 0.02, 0.02, 0.92 * fade))
		draw_string(font, under, note, HORIZONTAL_ALIGNMENT_LEFT, -1, note_size, Color(Color("#FFE08F"), fade))

func _draw_health(on: Node2D, hp: float, before: float, top: int, friendly: bool, k: float, font: Font, nation: Color = Color.TRANSPARENT) -> void:
	var ratio: float = clampf(hp / float(maxi(top, 1)), 0.0, 1.0)
	var fill: Color = FULL if ratio > 0.6 else (HALF if ratio > 0.3 else LOW)
	var edge: Color = FRIEND if friendly else FOE
	var w: float = 38.0 * k
	var h: float = 6.0 * k
	var badge: float = 15.0 * k
	var bar := Rect2(-w * 0.5 + badge * 0.5, -h * 0.5, w, h)
	on.draw_rect(bar.grow(1.5 * k), BACK)
	if before > hp:
		# What the hit just took, still white for a moment.
		on.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(before / float(maxi(top, 1)), 0.0, 1.0), bar.size.y)), Color(1.0, 0.96, 0.88))
	on.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), fill)
	if top > 1 and top <= 16:
		for i in range(1, top):
			var x: float = bar.position.x + bar.size.x * float(i) / float(top)
			on.draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), BACK, maxf(1.0, k))
	on.draw_rect(bar.grow(1.5 * k), edge, false, maxf(1.0, k))
	# Hit points in a small team-coloured badge left of the bar.
	var box := Rect2(bar.position.x - badge - 2.0 * k, -badge * 0.5, badge, badge)
	var ground: Color = edge.darkened(0.55) if nation.a < 0.5 else nation.darkened(0.30)
	if friendly:
		on.draw_rect(box, ground)
		on.draw_rect(box, edge, false, maxf(1.0, k))
	else:
		# Another shape besides another colour: whoever cannot tell the two
		# colours apart still knows whose it is.
		var c: Vector2 = box.get_center()
		var reach: float = badge * 0.78
		var rhomb := PackedVector2Array([c + Vector2(0, -reach), c + Vector2(reach, 0), c + Vector2(0, reach), c + Vector2(-reach, 0), c + Vector2(0, -reach)])
		on.draw_colored_polygon(rhomb.slice(0, 4), ground)
		on.draw_polyline(rhomb, edge, maxf(1.0, 1.3 * k))
	var size: int = int(round(11.0 * k))
	var text := str(ceili(hp))
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	on.draw_string(font, Vector2(box.get_center().x - tw * 0.5, box.get_center().y + size * 0.36), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)

# Edwin (21-dic): the capture shows "cuánto lleva y cuánto le falta", with
# points (Economy.CAPTURE_POINTS, two turns for a healthy unit). The bar
# fills with the points already taken; the part this turn will add pulses
# while that side is moving; the text says how many turns are left.
static func capture_progress(friendly: bool, now: bool, left: int = Economy.CAPTURE_POINTS,
		strength: int = Economy.CAPTURE_STRENGTH, mine: bool = true) -> Dictionary:
	var total: int = Economy.CAPTURE_POINTS
	left = clampi(left, 1, total)
	strength = maxi(strength, 1)
	var turns: int = ceili(float(left) / float(strength))
	var gain: int = mini(strength, left) if now else 0
	var title: String = "⚑ CONQUISTANDO" if friendly else "⚠ TE ESTÁN CONQUISTANDO"
	var note: String
	if friendly:
		if now:
			note = "Se conquista al terminar este turno" if turns == 1 else "Faltan %d turnos · este suma +%d%%" % [turns, int(round(100.0 * gain / total))]
		else:
			note = "Falta 1 de tus turnos" if turns == 1 else "Faltan %d de tus turnos" % turns
	else:
		if now:
			note = "La pierdes al terminar su turno" if turns == 1 else "Le faltan %d turnos" % turns
		else:
			note = "La pierdes en su próximo turno · ¡expúlsalo!" if turns == 1 else "Le faltan %d turnos · ¡expúlsalo!" % turns
	if not friendly and not mine:
		# Nobody's building yet: a race, not a loss.
		title = "⚑ UN RIVAL CONQUISTA"
		note = ("Suya al terminar su turno" if now else "Suya en su próximo turno") if turns == 1 else "Le faltan %d turnos" % turns
	return {"title": Language.say(title), "left": Language.say(note), "turns": turns, "points_left": left, "gain": gain,
		"percent": int(round(100.0 * float(total - left) / float(total))),
		"after": int(round(100.0 * float(total - left + gain) / float(total)))}

func _capture_info(entry: Dictionary) -> Dictionary:
	return capture_progress(bool(entry["friendly"]), bool(entry["now"]), int(entry.get("left", Economy.CAPTURE_POINTS)),
		int(entry.get("strength", Economy.CAPTURE_STRENGTH)), bool(entry.get("mine", true)))

# The short card: what is taken and how many turns are left, over its bar.
static func capture_brief(info: Dictionary, friendly: bool, mine: bool) -> Array[String]:
	return [("⚠" if mine and not friendly else "⚑") + " %d%%" % int(info["percent"]),
		Language.say("1 turno" if int(info["turns"]) == 1 else "%d turnos" % int(info["turns"]))]

func _capture_size(entry: Dictionary, k: float, font: Font, brief: bool) -> Vector2:
	var info: Dictionary = _capture_info(entry)
	var title_size: int = int(round(12.0 * k))
	var note_size: int = int(round(11.0 * k))
	if brief:
		var words: Array[String] = capture_brief(info, bool(entry["friendly"]), bool(entry.get("mine", true)))
		return Vector2(font.get_string_size(words[0] + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
			+ font.get_string_size(words[1], HORIZONTAL_ALIGNMENT_LEFT, -1, note_size).x + 10.0 * k, title_size + 15.0 * k)
	return Vector2(maxf(160.0 * k, maxf(
		font.get_string_size(info["title"] + "  100%", HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x,
		font.get_string_size(info["left"], HORIZONTAL_ALIGNMENT_LEFT, -1, note_size).x) + 14.0 * k),
		title_size + note_size + 32.0 * k)

func _draw_capture(box: Rect2, entry: Dictionary, k: float, font: Font, brief: bool) -> void:
	var tint: Color = FULL if bool(entry["friendly"]) else FOE
	var info: Dictionary = _capture_info(entry)
	var title_size: int = int(round(12.0 * k))
	var note_size: int = int(round(11.0 * k))
	var pad: float = (5.0 if brief else 7.0) * k
	var bar_h: float = (6.0 if brief else 8.0) * k
	_cards.draw_rect(box, BACK)
	_cards.draw_rect(box, tint, false, maxf(1.0, 1.5 * k))
	var w: float = box.size.x
	var y: float = box.position.y + (pad if not brief else 3.0 * k) + title_size * 0.85
	var words: Array[String] = capture_brief(info, bool(entry["friendly"]), bool(entry.get("mine", true)))
	_cards.draw_string(font, Vector2(box.position.x + pad, y), words[0] if brief else info["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, tint.lightened(0.35))
	_cards.draw_string(font, Vector2(box.position.x + pad, y), words[1] if brief else "%d%%" % int(info["percent"]), HORIZONTAL_ALIGNMENT_RIGHT,
		w - pad * 2.0, note_size if brief else title_size, Color.WHITE)
	# Points taken (solid) · this turn's gain (pulsing) · still missing.
	var bar := Rect2(box.position.x + pad, y + (3.0 if brief else 5.0) * k, w - pad * 2.0, bar_h)
	_cards.draw_rect(bar, Color(0.08, 0.1, 0.12, 0.95))
	var done_w: float = bar.size.x * float(info["percent"]) / 100.0
	var after_w: float = bar.size.x * float(info["after"]) / 100.0
	_cards.draw_rect(Rect2(bar.position, Vector2(done_w, bar_h)), tint)
	if after_w > done_w:
		var pulse: float = 0.35 + 0.3 * (0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.006))
		_cards.draw_rect(Rect2(bar.position + Vector2(done_w, 0), Vector2(after_w - done_w, bar_h)), Color(tint, pulse))
	# One tick per full-health turn (every CAPTURE_STRENGTH points).
	var ticks: int = Economy.CAPTURE_POINTS / Economy.CAPTURE_STRENGTH
	for i in range(1, ticks):
		var x: float = bar.position.x + bar.size.x * float(i) / float(ticks)
		_cards.draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), BACK, maxf(1.0, 1.5 * k))
	_cards.draw_rect(bar, tint, false, maxf(1.0, k))
	if not brief:
		_cards.draw_string(font, Vector2(box.position.x + pad, bar.end.y + 5.0 * k + note_size * 0.85), info["left"],
			HORIZONTAL_ALIGNMENT_LEFT, -1, note_size, Color.WHITE)
