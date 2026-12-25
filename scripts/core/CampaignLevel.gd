extends RefCounted

# How the level of play changes a mission of the story. There the rival
# follows the plan of the mission, so the level moves what the player notices:
# how many rounds there are, how hard the rival hits and whether it finishes
# off the wounded. The screen says it with the figures of that mission, and
# nothing else changes.
#
# It is one more order, the first of the mission: it is saved with the others
# and played again when the mission is resumed, so a mission saved before there
# were levels opens exactly as it was.
const Difficulty = preload("res://scripts/core/Difficulty.gd")

const PREFIX := "nivel:"
# What each level moves: the attack of the rival, the rounds it adds, the share
# of them it leaves and how many, at least, over the shortest way known.
static var BLOW := {"recluta":-2,"veterano":1,"estratega":2}
static var MORE := {"recluta":4}
# A battle between equal fleets: nobody has found how to win it against more.
static var MOST := {"C20":1}
static var SHARE := {"veterano":0.8,"estratega":0.6}
static var SPARE := {"veterano":2,"estratega":1}

# The rounds each mission was designed with. The ones that are won by holding
# out to the last round keep them at every level.
static var ROUNDS := {
	"C02":10,"C03":12,"C04":14,"C05":12,"C06":16,"C07":12,"C08":7,"C09":6,"C10":8,
	"C11":8,"C12":6,"C13":8,"C14":9,"C15":10,"C16":6,"C17":10,"C18":8,"C19":12,"C20":12,
	"C21":10,"C22":8,"C23":9,"C24":7,"C25":8,"C26":12,"C27":13,"C28":9,"C29":8,"C30":8,
	"C31":9,"C32":8,"C33":9,"C34":8,"C35":10,"C36":10,"C37":9,"C38":9,"C39":9,"C40":9,
	"C41":7,"C42":9,"C43":10,"C44":8,"C45":8,"C46":8,"C47":7,"C48":10,"C49":12,"C50":10}
static var HOLDS: Array = ["C08","C09","C12","C16"]
# Rounds of the shortest way known to win each mission at the highest level;
# tests/test_campaign_levels.gd plays them. A deadline always leaves one more.
static var SHORTEST := {
	"C02":4,"C03":3,"C04":8,"C05":3,"C06":5,"C07":8,"C08":7,"C09":6,"C10":3,"C11":2,"C12":6,"C13":4,
	"C14":6,"C15":4,"C16":6,"C17":5,"C18":3,"C19":6,"C20":7,"C21":7,"C22":2,"C23":5,"C24":5,"C25":3,
	"C26":7,"C27":8,"C28":3,"C29":2,"C30":3,"C31":2,"C32":4,"C33":3,"C34":6,"C35":5,"C36":4,"C37":3,
	"C38":2,"C39":3,"C40":3,"C41":2,"C42":2,"C43":4,"C44":6,"C45":5,"C46":3,"C47":2,"C48":5,"C49":3,
	"C50":6}

static func order(level: String) -> String:
	return PREFIX+level

static func is_order(text: String) -> bool:
	return text.begins_with(PREFIX)

static func of(state: Dictionary) -> String:
	return state["battle"].get("ai_level",Difficulty.USUAL) if state.has("battle") else state.get("level",Difficulty.USUAL)

# The rounds of a mission with a deadline, at a level.
static func rounds(level: String, chapter: String) -> int:
	var usual: int = ROUNDS[chapter]
	if chapter in HOLDS or level == Difficulty.USUAL:
		return usual
	if MORE.has(level):
		return usual+MORE[level]
	var least: int = SHORTEST.get(chapter,usual)
	return mini(usual,maxi(ceili(usual*SHARE[level]),least+SPARE[level]))

# The mission keeps its own figure: it is the one of the usual level.
static func limit(state: Dictionary, usual: int, chapter: String) -> int:
	return usual if not state.has("level") else rounds(state["level"],chapter)

# Where the mission is to hold out, a rival that weak would be no rival: doing
# nothing would win. The first level takes only one point there.
static func blow(level: String, chapter: String) -> int:
	if level == "recluta" and chapter in HOLDS:
		return -1
	return mini(int(BLOW.get(level,0)),int(MOST.get(chapter,9)))

