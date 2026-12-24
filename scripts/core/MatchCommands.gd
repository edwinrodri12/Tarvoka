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
const FIELD := "commands"
const TAG := "command"
const MAX_COMMANDS := 4
# Optional: the nation chosen for every command. Appearance only.
const NATIONS := "nations"
# Turn order of each format; "human" are the commands played by people when
# the rest is computer-controlled.
const FORMATS := {
	"1v2": {"sides":[0,1,1], "human":[0]},
	"2v2": {"sides":[0,1,0,1], "human":[0]},
	"coop": {"sides":[0,1,0,1], "human":[0,2]},
	"1v3": {"sides":[0,1,1,1], "human":[0]}
}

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
			if FORMATS[format]["sides"] == economy[FIELD]["sides"]:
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
	for side in [0,1]:
		data["credits"][data["hand"][side]] = economy["credits"][side]
	# A defeated command leaves the war: its buildings are free to conquer.
	for command in range(count(economy)):
		if not fighting(state["units"],command):
			data["credits"][command] = 0
			for site in economy["sites"]:
				if of(site) == command:
					site["owner"] = -1
					site.erase(TAG)
					site.erase("capture")
	data["active"] = following(state)
	state["faction"] = side_of(economy,data["active"])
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
	if not data is Dictionary or data.size() != 5+int(data.has(NATIONS)):
		return false
	for key in ["sides","human","credits","hand"]:
		if not data.get(key) is Array:
			return false
	var total: int = data["sides"].size()
	if total < 3 or total > MAX_COMMANDS or data["human"].size() != total or data["credits"].size() != total or data["hand"].size() != 2:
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

# Every unit answers to a command of its own side, and the turn matches.
static func valid_state(state: Dictionary) -> bool:
	var economy: Variant = state.get("economy")
	if not present(economy):
		return true
	if side_of(economy,active(economy)) != state["faction"]:
		return false
	var total: int = count(economy)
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
	for key in ["sides","credits","hand"]:
		if not data.get(key) is Array or data[key].size() > MAX_COMMANDS:
			return false
		for i in range(data[key].size()):
			if not whole.call(data[key][i]):
				return false
			data[key][i] = int(data[key][i])
	for list in [state["units"],state["economy"]["sites"]]:
		for thing in list:
			if thing.has(TAG):
				if not whole.call(thing[TAG]):
					return false
				thing[TAG] = int(thing[TAG])
	return true
