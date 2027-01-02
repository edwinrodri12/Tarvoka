extends Control

# Edwin asked for the story to look like the skirmish (24-dic). A mission
# answers an order with its new state and nothing else, so its units jumped to
# their tiles and lost life without anybody firing, a whole round of the rival
# at once. The steps come from the rules themselves (ActionTape); this tells
# them one after another, as far as the player can follow them, with the same
# cues that a skirmish gives to its board (TouchBoard): same walk, same shots,
# same blasts and same sounds. Nothing here is saved nor read by any rule.
const Timeline = preload("res://scripts/ui/ActionTimeline.gd")
const Flash = preload("res://scripts/ui/CommanderFlash.gd")
const Timing = preload("res://scripts/ui/HitTiming.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Sfx = preload("res://scripts/audio/SfxPlayerV1.gd")
const COMBAT_EFFECT_SECONDS := 0.55
const NOWHERE := Vector2i(-1,-1)
# A ship or an aircraft without fuel loses life at the end of its turn.
const STRANDED := "SIN COMBUSTIBLE"

var motion_effects: Array[Dictionary] = []
var combat_effects: Array[Dictionary] = []
var mend_effects: Array[Dictionary] = []
var battery_saver := false
# Only the board of a mission is heard: the map editor draws in silence.
var sounds := false:
	set(value):
		sounds = value
		if sounds and _sfx == null:
			_sfx = Sfx.new()
			add_child(_sfx)
var quiet := false # A scene of the story covers the map.
var _sfx: Sfx
var _serial := 0
var _weather := Weather.CLEAR
var _biome := Biomes.TEMPERATE
var _terrain: Array = []

func _init() -> void:
	name = "AccionesDeMision"
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func clear() -> void:
	motion_effects.clear()
	combat_effects.clear()
	mend_effects.clear()

func busy() -> bool:
	return not (motion_effects.is_empty() and combat_effects.is_empty() and mend_effects.is_empty())

# What is heard around: the battlefield on show.
func set_ground(field: Dictionary) -> void:
	_weather = Weather.from_state(field)
	_biome = Biomes.from_state(field)
	_terrain = field.get("terrain",[])

# "before" and "after" are the field as the mission shows it; each sight, what
# is being watched then and now (empty without fog).
func tell(before: Dictionary, sight_before: Dictionary, after: Dictionary, sight: Dictionary, steps: Array) -> void:
	clear()
	var known := {}
	for field in [after,before]:
		for unit in field.get("units",[]):
			known[str(unit["id"])] = unit
	var was: Dictionary = _seen(before,sight_before)
	var routes: Dictionary = _routes(steps,known,was,_seen(after,sight),sight_before,sight)
	var timeline := Timeline.new()
	for step in steps:
		if step["kind"] == "move":
			var cue: Dictionary = routes.get(step["id"],{})
			if not cue.is_empty():
				routes.erase(step["id"])
				timeline.move(cue)
				motion_effects.append(cue)
			continue
		_serial += 1
		if step["kind"] == "mend":
			mend_effects.append(mend(_serial,0,known[step["target"]],step["amount"]))
			continue
		var effect: Dictionary = _shot(step,known,was,sight)
		if effect.is_empty():
			continue
		effect["serial"] = _serial
		if step["kind"] == "strike" and not step["power"].is_empty():
			power(effect,step["power"],combat_effects.size())
		else:
			if step["kind"] == "strike":
				effect["note"] = STRANDED
			timeline.shot(effect)
		combat_effects.append(effect)
	if not mend_effects.is_empty():
		mend_effects[0]["sound"] = "supply"

# The power of a leader, in a mission and in a skirmish: first its card, then
# what it does to each unit. Those that are hit, one right after another.
static func power(effect: Dictionary, leader: String, order: int, wait: float = Flash.BRIEF) -> void:
	effect["power"] = leader
	effect["elapsed"] = -wait-0.18*mini(order,4)

static func mend(serial: int, viewer: int, unit: Dictionary, amount: int, wait: float = Flash.BRIEF) -> Dictionary:
	return {"serial":serial,"viewer":viewer,"id":unit["id"],"cell":unit["pos"],"role":unit.get("role","line"),"amount":amount,"elapsed":-wait}

static func _open(sight: Dictionary, cell: Vector2i) -> bool:
	return sight.is_empty() or sight["visible"].has(cell)

# Living units that the player sees, by their id.
static func _seen(field: Dictionary, sight: Dictionary) -> Dictionary:
	var seen := {}
	for unit in field.get("units",[]):
		if int(unit.get("hp",0)) > 0 and (int(unit.get("faction",-1)) == 0 or _open(sight,unit["pos"])):
			seen[str(unit["id"])] = unit
	return seen

# One walk for everything that a unit covered. It has to begin where the
# player saw it last and end where it stands now, or where it was lost.
static func _routes(steps: Array, known: Dictionary, was: Dictionary, now: Dictionary, sight_before: Dictionary, sight: Dictionary) -> Dictionary:
	var ways := {}
	var ends := {}
	for step in steps:
		if step["kind"] != "move":
			if step.get("destroyed",false):
				ends[step["target"]] = step["at"]
			if step.get("counter_destroyed",false) or step.get("consumed",false):
				ends[step["source"]] = step["from"]
			continue
		var path: Array[Vector2i] = step["path"]
		if not ways.has(step["id"]):
			ways[step["id"]] = {"path":path.duplicate(),"boards":false,"lands":step.get("lands",false)}
		elif ways[step["id"]]["path"].back() == path.front():
			ways[step["id"]]["path"].append_array(path.slice(1))
		else:
			ways[step["id"]]["path"].clear()
		if step.get("boards",false):
			ways[step["id"]]["boards"] = true
			ends[step["id"]] = path.back()
	var routes := {}
	for id: String in ways:
		var path: Array[Vector2i] = ways[id]["path"]
		if path.size() < 2 or not known.has(id):
			continue
		if path.back() != (now[id]["pos"] if now.has(id) else ends.get(id,NOWHERE)):
			continue
		var side: int = known[id]["faction"]
		if was.has(id):
			if was[id]["pos"] != path.front():
				continue
		elif side == 0 and not ways[id]["lands"]:
			continue
		var enters := false
		if side != 0:
			# A rival is followed from the first tile that was being watched
			# all along; until then it is not there.
			var first: int = path.size()
			while first > 0 and _open(sight_before,path[first-1]) and _open(sight,path[first-1]):
				first -= 1
			if first == path.size():
				continue
			enters = not was.has(id) and not ways[id]["lands"]
			if enters and first == 0:
				first = path.size()-1 # Watched, and yet hidden: a submarine.
			path = path.slice(first)
			if path.size() == 1:
				path.append(path[0])
		var tiles: int = path.size()-1
		routes[id] = {"id":id,"from":path.front(),"to":path.back(),"path":path,
			"duration":Timeline.walk(tiles,side == 0),
			"elapsed":0.0,"viewer":0,"side":side,"role":known[id]["role"],"ai":side != 0,
			"enters":enters,"boards":ways[id]["boards"]}
	return routes

# A shot at somebody the player sees. From out of sight it comes from nowhere
# and says nothing of who fired, as in a skirmish.
static func _shot(step: Dictionary, known: Dictionary, was: Dictionary, sight: Dictionary) -> Dictionary:
	var target: String = step["target"]
	if not known.has(target):
		return {}
	var hit: Dictionary = known[target]
	if int(hit["faction"]) != 0 and not was.has(target) and not _open(sight,step["at"]):
		return {}
	var effect := {"viewer":0,"actor_id":"","target_id":target,"origin":NOWHERE,"target":step["at"],"elapsed":0.0,
		"destroyed":step["destroyed"],"attacker_role":"","defender_role":hit["role"],"damage":step["damage"],
		"counter_damage":0,"counter_destroyed":false,"consumed":false}
	var source: String = step.get("source","")
	if known.has(source):
		var shooter: Dictionary = known[source]
		if int(shooter["faction"]) == 0 or _open(sight,step["from"]) or (was.has(source) and was[source]["pos"] == step["from"]):
			effect.merge({"actor_id":source,"origin":step["from"],"attacker_role":shooter["role"],
				"counter_damage":step["counter"],"counter_destroyed":step["counter_destroyed"],"consumed":step["consumed"]},true)
	return effect

# The same clock as BattleHitFeedback3D: one late frame, like the one that
# builds the new picture, swallows no step.
func advance(delta: float) -> void:
	var dt: float = clampf(delta,0.0,Timing.MAX_STEP)
	for cues: Array[Dictionary] in [motion_effects,combat_effects,mend_effects]:
		for i in range(cues.size()-1,-1,-1):
			var cue: Dictionary = cues[i]
			cue["elapsed"] = float(cue["elapsed"])+dt
			if cue["elapsed"] >= 0.0 and not cue.has("heard"):
				cue["heard"] = true
				_play(cue)
			if cue["elapsed"] >= float(cue.get("duration",COMBAT_EFFECT_SECONDS)):
				cues.remove_at(i)

func _play(cue: Dictionary) -> void:
	if not sounds or quiet or not is_visible_in_tree():
		return
	if cue.has("target"):
		_sfx.play_receipt(cue,false,Timing.impact_at(cue["attacker_role"]))
	elif cue.has("amount"):
		if cue.has("sound"):
			_sfx.play_cue(cue["sound"],-14.0)
	elif cue["from"] != cue["to"]:
		var to: Vector2i = cue["to"]
		_sfx.play_move(cue["role"],_weather,str(_terrain[to.y][to.x]) if not _terrain.is_empty() else "",_biome)

# The lorry of the convoy, or the people on their way out.
func escort(kind: String, cell: Vector2i, seconds: float) -> void:
	if not sounds or quiet or not is_visible_in_tree():
		return
	if kind == "convoy":
		_sfx.play_cue("engine_wheeled",-20.0,seconds)
		return
	var steps: String = Sfx.movement_cue("line",_weather,str(_terrain[cell.y][cell.x]),_biome)
	for i in int(seconds/0.24):
		_sfx.enqueue(steps,0.24*i,-22.0-2.0*(i%2))

func _process(_delta: float) -> void:
	if sounds:
		_sfx.prewarm_enabled = not battery_saver
		_sfx.set_weather(_weather,is_visible_in_tree() and not quiet and not _terrain.is_empty(),_biome)
