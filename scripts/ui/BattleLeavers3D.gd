extends RefCounted

# An order, or a whole turn that is told, is decided before it is seen: the
# battle that is drawn next no longer has who falls in it, gets into a
# transport or goes out of sight. They are added to that picture, and each one
# leaves it when its moment comes. Presentation only.
var _ones := {} # id -> the unit, as it is drawn.

func is_empty() -> bool:
	return _ones.is_empty()

func clear() -> void:
	_ones.clear()

func has(id: String) -> bool:
	return _ones.has(id)

# The units of the battle that is about to be drawn, with those that are still
# to leave it. "last" are the units of the one on screen, "now" those of the
# next.
func stage(cues: Control, feedback: Node3D, viewer: int, last: Array, now: Array) -> Array:
	var tiles := {}
	for cue in cues.motion_effects:
		if cue.get("boards",false):
			tiles[cue["id"]] = cue["to"]
	for effect in cues.combat_effects:
		tiles.merge(effect.get("fades",{}))
	var fallen: Dictionary = feedback.falls(cues,viewer)
	tiles.merge(fallen,true)
	var known := {}
	for units: Array in [_ones.values(),last,now]:
		for unit in units:
			if tiles.has(unit["id"]) and int(unit["hp"]) > 0:
				known[unit["id"]] = unit
	_ones.clear()
	for id in known:
		var unit: Dictionary = known[id].duplicate(true)
		unit["pos"] = tiles[id]
		unit["leaves"] = "fallen" if fallen.has(id) else "aboard"
		unit["vision"] = 0.0 # It watches nothing any more: sight only counts whole numbers.
		_ones[id] = unit
	return now.filter(func(unit: Dictionary) -> bool: return not _ones.has(unit["id"]))+_ones.values()

# Takes out of the scene whoever has nothing left to do in it.
func part(scene: Node3D, cues: Control, feedback: Node3D) -> void:
	for id: String in _ones.keys():
		if feedback.awaits(id) or (_ones[id]["leaves"] == "aboard" and _acts(cues,id)):
			continue
		_ones.erase(id)
		var gone: Node = scene.get_node_or_null(NodePath("Unidad3D_"+id))
		if gone != null:
			gone.free()

static func _acts(cues: Control, id: String) -> bool:
	return cues.motion_effects.any(func(cue: Dictionary) -> bool: return cue["id"] == id) \
		or cues.combat_effects.any(func(effect: Dictionary) -> bool: return effect.get("fades",{}).has(id))
