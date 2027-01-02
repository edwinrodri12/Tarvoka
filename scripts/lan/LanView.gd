extends RefCounted

# What the second phone receives. Its owner always plays "side 0" on their
# own screen, like in any other match, so the two sides change places. Under
# fog it only carries what that side sees, remembers and owns.
const Visibility = preload("res://scripts/core/Visibility.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Progression = preload("res://scripts/core/FacilityProgression.gd")
const Powers = preload("res://scripts/core/CommanderPowers.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const GUEST := 1

# With several commands each phone has one of them and the board is dealt for
# it: whoever else plays, person or computer, is "the computer" there.
static func dealt(state: Dictionary, command: int) -> Dictionary:
	if command < 0:
		return state
	var result: Dictionary = Commands.seen_from(state,command)
	var economy: Dictionary = result["economy"]
	economy[Commands.FIELD][Commands.NATIONS] = Identity.roster(Identity.from_state(result),Commands.edges(economy),economy[Commands.FIELD].get(Commands.NATIONS,[])).duplicate()
	if Commands.everyone_alone(economy) and Visibility.enabled(result):
		Visibility.update_exploration_owned(result)
	return result

static func side_of(board: Dictionary, command: int) -> int:
	return GUEST if command < 0 else Commands.side_of(board["economy"],command)

# "command": which one of a match with several; -1 is the rival of a duel.
static func guest_state(state: Dictionary, command: int = -1) -> Dictionary:
	return filtered(dealt(state,command),command)

static func filtered(state: Dictionary, command: int = -1) -> Dictionary:
	var side: int = side_of(state,command)
	var seen: Dictionary = Visibility.observed_state(state,side)
	if seen.is_empty():
		return {}
	if Visibility.enabled(state):
		# Both players chose or were shown this map before the battle.
		seen["terrain"] = state["terrain"].duplicate(true)
		var empty: Array[Vector2i] = []
		var own := str(side)
		var other := str(1-side)
		seen["explored"] = {own:state.get("explored",{}).get(own,[]).duplicate(),other:empty}
		seen["contacts"] = {own:state.get("contacts",{}).get(own,{}).duplicate(),other:{}}
		for site in seen.get("economy",{}).get("sites",[]):
			if int(site["owner"]) < 0:
				site["owner"] = -1
		for relay in seen.get("control",{}).get("nodes",[]):
			relay["owner"] = maxi(-1,int(relay["owner"]))
		if seen.has("economy"):
			seen["economy"]["credits"][1-side] = 0
			if command >= 0:
				_hide_purses(seen["economy"][Commands.FIELD],side)
			# The commander's meter of the rival is announced when used.
	seen[Identity.STATE_FIELD] = Identity.resolved(state.get(Identity.STATE_FIELD,{}))
	return swapped(seen) if side == GUEST else seen

# Money, memory and distant sieges of the others, left blank in their shape.
static func _hide_purses(data: Dictionary, side: int) -> void:
	for i in range(data["sides"].size()):
		if data["sides"][i] != side:
			data["credits"][i] = 0
	if data.has(Commands.FREE):
		data[Commands.SIEGES] = []
		data[Commands.MEMORY] = range(data["sides"].size()).map(func(_i): return {})

# Exchanges the two sides of a duel. Applying it twice gives the original.
static func swapped(state: Dictionary) -> Dictionary:
	var next: Dictionary = state.duplicate(true)
	next["faction"] = 1-int(state["faction"])
	next["winner"] = _other(state["winner"])
	for field in ["surrendered","timed_out"]:
		if next.has(field):
			next[field] = _other(next[field])
	for unit in next["units"]:
		unit["faction"] = 1-int(unit["faction"])
	for camp in next.get("camps",[]):
		camp["owner"] = _other(camp["owner"])
	if next.has("economy"):
		var economy: Dictionary = next["economy"]
		economy["credits"].reverse()
		if Progression.enabled(economy) and not Commands.present(economy):
			# The first charge depends on who opened: keep it with its owner.
			economy["command_ready"] = economy.get("command_ready",Powers.INITIAL).duplicate()
			economy["command_ready"].reverse()
		if Commands.present(economy):
			var data: Dictionary = economy[Commands.FIELD]
			data["hand"].reverse()
			for list in [Commands.FREE,"sides"]:
				if data.has(list):
					data[list] = data[list].map(func(side): return 1-int(side))
		for site in economy["sites"]:
			site["owner"] = _other(site["owner"])
			if site.has("capture"):
				site["capture"]["side"] = _other(site["capture"]["side"])
	if next.has("control"):
		var control: Dictionary = next["control"]
		control["scores"].reverse()
		if control.has("first_faction"):
			control["first_faction"] = _other(control["first_faction"])
		for relay in control["nodes"]:
			relay["owner"] = _other(relay["owner"])
	if next.has("opening"):
		next["opening"]["starter"] = _other(next["opening"]["starter"])
	for field in ["explored","contacts",Identity.STATE_FIELD]:
		if next.has(field):
			next[field] = {"0":state[field].get("1"),"1":state[field].get("0")}
	return next

static func _other(side: Variant) -> int:
	return 1-int(side) if int(side) in [0,1] else int(side)

# The part of an order of the first phone that its rival may know: enough to
# draw a route, a shot or a camp, only when it happens in sight. "before" and
# "after" are the boards dealt for whoever is going to read it.
static func facts(before: Dictionary, order: Dictionary, result: Dictionary, after: Dictionary = {}, command: int = -1) -> Dictionary:
	if after.is_empty():
		after = result["state"]
	var fog: bool = Visibility.enabled(before)
	var old_sight: Dictionary = Visibility.visible_cells(before,side_of(before,command)) if fog else {}
	var new_sight: Dictionary = Visibility.visible_cells(after,side_of(after,command)) if fog else {}
	var quiet := {"action":"quiet"}
	match order["kind"]:
		"move":
			var from: Variant = _place(before,order["unit"])
			var to: Variant = _place(after,order["unit"])
			if fog and not (old_sight.has(from) and not _under(before,order["unit"],command)) and not (new_sight.has(to) and not _under(after,order["unit"],command)):
				return quiet
			var known := {"action":"move","unit_id":order["unit"]}
			var route: Array = result.get("move_route",[])
			if not fog or (not _under(before,order["unit"],command) and not _under(after,order["unit"],command)) and route.all(func(cell): return old_sight.has(cell) and new_sight.has(cell)):
				known["move_route"] = route.duplicate()
			return known
		"attack":
			var shown := {"action":"attack","attacker_id":order["unit"],"defender_id":order["target"],"damage":result.get("damage",0),"counter_damage":result.get("counter_damage",0)}
			if result.has("consumed_unit_id"):
				shown["consumed_unit_id"] = result["consumed_unit_id"]
			if fog and not old_sight.has(_place(before,order["target"])):
				return quiet
			if fog and (not old_sight.has(_place(before,order["unit"])) or _under(before,order["unit"],command)):
				shown["attacker_id"] = "?" # Somebody out of sight.
				shown.erase("consumed_unit_id")
				shown["counter_damage"] = 0
			return shown
		"deploy_camp","attack_camp":
			var cell: Variant = result.get("camp_pos")
			if fog and not old_sight.has(cell) and not new_sight.has(cell):
				return quiet
			var camp := {"action":order["kind"],"camp_pos":cell,"camp_kind":result.get("camp_kind",""),"damage":result.get("damage",0),"destroyed":result.get("destroyed",false)}
			var author := "unit_id" if order["kind"] == "deploy_camp" else "attacker_id"
			camp[author] = order["unit"] if not fog or old_sight.has(_place(before,order["unit"])) else "?"
			return camp
		"power":
			return {"action":"power","summary":"" if fog else str(result.get("summary",""))}
		"purchase":
			return quiet if fog else {"action":"produce"}
		"embark","unload":
			# The passenger is only named to whoever sees it on the ground.
			var walker: String = order["unit"] if order["kind"] == "embark" else order["target"]
			var place: Variant = _place(before if order["kind"] == "embark" else after,walker)
			var seen: bool = not fog or (old_sight if order["kind"] == "embark" else new_sight).has(place)
			return {"action":order["kind"],"unit_id":walker} if seen else quiet
		"resupply":
			return quiet if fog and not old_sight.has(_place(before,order["unit"])) else {"action":"resupply","unit_id":order["unit"]}
	return quiet

# The author of an order may know everything about its own result except the
# board, which travels already filtered.
const OWN := ["damage","counter_damage","counter_spent","consumed_unit_id","interrupted","move_route","camp_kind","camp_pos","destroyed","cost","ammo","fuel","cargo_ammo","cargo_fuel","source_kind","summary","tier","action","unit_id","role"]
static func own_facts(result: Dictionary) -> Dictionary:
	var known := {}
	for key in OWN:
		if result.has(key):
			known[key] = result[key]
	return known

# A submarine that this phone does not detect.
static func _under(state: Dictionary, unit_id: String, command: int) -> bool:
	for unit in state["units"]:
		if unit["id"] == unit_id:
			return Visibility.submerged(state,side_of(state,command),unit)
	return false

static func _place(state: Dictionary, unit_id: String) -> Variant:
	for unit in state["units"]:
		if unit["id"] == unit_id:
			return unit["pos"]
	return null