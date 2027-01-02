extends RefCounted

# Optional length of a battle, so a match on a phone has an end in sight and
# two dug-in armies do not go round in circles for ever. When the last round
# closes, whoever holds more wins: army by what it cost and how healthy it is,
# and buildings. Money in the bank does not count, or hoarding would pay.
# On equal terms another round is played.
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const FIELD := "round_limit"
const OVER := "timed_out" # Side that won on points.
static var CHOICES := [15,25,40]
const BUILDING := 500
const UNPRICED := 250

static func valid(state: Dictionary) -> bool:
	if not state.has(FIELD):
		return not state.has(OVER)
	return state[FIELD] is int and state[FIELD] in CHOICES and state.get("economy") is Dictionary and not Commands.everyone_alone(state["economy"])

# Rounds count from one. Every command plays once in each.
static func current(state: Dictionary) -> int:
	return int(state["economy"]["turn"])/Commands.count(state["economy"])+1

static func last(state: Dictionary) -> bool:
	return state.has(FIELD) and current(state) >= int(state[FIELD])

static func score(state: Dictionary, side: int) -> int:
	var total := 0.0
	for unit in state["units"]:
		if int(unit["faction"]) != side or int(unit["hp"]) <= 0:
			continue
		total += _worth(unit)
		for rider in unit.get("cargo",[]):
			total += _worth(rider)
	for site in state["economy"]["sites"]:
		if int(site["owner"]) == side:
			total += BUILDING
	return roundi(total)

static func _worth(unit: Dictionary) -> float:
	var role: String = str(unit.get("role",""))
	var price: int = Economy.cost(role) if Roles.valid(role) else -1
	var profile: Dictionary = Roles.PROFILES[role] if Roles.PROFILES.has(role) else Roles.Arsenal.profile(role)
	var top: int = maxi(int(profile.get("hp",10)),int(unit["hp"]))
	return float(price if price > 0 else UNPRICED)*float(unit["hp"])/float(top)

# -1 while there are rounds left, or when both hold exactly the same.
static func decided(state: Dictionary) -> int:
	if not state.has(FIELD) or int(state["economy"]["turn"]) < int(state[FIELD])*Commands.count(state["economy"]):
		return -1
	var blue: int = score(state,0)
	var red: int = score(state,1)
	return -1 if blue == red else (0 if blue > red else 1)

# Only between rounds: both sides have had the same number of turns.
static func close_owned(state: Dictionary) -> void:
	if not state.has(FIELD) or int(state["winner"]) != -1 or int(state["economy"]["turn"])%Commands.count(state["economy"]) != 0:
		return
	var side: int = decided(state)
	if side >= 0:
		state[OVER] = side
		state["winner"] = side
		state.erase("opening")