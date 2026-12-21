extends SceneTree

# Edwin (21-dic): conquering a building takes points, not one turn.
# 20 points; a healthy infantry unit removes 10 at the end of each of its
# side's turns (two turns), a damaged one fewer (longer). The progress belongs
# to that unit: leaving, dying or being replaced starts the count again.
# Same authority for human, AI, saves and fog projection.
const Session = preload("res://scripts/core/BattleSession.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const BasicAI = preload("res://scripts/core/BasicAI.gd")

var checks := 0
var failures := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL capture points: ", what)

func _site(state: Dictionary, cell: Vector2i) -> Dictionary:
	for site in state["economy"]["sites"]:
		if site["pos"] == cell:
			return site
	return {}

func _unit(state: Dictionary, id: String) -> Dictionary:
	for unit in state["units"]:
		if str(unit["id"]) == id:
			return unit
	return {}

func _end(state: Dictionary) -> Dictionary:
	var result: Dictionary = Session.end_turn(state)
	check(result["valid"], "end turn valid")
	return result["state"]

func _initialize() -> void:
	var terrain: Array = Scenarios.terrain(0)
	var city := Vector2i(3, 4)
	var start: Dictionary = Session.start([
		Roles.make_unit("A", 0, city, "line"),
		Roles.make_unit("B", 0, city + Vector2i(0, 1), "line"),
		Roles.make_unit("X", 1, Vector2i(8, 3), "line")], terrain, 0, false, false, true)
	check(int(_site(start, city)["owner"]) == -1, "neutral city")
	check(Economy.capture_strength(_unit(start, "A")) == 10, "healthy strength 10")

	# Two turns for a healthy unit; nothing changes during the rival phase.
	var s1: Dictionary = _end(start)
	check(_site(s1, city)["capture"] == {"side": 0, "left": 10, "unit": "A"}, "first turn takes 10")
	var s2: Dictionary = _end(s1)
	check(_site(s2, city)["capture"]["left"] == 10, "rival phase keeps progress")
	var s3: Dictionary = _end(s2)
	check(int(_site(s3, city)["owner"]) == 0 and not _site(s3, city).has("capture"), "second turn captures")

	# Damaged unit: 4/10 hp removes 4 points per turn, five turns in total.
	var hurt: Dictionary = start.duplicate(true)
	_unit(hurt, "A")["hp"] = 4
	check(Economy.capture_strength(_unit(hurt, "A")) == 4, "damaged strength 4")
	var turns := 0
	var st: Dictionary = hurt
	while int(_site(st, city)["owner"]) != 0 and turns < 12:
		st = _end(_end(st))
		turns += 1
	check(turns == 5, "damaged unit needs 5 turns (%d)" % turns)

	# Leaving resets: progress is erased at the next turn end.
	var left_state: Dictionary = s1.duplicate(true)
	_unit(left_state, "A")["pos"] = city + Vector2i(-1, 0)
	var after_leave: Dictionary = _end(left_state)
	check(not _site(after_leave, city).has("capture"), "leaving erases progress")
	# Coming back starts again from 20.
	_unit(after_leave, "A")["pos"] = city
	var again: Dictionary = _end(_end(after_leave))
	check(_site(again, city)["capture"]["left"] == 10 and int(_site(again, city)["owner"]) == -1, "return restarts")

	# Death resets during the rival phase.
	var dead: Dictionary = s1.duplicate(true)
	_unit(dead, "A")["hp"] = 0
	check(not _site(_end(dead), city).has("capture"), "death erases progress")

	# A different unit replacing the first one starts from zero.
	var swap: Dictionary = _end(s1)
	_unit(swap, "A")["pos"] = city + Vector2i(-1, 0)
	_unit(swap, "B")["pos"] = city
	var swapped: Dictionary = _end(swap)
	check(_site(swapped, city)["capture"] == {"side": 0, "left": 10, "unit": "B"}, "replacement restarts")
	check(int(_site(swapped, city)["owner"]) == -1, "replacement does not inherit")

	# Saves keep the progress exactly; forged progress is rejected.
	check(Codec.decode(Codec.encode(s1)) == s1, "save round trip")
	var json: Dictionary = JSON.parse_string(Codec.encode(s1))
	for forged in [{"side": 0, "left": 25, "unit": "A"}, {"side": 0, "left": 0, "unit": "A"},
			{"side": 2, "left": 5, "unit": "A"}, {"side": 0, "left": 5}, {"side": 0, "left": 5, "unit": ""},
			{"side": 0, "left": 5.5, "unit": "A"}, "free"]:
		var bad: Dictionary = json.duplicate(true)
		for site in bad["economy"]["sites"]:
			if int(site["pos"][0]) == city.x and int(site["pos"][1]) == city.y:
				site["capture"] = forged
		check(Codec.decode(JSON.stringify(bad)).is_empty(), "forged progress rejected: %s" % str(forged))
	var own_side: Dictionary = s1.duplicate(true)
	_site(own_side, city)["owner"] = 0
	check(Codec.encode(own_side).is_empty(), "progress by the owner itself rejected")
	# An old save (no progress field) still loads and plays.
	check(Codec.decode(Codec.encode(start)) == start, "legacy save without progress")

	# Fog: progress on a site out of sight is not projected to the rival.
	var fog: Dictionary = Session.start([
		Roles.make_unit("A", 0, city, "line"),
		Roles.make_unit("X", 1, Vector2i(9, 7), "scout")], terrain, 0, true, false, true)
	var fogged: Dictionary = _end(fog)
	check(_site(fogged, city).has("capture"), "authority keeps progress under fog")
	var red_view: Dictionary = Vision.observed_state(fogged, 1)
	var red_sees: bool = Vision.visible_cells(fogged, 1).has(city)
	check(red_sees or not _site(red_view, city).has("capture"), "hidden progress not projected")
	var blue_view: Dictionary = Vision.observed_state(fogged, 0)
	check(_site(blue_view, city).has("capture"), "own progress visible to its side")

	# AI parity: the AI keeps its unit on the site until the capture ends.
	var ai_start: Dictionary = Session.start([
		Roles.make_unit("A", 0, Vector2i(0, 0), "line"),
		Roles.make_unit("X", 1, Vector2i(6, 4), "line")], terrain, 1, false, false, true)
	var ai_city := Vector2i(6, 4)
	if _site(ai_start, ai_city).is_empty():
		for site in ai_start["economy"]["sites"]:
			if str(site["kind"]) == "city" and int(site["owner"]) == -1:
				ai_city = site["pos"]
				_unit(ai_start, "X")["pos"] = ai_city
				break
	var ai_state: Dictionary = ai_start
	for i in range(12):
		var acted: Dictionary = BasicAI.step(ai_state)
		if not acted.get("valid", false):
			break
		ai_state = acted["state"]
	check(_unit(ai_state, "X")["pos"] == ai_city, "AI holds the site in its first turn")
	ai_state = _end(ai_state)
	check(_site(ai_state, ai_city)["capture"]["side"] == 1, "AI capture in progress")
	ai_state = _end(ai_state) # blue passes
	for i in range(12):
		var acted: Dictionary = BasicAI.step(ai_state)
		if not acted.get("valid", false):
			break
		ai_state = acted["state"]
	check(_unit(ai_state, "X")["pos"] == ai_city, "AI still holds the site")
	ai_state = _end(ai_state)
	check(int(_site(ai_state, ai_city)["owner"]) == 1, "AI completes the capture in two turns")

	if failures > 0:
		print("capture points: %d of %d checks failed" % [failures, checks])
		quit(1)
		return
	print("PASS capture points: %d checks (two turns, damage, leave, death, replacement, saves, fog, AI)" % checks)
	quit(0)
