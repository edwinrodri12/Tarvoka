extends RefCounted

# Skirmish with more than two commanders (Edwin, 23-dic): 1 against 2, 2
# against 2 and so on. The rules keep their two SIDES: allies share sight,
# never block or shoot each other and win or lose together. Inside a side
# every COMMAND has its own nation, home city, treasury, army and turn.
#
# Everything lives in economy["commands"], unit["command"] and
# site["command"]; a match between two commanders has none of the three and
# plays and saves exactly as before.
const Turns = preload("res://scripts/core/Turns.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const FIELD := "commands"
const TAG := "command"
const MAX_COMMANDS := 8 # As many as nations.
const MAX_TEAM := 4
# Optional: the nation chosen for every command. Appearance only.
const NATIONS := "nations"
# Turn order of each format; "human" are the commands played by people when
# the rest is computer-controlled.
#
# "free" is everybody against everybody. The engine still sees two sides: the
# command being looked at and all the others. The sides are dealt again for
# whoever acts (look_owned), so movement, combat, fog and the computer follow
# their usual rules. Between actions the board is always dealt for viewer().
const FREE := "free" # Edge of the map of every command; marks these matches.
const MEMORY := "memory" # What each command has explored and last seen.
const SIEGES := "sieges" # Captures between two commands on the same side now.
# Leader powers with several commands (24-dic): own turns each one still has
# to wait. A duel keeps "command_ready", counted in half-rounds.
const CHARGE := "charge"
const FIRST_CHARGE := 2
const RECHARGE := 4
const MAX_CELLS := Rules.MAX_AREA
#
# "2v3" is two against three, up to four on each side; "2v3+" the same with
# two people sharing the phone on the first side ("coop" is their "2v2").
# "ffa", "ffa6" and "ffa8" are everybody against everybody.
static var FORMATS: Dictionary = _formats()

static func _formats() -> Dictionary:
	var result: Dictionary = {}
	for total in [4,6,8]:
		result["ffa" if total == 4 else "ffa%d" % total] = {"sides":range(total).map(func(i): return i%2), "human":[0], "free":true}
	for allies in range(1,MAX_TEAM+1):
		for rivals in range(1,MAX_TEAM+1):
			if allies+rivals < 3:
				continue
			# Sides take turns while both have somebody left.
			var sides: Array = []
			for i in range(maxi(allies,rivals)):
				if i < allies:
					sides.append(0)
				if i < rivals:
					sides.append(1)
			result[team_format(allies,rivals)] = {"sides":sides, "human":[0]}
			if allies > 1:
				result[team_format(allies,rivals,true)] = {"sides":sides, "human":[0,sides.find(0,1)]}
	return result

# "" is the duel, which needs none of this.
static func team_format(allies: int, rivals: int, two_people: bool = false) -> String:
	if allies == 1 and rivals == 1:
		return ""
	if two_people and allies == 2 and rivals == 2:
		return "coop"
	return "%dv%d%s" % [allies,rivals,"+" if two_people and allies > 1 else ""]

static func present(economy: Variant) -> bool:
	return economy is Dictionary and economy.has(FIELD)

static func count(economy: Dictionary) -> int:
	return economy[FIELD]["sides"].size() if present(economy) else 2

# Turns a finished ledger into a match of several commands.
static func enroll(economy: Dictionary, format: String, treasuries: Array, all_human: bool = false) -> void:
	var sides: Array = FORMATS[format]["sides"]
	var human: Array = []
	for i in range(sides.size()):
		human.append(all_human or i in FORMATS[format]["human"])
	var purses: Array = treasuries.duplicate()
	var hand: Array = [sides.find(0),sides.find(1)]
	for side in [0,1]:
		economy["credits"][side] = purses[hand[side]]
		purses[hand[side]] = 0
	economy[FIELD] = {"sides":sides.duplicate(), "human":human, "active":0,
		"hand":hand, "credits":purses}
	if FORMATS[format].get("free",false):
		economy[FIELD][FREE] = sides.duplicate()
		economy[FIELD][SIEGES] = []
		economy[FIELD][MEMORY] = []
		for i in range(sides.size()):
			economy[FIELD][MEMORY].append({})

# Whoever plays later sees one more turn begin before its third one.
static func charge_powers(economy: Dictionary) -> void:
	var wait: Array = []
	for i in range(count(economy)):
		wait.append(FIRST_CHARGE+int(i != active(economy)))
	economy[FIELD][CHARGE] = wait

static func everyone_alone(economy: Variant) -> bool:
	return present(economy) and economy[FIELD].has(FREE)

# Sides by place on the map: they never change, unlike those of a free match.
static func edges(economy: Dictionary) -> Array:
	return economy[FIELD].get(FREE,economy[FIELD]["sides"])

# Free match: the command the board is dealt for, alone on its side.
static func focus(economy: Dictionary) -> int:
	var sides: Array = economy[FIELD]["sides"]
	return sides.find(0) if sides.count(0) == 1 else sides.find(1)

# Free match: whose eyes the board uses between actions. The person on duty,
# or the first one still fighting while the computer plays.
static func viewer(state: Dictionary) -> int:
	var economy: Dictionary = state["economy"]
	if human(economy,active(economy)):
		return active(economy)
	var first := -1
	for command in range(count(economy)):
		if human(economy,command):
			if fighting(state["units"],command):
				return command
			first = command if first < 0 else first
	return first if first >= 0 else active(economy)

static func look(state: Dictionary, command: int) -> Dictionary:
	var result: Dictionary = state.duplicate(true)
	look_owned(result,command)
	return result

# Deals the sides again: "command" on its own edge, everybody else opposite.
# The caller owns the state and refreshes the fog of the new board.
static func look_owned(state: Dictionary, command: int) -> void:
	_bank(state)
	_deal(state,command)

# Puts away what only two sides can show at a time: purses and fog memory.
static func _bank(state: Dictionary) -> void:
	var economy: Dictionary = state["economy"]
	var data: Dictionary = economy[FIELD]
	for side in [0,1]:
		data["credits"][data["hand"][side]] = economy["credits"][side]
		economy["credits"][side] = 0
	if not everyone_alone(economy) or not state.get("explored") is Dictionary:
		return
	data[MEMORY][focus(economy)] = memory_of(state)

# What the command the board is dealt for has explored and last seen.
static func memory_of(state: Dictionary) -> Dictionary:
	var side := str(side_of(state["economy"],focus(state["economy"])))
	var width: int = state["terrain"][0].size()
	var cells: Array = []
	for cell: Vector2i in state["explored"].get(side,[]):
		cells.append(cell.y*width+cell.x)
	var seen: Dictionary = {}
	var contacts: Dictionary = state.get("contacts",{}).get(side,{})
	for id in contacts:
		seen[id] = contacts[id].y*width+contacts[id].x
	return {"explored":cells,"contacts":seen}

# Several phones: the battle as the owner of one command has it on their own
# screen, where everybody else is "the computer". The caller filters the fog.
static func seen_from(state: Dictionary, command: int) -> Dictionary:
	var result: Dictionary
	if everyone_alone(state["economy"]):
		result = look(state,command)
		if int(state["winner"]) != -1:
			var last: bool = range(count(state["economy"])).all(func(i): return fighting(state["units"],i) == (i == command))
			var side: int = side_of(result["economy"],command)
			result["winner"] = side if last else 1-side
	else:
		result = state.duplicate(true)
		_bank(result)
	var economy: Dictionary = result["economy"]
	var data: Dictionary = economy[FIELD]
	for i in range(count(economy)):
		data["human"][i] = i == command
	if not everyone_alone(economy):
		_open_purses(result)
	return result

static func _deal(state: Dictionary, command: int) -> void:
	var economy: Dictionary = state["economy"]
	var data: Dictionary = economy[FIELD]
	var side: int = data[FREE][command]
	for i in range(count(economy)):
		data["sides"][i] = side if i == command else 1-side
	var roster: Dictionary = {}
	for unit in state["units"]:
		unit["faction"] = data["sides"][of(unit)]
		roster[unit["id"]] = unit
	# A capture names a side different from the owner's: those between two
	# commands now on the same side wait in "sieges".
	var sites: Array = economy["sites"]
	var captures: Array = []
	for i in range(sites.size()):
		var site: Dictionary = sites[i]
		if site["owner"] != -1:
			site["owner"] = data["sides"][of(site)]
		if site.has("capture"):
			captures.append([i,site["capture"]["unit"],site["capture"]["left"]])
			site.erase("capture")
	captures.append_array(data[SIEGES])
	data[SIEGES] = []
	for capture in captures:
		var site: Dictionary = sites[capture[0]]
		var keeper: Dictionary = roster.get(capture[1],{})
		if keeper.is_empty() or int(keeper["hp"]) <= 0 or of(keeper) == of(site) or site.has("capture"):
			continue
		if site["owner"] == keeper["faction"]:
			data[SIEGES].append(capture)
		else:
			site["capture"] = {"side":keeper["faction"],"left":capture[2],"unit":capture[1]}
	state["faction"] = side_of(economy,active(economy))
	for i in [0,1]:
		data["hand"][i] = _holder(state,i)
		economy["credits"][i] = data["credits"][data["hand"][i]]
		data["credits"][data["hand"][i]] = 0
	if state.has("opening"):
		state["opening"]["starter"] = state["faction"]
	if int(state["winner"]) != -1:
		state["winner"] = winner(state)
	if state.has("explored"):
		var width: int = state["terrain"][0].size()
		var memory: Dictionary = data[MEMORY][command]
		var cells: Array[Vector2i] = []
		for index in memory.get("explored",[]):
			cells.append(Vector2i(index%width,int(index/width)))
		var seen: Dictionary = {}
		for id in memory.get("contacts",{}):
			var index: int = memory["contacts"][id]
			seen[id] = Vector2i(index%width,int(index/width))
		state["explored"] = {str(side):cells,str(1-side):[]}
		state["contacts"] = {str(side):seen,str(1-side):{}}
		data[MEMORY][command] = {}

static func active(economy: Variant) -> int:
	return int(economy[FIELD]["active"]) if present(economy) else -1

static func side_of(economy: Dictionary, command: int) -> int:
	return int(economy[FIELD]["sides"][command])

static func human(economy: Dictionary, command: int) -> bool:
	return bool(economy[FIELD]["human"][command])

# Whose treasury credits[side] shows: the command on turn, or the first
# surviving person of that side while somebody else plays.
static func in_hand(economy: Variant, side: int) -> int:
	return int(economy[FIELD]["hand"][side]) if present(economy) and side in [0,1] else -1

static func of(thing: Dictionary) -> int:
	return int(thing.get(TAG,-1))

# In a match without commands everything of a side belongs to the same one.
static func same(economy: Variant, thing: Dictionary, command: int) -> bool:
	return not present(economy) or of(thing) == command

static func credits(economy: Dictionary, command: int) -> int:
	var side: int = side_of(economy,command)
	return int(economy["credits"][side]) if in_hand(economy,side) == command else int(economy[FIELD]["credits"][command])

static func fighting(units: Array, command: int) -> bool:
	for unit in units:
		if unit is Dictionary and of(unit) == command and int(unit.get("hp",0)) > 0:
			return true
	return false

static func own_units(state: Dictionary) -> Array:
	var command: int = active(state.get("economy"))
	return state["units"] if command < 0 else state["units"].filter(func(unit): return of(unit) == command)

# True while the computer plays: the rival side in a classic match, any
# command without a person in the others.
static func computer_turn(state: Dictionary) -> bool:
	var economy: Variant = state.get("economy")
	if present(economy):
		return not human(economy,active(economy))
	return int(state.get("faction",-1)) == 1

# May the person holding the device give orders now?
static func at_the_controls(state: Dictionary, against_ai: bool) -> bool:
	if not against_ai:
		return true
	return not computer_turn(state) if present(state.get("economy")) else state.get("faction") is int and state["faction"] == 0

static func people(economy: Dictionary) -> int:
	return economy[FIELD]["human"].count(true)

# "Player 2" is the second person of the match, whatever the turn order.
static func player_number(economy: Dictionary) -> int:
	return economy[FIELD]["human"].slice(0,active(economy)+1).count(true)

static func format_of(economy: Variant) -> String:
	if present(economy):
		var close := ""
		for format in FORMATS:
			if FORMATS[format]["sides"] == edges(economy) and FORMATS[format].get("free",false) == everyone_alone(economy):
				var people: Array = range(count(economy)).filter(func(i): return human(economy,i))
				if people == FORMATS[format]["human"]:
					return format
				close = format if close.is_empty() else close
		return close
	return ""

# A side falls with its last unit, or when every person playing on it has
# lost their whole army: nobody has to watch the computer finish alone.
static func winner(state: Dictionary) -> int:
	var result: int = Turns.winner(state["units"])
	var economy: Variant = state.get("economy")
	if everyone_alone(economy):
		return _last_standing(state)
	if result != -1 or not present(economy):
		return result
	for side in [0,1]:
		var people := 0
		var standing := 0
		for command in range(count(economy)):
			if side_of(economy,command) == side and human(economy,command):
				people += 1
				standing += int(fighting(state["units"],command))
		if people > 0 and standing == 0:
			return 1-side
	return -1

# Free match: the last command standing wins. Once nobody who plays is left
# the war is lost, whoever wins it afterwards.
static func _last_standing(state: Dictionary) -> int:
	var economy: Dictionary = state["economy"]
	var standing: Array = range(count(economy)).filter(func(i): return fighting(state["units"],i))
	var persons: Array = range(count(economy)).filter(func(i): return human(economy,i))
	if not persons.is_empty() and not persons.any(func(i): return i in standing):
		return 1-side_of(economy,viewer(state))
	return side_of(economy,standing[0]) if standing.size() == 1 else -1

static func following(state: Dictionary) -> int:
	var economy: Dictionary = state["economy"]
	var total: int = count(economy)
	for step in range(1,total+1):
		var next: int = (active(economy)+step)%total
		if fighting(state["units"],next):
			return next
	return active(economy)

# Ends the turn of the command on duty. The caller owns the state.
static func pass_turn_owned(state: Dictionary) -> void:
	var economy: Dictionary = state["economy"]
	var data: Dictionary = economy[FIELD]
	_bank(state)
	# A defeated command leaves the war: its buildings are free to conquer.
	for command in range(count(economy)):
		if not fighting(state["units"],command):
			data["credits"][command] = 0
			for site in economy["sites"]:
				if of(site) == command:
					site["owner"] = -1
					site.erase(TAG)
					site.erase("capture")
					if site.has("facility_tier"):
						site.erase("facility_tier")
						if site["kind"] == "city":
							site.erase("produced_turn")
	data["active"] = following(state)
	if data.has(CHARGE):
		data[CHARGE][data["active"]] = maxi(0,data[CHARGE][data["active"]]-1)
	if everyone_alone(economy):
		_deal(state,data["active"])
		return
	state["faction"] = side_of(economy,data["active"])
	_open_purses(state)

static func _open_purses(state: Dictionary) -> void:
	var economy: Dictionary = state["economy"]
	var data: Dictionary = economy[FIELD]
	for side in [0,1]:
		data["hand"][side] = _holder(state,side)
		economy["credits"][side] = data["credits"][data["hand"][side]]
		data["credits"][data["hand"][side]] = 0

static func _holder(state: Dictionary, side: int) -> int:
	var economy: Dictionary = state["economy"]
	if side_of(economy,active(economy)) == side:
		return active(economy)
	var best := -1
	var best_rank := -1
	for command in range(count(economy)):
		if side_of(economy,command) == side:
			var rank: int = 2*int(fighting(state["units"],command))+int(human(economy,command))
			if rank > best_rank:
				best = command
				best_rank = rank
	return best

static func valid(economy: Dictionary, most_credits: int) -> bool:
	var data: Variant = economy.get(FIELD)
	if not data is Dictionary or data.size() != 5+int(data.has(NATIONS))+int(data.has(CHARGE))+3*int(data.has(FREE)):
		return false
	for key in ["sides","human","credits","hand"]:
		if not data.get(key) is Array:
			return false
	var total: int = data["sides"].size()
	if total < 3 or total > MAX_COMMANDS or data["human"].size() != total or data["credits"].size() != total or data["hand"].size() != 2:
		return false
	if data.has(CHARGE):
		if not data[CHARGE] is Array or data[CHARGE].size() != total or not economy.get("facility_progression",false):
			return false
		if data[CHARGE].any(func(wait): return not wait is int or wait < 0 or wait > RECHARGE):
			return false
	for i in range(total):
		if not data["sides"][i] is int or data["sides"][i] not in [0,1] or not data["human"][i] is bool:
			return false
		if not data["credits"][i] is int or data["credits"][i] < 0 or data["credits"][i] > most_credits:
			return false
	if 0 not in data["sides"] or 1 not in data["sides"] or not data.get("active") is int or data["active"] < 0 or data["active"] >= total:
		return false
	for side in [0,1]:
		var hand: Variant = data["hand"][side]
		if not hand is int or hand < 0 or hand >= total or data["sides"][hand] != side or data["credits"][hand] != 0:
			return false
	if data["hand"][data["sides"][data["active"]]] != data["active"]:
		return false
	if data.has(FREE) and not _valid_free(economy,total):
		return false
	if data.has(NATIONS):
		if not data[NATIONS] is Array or data[NATIONS].size() != total:
			return false
		for i in range(total):
			var nation: Variant = data[NATIONS][i]
			if not nation is String or nation.is_empty() or nation.length() > 40 or data[NATIONS].find(nation) != i:
				return false
	for site in economy["sites"]:
		if site["owner"] == -1:
			if site.has(TAG):
				return false
		elif not site.get(TAG) is int or site[TAG] < 0 or site[TAG] >= total or data["sides"][site[TAG]] != site["owner"]:
			return false
	return true

static func _index(value: Variant, limit: int) -> bool:
	return value is int and value >= 0 and value < limit

static func _valid_free(economy: Dictionary, total: int) -> bool:
	var data: Dictionary = economy[FIELD]
	for key in [FREE,MEMORY,SIEGES]:
		if not data.get(key) is Array:
			return false
	if data[FREE].size() != total or data[MEMORY].size() != total or data[SIEGES].size() > economy["sites"].size():
		return false
	if data["sides"].count(0) != 1 and data["sides"].count(1) != 1:
		return false
	if data[FREE][focus(economy)] != side_of(economy,focus(economy)):
		return false
	for edge in data[FREE]:
		if not _index(edge,2):
			return false
	for memory in data[MEMORY]:
		if not memory is Dictionary:
			return false
		if memory.is_empty():
			continue
		if memory.size() != 2 or not memory.get("explored") is Array or not memory.get("contacts") is Dictionary or memory["explored"].size() > MAX_CELLS or memory["contacts"].size() > 400:
			return false
		var last := -1
		for index in memory["explored"]:
			if not _index(index,MAX_CELLS) or index <= last:
				return false
			last = index
		for id in memory["contacts"]:
			if not id is String or id.is_empty() or id.length() > 64 or not _index(memory["contacts"][id],MAX_CELLS):
				return false
	for siege in data[SIEGES]:
		if not siege is Array or siege.size() != 3 or not _index(siege[0],economy["sites"].size()) or not siege[1] is String or not _index(siege[2],20) or siege[2] < 1:
			return false
	return true

# Every unit answers to a command of its own side, and the turn matches.
static func valid_state(state: Dictionary) -> bool:
	var economy: Variant = state.get("economy")
	if not present(economy):
		return true
	if side_of(economy,active(economy)) != state["faction"]:
		return false
	var total: int = count(economy)
	if everyone_alone(economy):
		# Field camps belong to a side, and a free match has none that lasts.
		if state.has("camps") or state.has("control"):
			return false
		var cells: int = state["terrain"].size()*state["terrain"][0].size()
		for memory in economy[FIELD][MEMORY]:
			if memory.get("explored",[]).any(func(index): return index >= cells) or memory.get("contacts",{}).values().any(func(index): return index >= cells):
				return false
	for unit in state["units"]:
		if not unit.get(TAG) is int or unit[TAG] < 0 or unit[TAG] >= total or side_of(economy,unit[TAG]) != unit["faction"]:
			return false
	return true

# JSON brings every number back as a float; "whole" is the codec's check.
static func restore(state: Dictionary, whole: Callable) -> bool:
	var data: Variant = state["economy"][FIELD]
	if not data is Dictionary or not whole.call(data.get("active")):
		return false
	data["active"] = int(data["active"])
	for key in ["sides","credits","hand"]+([CHARGE] if data.has(CHARGE) else []):
		if not data.get(key) is Array or data[key].size() > MAX_COMMANDS:
			return false
		for i in range(data[key].size()):
			if not whole.call(data[key][i]):
				return false
			data[key][i] = int(data[key][i])
	if data.has(FREE) and not _restore_free(data,whole):
		return false
	for list in [state["units"],state["economy"]["sites"]]:
		for thing in list:
			if thing.has(TAG):
				if not whole.call(thing[TAG]):
					return false
				thing[TAG] = int(thing[TAG])
	return true

static func _restore_free(data: Dictionary, whole: Callable) -> bool:
	for key in [FREE,MEMORY,SIEGES]:
		if not data.get(key) is Array or data[key].size() > MAX_CELLS:
			return false
	for i in range(data[FREE].size()):
		if not whole.call(data[FREE][i]):
			return false
		data[FREE][i] = int(data[FREE][i])
	for siege in data[SIEGES]:
		if not siege is Array or siege.size() != 3 or not whole.call(siege[0]) or not whole.call(siege[2]):
			return false
		siege[0] = int(siege[0])
		siege[2] = int(siege[2])
	for memory in data[MEMORY]:
		if not memory is Dictionary:
			return false
		var cells: Variant = memory.get("explored",[])
		var seen: Variant = memory.get("contacts",{})
		if not cells is Array or cells.size() > MAX_CELLS or not seen is Dictionary:
			return false
		for i in range(cells.size()):
			if not whole.call(cells[i]):
				return false
			cells[i] = int(cells[i])
		for id in seen:
			if not whole.call(seen[id]):
				return false
			seen[id] = int(seen[id])
	return true