static func apply(state: Dictionary, text: String, chapter: String) -> Dictionary:
	var level: String = text.trim_prefix(PREFIX)
	# Some missions open with an order of their own, from what happened before.
	if text != order(level) or not Difficulty.stored(level) or state.has("level") or state.get("status") != "active" or state["turn"] != 1 or state["history"].size() > 1:
		return {"valid":false,"state":state}
	var next: Dictionary = state.duplicate(true)
	next["level"] = level
	for unit in next["field"]["units"]:
		arm(unit,level,chapter)
	if level == "estratega":
		next["field"]["finishes"] = true
	next["history"].append(text)
	return {"valid":true,"state":next}

# A mission about to begin, at the level the player wants.
static func open(state: Dictionary, level: String, chapter: String) -> Dictionary:
	if state.is_empty() or not Difficulty.stored(level):
		return state
	if state.has("history"):
		return apply(state,order(level),chapter)["state"]
	# The first chapters save the mission as it stands, not its orders; the
	# very first one is a battle against the computer, which has its own levels.
	var next: Dictionary = state.duplicate(true)
	if next.has("battle"):
		next["battle"]["ai_level"] = level
		return next
	next["level"] = level
	for unit in next["field"]["units"]:
		arm(unit,level,chapter)
	return next

# For those that count what they save.
static func fits(state: Dictionary, fields: int) -> bool:
	return state.size() == fields+int(state.has("level")) and (not state.has("level") or Difficulty.stored(state["level"]))

static func arm(unit: Dictionary, level: String, chapter: String) -> void:
	if unit["faction"] == 1 and unit["attack"] > 0:
		unit["attack"] = maxi(1,unit["attack"]+blow(level,chapter))

# Nothing has been played yet: changing the level costs nothing.
static func untouched(state: Dictionary) -> bool:
	if state.is_empty():
		return true
	if state.has("history") and state["history"].size() > 1+int(state.has("level")):
		return false
	var turn: int = state["battle"]["turn"] if state.has("battle") else state["turn"]
	var units: Array = state["battle"]["units"] if state.has("battle") else state["field"]["units"]
	return turn == 1 and units.all(func(unit): return not unit.get("acted",false) and not unit.get("moved",false))

# What a level means in a mission, with its own figures.
static func about(level: String, chapter: String) -> String:
	if not ROUNDS.has(chapter):
		return Difficulty.about(level)
	var usual: int = ROUNDS[chapter]
	var now: int = rounds(level,chapter)
	var parts: Array[String] = []
	if chapter in HOLDS:
		parts.append("Resistes %d rondas." % now)
	else:
		parts.append("Tienes %d rondas." % now if now == usual else "Tienes %d rondas en lugar de %d." % [now,usual])
	if chapter not in QUIET:
		var points: int = blow(level,chapter)
		var force := "con su fuerza normal" if points == 0 else "%d punto%s %s" % [absi(points),"" if absi(points) == 1 else "s","más" if points > 0 else "menos"]
		parts.append("El rival pega %s%s." % [force," y remata a quien pueda" if level == "estratega" and chapter not in PLANNED else ""])
	return " ".join(parts)

# Nobody fires at the player in these.
static var QUIET: Array = ["C02","C03","C05","C47"]
# Here the rival always fires at whom the mission says.
static var PLANNED: Array = ["C04","C06","C07","C25","C26","C29","C32","C33","C41"]

# The words of the mission, with the rounds of its level.
const NUMBERS := "cero una dos tres cuatro cinco seis siete ocho nueve diez once doce trece catorce quince dieciséis diecisiete dieciocho diecinueve veinte"

static func say(text: String, level: String, chapter: String) -> String:
	if not ROUNDS.has(chapter) or level == Difficulty.USUAL:
		return text
	var usual: int = ROUNDS[chapter]
	var now: int = rounds(level,chapter)
	var words: PackedStringArray = NUMBERS.split(" ")
	for unit in ["rondas","turnos"]:
		text = text.replace("%d %s" % [usual,unit],"%d %s" % [now,unit])
		text = text.replace("%s %s" % [words[usual],unit],"%s %s" % [words[now],unit])
		text = text.replace("%s %s" % [words[usual].capitalize(),unit],"%s %s" % [words[now].capitalize(),unit])
	return text