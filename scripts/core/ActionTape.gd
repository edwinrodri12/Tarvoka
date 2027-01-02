extends RefCounted

# The steps of one order of a mission: who went over which tiles, who fired at
# whom and what it cost. A mission answers an order with its new state and
# nothing else, so a whole round of the rival was a single jump on screen. The
# board of the story shows these steps instead (CampaignActionShow).
#
# No rule reads the tape and nothing of it is ever part of a mission or of a
# save: a mission is saved as the list of its orders and played again.
# Only the main thread is heard. The computer of a skirmish thinks on another
# one with this same code for moving.
static var recording := false
static var _steps: Array = []

static func begin() -> void:
	_steps = []
	recording = true

# What happened since begin(), and nobody listens any longer.
static func end() -> Array:
	var told: Array = _steps
	_steps = []
	recording = false
	return told

static func listening() -> bool:
	return recording and OS.get_thread_caller_id() == OS.get_main_thread_id()

# `links` leads from every tile to the one before it, as the search of the
# move itself found them.
static func moved(id: String, from: Vector2i, to: Vector2i, links: Dictionary) -> void:
	var path: Array[Vector2i] = [to]
	while path.back() != from:
		if not links.has(path.back()) or path.size() > links.size():
			return
		path.append(links[path.back()])
	path.reverse()
	_steps.append({"kind":"move","id":id,"path":path})

# Into a transport or out of it: a step between its tile and the one beside it.
static func boarded(id: String, from: Vector2i, carrier: Vector2i) -> void:
	var path: Array[Vector2i] = [from,carrier]
	_steps.append({"kind":"move","id":id,"path":path,"boards":true})

static func landed(id: String, carrier: Vector2i, to: Vector2i) -> void:
	var path: Array[Vector2i] = [carrier,to]
	_steps.append({"kind":"move","id":id,"path":path,"lands":true})

# `shot` is the answer of BattleActions.attack to those units. What is told is
# the life that was really lost, never the damage on paper.
static func fired(before: Array, shot: Dictionary, source: String, target: String) -> void:
	var old: Dictionary = _pair(before,source,target)
	var new: Dictionary = _pair(shot["units"],source,target)
	if old.size() < 2 or new.size() < 2:
		return
	var consumed: bool = str(shot.get("consumed_unit_id","")) == source
	var answer: int = mini(int(shot.get("counter_damage",0)),int(old[source]["hp"])-int(new[source]["hp"]))
	_steps.append({"kind":"shot","source":source,"target":target,
		"from":old[source]["pos"],"at":old[target]["pos"],
		"damage":int(old[target]["hp"])-int(new[target]["hp"]),"destroyed":int(new[target]["hp"]) <= 0,
		"counter":answer,"counter_destroyed":answer > 0 and not consumed and int(new[source]["hp"]) <= 0,
		"consumed":consumed})

# The power of a leader hits somebody, and nobody fires; or it mends somebody.
static func struck(unit: Dictionary, left: int, power: String = "") -> void:
	_steps.append({"kind":"strike","target":unit["id"],"at":unit["pos"],"damage":int(unit["hp"])-left,"destroyed":left <= 0,"power":power})

static func mended(unit: Dictionary, left: int) -> void:
	_steps.append({"kind":"mend","target":unit["id"],"at":unit["pos"],"amount":left-int(unit["hp"])})

static func _pair(units: Array, one: String, other: String) -> Dictionary:
	var found := {}
	for unit in units:
		if unit["id"] in [one,other]:
			found[unit["id"]] = unit
	return found
