extends "res://tests/test_campaign_power.gd"

# The difficulty of the story. Every mission can be won at every level inside
# its rounds, waiting loses exactly when they run out, the level is saved with
# the orders, and a mission saved before there were levels stays as it was.
const Level = preload("res://scripts/core/CampaignLevel.gd")
const Ways = preload("res://tests/campaign_level_routes.gd")
const Ground = preload("res://scripts/core/CampaignGroundField.gd")
const Cards = preload("res://scripts/core/CampaignCards.gd")
const Strait = preload("res://tests/test_campaign_strait_mission.gd")
const Lost = preload("res://tests/test_campaign_missing_convoy.gd")
const LEVELS: Array[String] = ["","recluta","veterano","estratega"]
# What the player is told, written here again: the attack of the rival.
const POINTS := {"":0,"recluta":-2,"veterano":1,"estratega":2}

# The first chapters give their orders one method at a time.
const EARLY := {
	2:[["move","C02_S1",Vector2i(4,3)],["move","C02_S2",Vector2i(4,4)],["end_turn"],["move","C02_S1",Vector2i(5,2)],
		["move","C02_S2",Vector2i(7,4)],["end_turn"],["move","C02_S1",Vector2i(3,3)],["end_turn"],["move","C02_S1",Vector2i(1,4)],["extract"]],
	3:[["move","C03_E1",Vector2i(3,3)],["move","C03_E2",Vector2i(4,5)],["move","C03_G1",Vector2i(3,5)],["end_turn"],
		["move","C03_E1",Rescue.SUBSTATION],["repair_site","C03_E1","substation"],["move","C03_E2",Rescue.HOSPITAL],
		["repair_site","C03_E2","hospital"],["move","C03_G1",Vector2i(5,5)],["end_turn"],["move","C03_G1",Rescue.EVACUATION],
		["verify_evacuation","C03_G1"]],
	4:[["move","C04_P1",Vector2i(3,3)],["inspect","C04_P1","truck"],["move","C04_G2",Vector2i(5,2)],["move","C04_G1",Vector2i(3,5)],
		["end_turn"],["move","C04_P1",Vector2i(6,3)],["move","C04_G2",Vector2i(7,3)],["inspect","C04_P1","last_signal"],
		["inspect","C04_G2","record"],["end_turn"],["move","C04_P1",Vector2i(6,2)],["move","C04_G2",Vector2i(6,4)],
		["escort","C04_G2",Vector2i(6,3)],["end_turn"],["escort","C04_G2",Vector2i(5,3)],["end_turn"],["move","C04_G2",Vector2i(6,3)],
		["escort","C04_G2",Vector2i(4,3)],["end_turn"],["move","C04_G2",Vector2i(4,2)],["escort","C04_G2",Vector2i(3,2)],["end_turn"],
		["move","C04_G2",Vector2i(3,3)],["escort","C04_G2",Vector2i(2,3)],["end_turn"],["move","C04_G2",Vector2i(2,4)],
		["escort","C04_G2",Vector2i(1,4)]],
	5:[["move","C05_N",Vector2i.ZERO],["capture","C05_N","north"],["move","C05_S",Vector2i.ZERO],["capture","C05_S","south"],
		["choose_route","road"],["escort",Civil.IDS[0],"C05_G",Vector2i(2,4)],["escort",Civil.IDS[1],"C05_R",Vector2i(3,4)],["end_turn"],
		["escort",Civil.IDS[0],"C05_G",Evac.EXIT],["move","C05_R",Vector2i(3,5)],["escort",Civil.IDS[1],"C05_R",Vector2i(2,4)],["end_turn"],
		["move","C05_R",Vector2i(2,5)],["escort",Civil.IDS[1],"C05_R",Evac.EXIT]],
	6:[["move",Supply.TRUCK,Vector2i(4,3)],["supply",Supply.RECIPIENTS[0]],["decide","priority"],["end_turn"],["move",Supply.TRUCK,Vector2i(7,3)],
		["end_turn"],["move",Supply.TRUCK,Vector2i(8,4)],["supply",Supply.RECIPIENTS[1]],["end_turn"],["move",Supply.TRUCK,Vector2i(5,5)],
		["end_turn"],["move",Supply.TRUCK,Supply.BASE]]
}

func _design(rules: Variant) -> int:
	var spec: Variant = null if rules is GDScript else rules.get("spec")
	if spec is Dictionary and not spec.is_empty():
		return spec["limit"]
	var consts: Dictionary = (rules if rules is GDScript else rules.get_script()).get_script_constant_map()
	return consts.get("TURN_LIMIT",consts.get("LIMIT",0))

# To hold out against a rival that cannot win would be no mission.
func _points(level: String, chapter: String) -> int:
	if level == "estratega" and chapter == "C20":
		return 1 # No way to win is known against more.
	return -1 if level == "recluta" and chapter in ["C08","C09","C12","C16"] else POINTS[level]

func _blows(state: Dictionary) -> Array:
	return state["field"]["units"].filter(func(unit): return unit["faction"] == 1 and unit["attack"] > 0).map(func(unit): return unit["attack"])

# Waiting with the rounds of a level: it is lost when they run out, or before.
func _wait(rules: Variant, state: Dictionary, chapter: String, level: String) -> void:
	for guard in range(60):
		if state["status"] != "active":
			break
		var result: Dictionary = rules.end_turn(state) if state.get("history") == null else rules.act(state,"end")
		if not result["valid"] and state.has("history"):
			for choice in ["keep"]+(rules.get("spec").get("choices",{}).keys() if rules.get("spec") is Dictionary else []):
				result = rules.act(state,choice)
				if result["valid"]:
					break
		if not result["valid"]:
			return
		state = result["state"]
	_check(state["status"] in ["lost","failed"],"%s %s is lost by waiting" % [chapter,level])
	_check(state["turn"] <= Level.rounds(level,chapter)+int(not chapter in Level.HOLDS),"%s %s ends in time: round %d of %d" % [chapter,level,state["turn"],Level.rounds(level,chapter)])
	if state.get("failure") in ["deadline","timeout"]:
		_check(state["turn"] >= Level.rounds(level,chapter),"%s %s gives all its rounds: %d of %d" % [chapter,level,state["turn"],Level.rounds(level,chapter)])

func _first_chapters() -> void:
	var missions := {2:Recon,3:Rescue,4:Convoy,5:Evac,6:Supply}
	for number in missions:
		var rules: Variant = missions[number]
		var chapter := "C%02d" % number
		_check(_design(rules) == Level.ROUNDS[chapter],chapter+" the table has the rounds of the mission")
		var posts := {"C05_N":Evac.POSTS["north"],"C05_S":Evac.POSTS["south"]}
		var usual: Array = _blows(rules.start())
		for level in LEVELS:
			var state: Dictionary = Level.open(rules.start(),level,chapter)
			_check(Level.of(state) == level and Level.untouched(state),"%s %s opens at its level" % [chapter,level])
			_check(_blows(state) == usual.map(func(blow): return maxi(1,blow+_points(level,chapter))),"%s %s the rival hits as promised" % [chapter,level])
			var opening: Dictionary = state
			for step in EARLY[number]:
				var given: Array = [state]
				for value in step.slice(1):
					if value is Vector2i:
						value = (posts[step[1]] if value == Vector2i.ZERO else value)+Maps.ORIGIN
					given.append(value)
				var result: Dictionary = rules.callv(step[0],given)
				_check(result["valid"],"%s %s accepts %s" % [chapter,level,step])
				if not result["valid"]:
					break
				state = result["state"]
				_check(rules.decode(rules.encode(state)) == state,"%s %s is saved after %s" % [chapter,level,step])
			_check(state["status"] == "completed" and state["turn"] <= Level.rounds(level,chapter),"%s %s is won: %s in round %d" % [chapter,level,state["status"],state["turn"]])
			if level == "estratega":
				_check(state["turn"] == Level.SHORTEST[chapter],"%s the table has its shortest way: %d" % [chapter,state["turn"]])
			_wait(rules,opening,chapter,level)
			var wire: String = rules.encode(opening)
			_check(level.is_empty() or rules.decode(wire.replace("\"%s\"" % level,"\"imposible\"")).is_empty(),"%s an unknown level is refused" % chapter)
	var battle: Dictionary = Level.open(First.start_c01(),"veterano","C01")
	_check(battle["battle"]["ai_level"] == "veterano" and Level.of(battle) == "veterano" and First.decode(First.encode(battle)) == battle,"C01 uses the level of the computer")
	_check(not Level.open(First.start_c01(),"","C01")["battle"].has("ai_level"),"C01 at the usual level is as it was")

func _missions() -> void:
	var records := {}
	var paths: Dictionary = _routes()
	paths[20] = Strait.ATTACK
	paths[27] = Lost.WINNING
	for number in range(7,51):
		var rules: Variant = load("res://scripts/core/CampaignHarborMission.gd") if number == 7 else _rules(number)
		var chapter := "C%02d" % number
		_check(_design(rules) == Level.ROUNDS[chapter],chapter+" the table has the rounds of the mission")
		var known: Array = Routes.ROUTES[number] if number >= 30 else REINFORCED.get(number,paths.get(number,[]))
		var opening: Dictionary = _open(rules,number,records)
		var usual: Array = _blows(opening)
		var line := chapter
		for level in LEVELS:
			var state: Dictionary = Level.open(opening,level,chapter)
			_check(Level.of(state) == level and Level.untouched(state),"%s %s opens at its level" % [chapter,level])
			_check(_blows(state) == usual.map(func(blow): return maxi(1,blow+_points(level,chapter))),"%s %s the rival hits as promised" % [chapter,level])
			_check(state["field"].get("finishes",false) == (level == "estratega"),"%s %s finishes off only at the highest level" % [chapter,level])
			var limit: int = Level.rounds(level,chapter)
			var won := {}
			var ways := {"conocida":known,"estratega":Ways.ROUTES[number],"propia":Ways.OTHERS.get("%d:%s" % [number,level],[])}
			for name in ways:
				var after: Dictionary = _follow(rules,state,ways[name])
				if after["status"] == "won" and after["turn"] <= limit and (won.is_empty() or after["turn"] < won["turn"]):
					won = after
					won["way"] = name
			line += " | %s %d/%d %s" % [level if level != "" else "soldado",won.get("turn",0),limit,won.get("way","-- NADA --")]
			_check(not won.is_empty(),"%s %s can be won in %d rounds" % [chapter,level,limit])
			if won.is_empty():
				continue
			won.erase("way")
			_check(rules.decode(rules.encode(won)) == won,"%s %s the whole mission is saved and played again" % [chapter,level])
			if level == "estratega":
				_check(won["turn"] == Level.SHORTEST[chapter],"%s the table has its shortest way: %d" % [chapter,won["turn"]])
			if level == "" and number >= 14:
				var record: Dictionary = rules.narrative_record(won)
				if not record.is_empty():
					records[number] = record
			_wait(rules,state,chapter,level)
			_saves(rules,state,chapter,level)
		print(line)

func _follow(rules: Variant, state: Dictionary, path: Array) -> Dictionary:
	var by: Vector2i = Maps.origin(state)
	for order in path:
		if state["status"] != "active":
			break
		var result: Dictionary = rules.act(state,_shift(order,by))
		if not result["valid"]:
			break
		state = result["state"]
	return state.duplicate(true)

func _saves(rules: Variant, state: Dictionary, chapter: String, level: String) -> void:
	var wire: String = rules.encode(state)
	_check(rules.decode(wire) == state,"%s %s its start is saved" % [chapter,level])
	if level.is_empty():
		_check(not wire.contains(Level.PREFIX) and not state.has("level"),chapter+" the usual level leaves no trace")
		return
	_check(rules.decode(wire.replace(Level.order(level),Level.order("imposible"))).is_empty(),"%s an unknown level is refused" % chapter)
	_check(rules.decode(wire.replace("\"%s\"" % Level.order(level),"\"%s\",\"%s\"" % [Level.order(level),Level.order(level)])).is_empty(),"%s two levels are refused" % chapter)
	var played: Dictionary = rules.act(state,"end")
	if played["valid"] and played["state"]["status"] == "active":
		_check(not Level.apply(played["state"],Level.order(level),chapter)["valid"] and not Level.untouched(played["state"]),"%s the level is not changed halfway" % chapter)

func _words() -> void:
	var numbers: PackedStringArray = Level.NUMBERS.split(" ")
	for number in range(2,51):
		var chapter := "C%02d" % number
		var usual: int = Level.ROUNDS[chapter]
		var last := 99
		for level in ["recluta","","veterano","estratega"]:
			var now: int = Level.rounds(level,chapter)
			_check(now <= last,"%s %s does not give more rounds than an easier one" % [chapter,level])
			last = now
			_check(chapter in Level.HOLDS or now > Level.SHORTEST[chapter],"%s %s leaves a round to spare" % [chapter,level])
			var card: Dictionary = Cards.card(number)
			var texts: Array = [card["objective"],card["briefing"]]
			if number >= 14 and _rules(number).get("spec") is Dictionary and not _rules(number).get("spec").is_empty():
				texts.append_array([_rules(number).spec["objective"],_rules(number).spec["optional"]])
			for text: String in texts:
				var said: String = Level.say(text,level,chapter)
				for unit in ["rondas","turnos"]:
					for form in ["%d %s" % [usual,unit],"%s %s" % [numbers[usual],unit],"%s %s" % [numbers[usual].capitalize(),unit]]:
						if text.contains(form):
							_check(said.contains(form) == (now == usual),"%s %s says its rounds: %s" % [chapter,level,said])
			var about: String = Level.about(level,chapter)
			_check(about.contains("%d rondas" % now),"%s %s explains itself: %s" % [chapter,level,about])
			_check(about.contains("rival") != (chapter in Level.QUIET),"%s %s speaks of the rival only if it fires" % [chapter,level])
			var force: String = {-2:"pega 2 puntos menos",-1:"pega 1 punto menos",0:"pega con su fuerza normal",1:"pega 1 punto más",2:"pega 2 puntos más"}[_points(level,chapter)]
			_check(chapter in Level.QUIET or about.contains(force),"%s %s tells the force of the rival: %s" % [chapter,level,about])
			_check(about.contains("remata") == (level == "estratega" and not chapter in Level.QUIET and not chapter in Level.PLANNED),"%s %s promises only what happens" % [chapter,level])

func _finisher() -> void:
	var rules: Variant = _rules(10)
	var state: Dictionary = Level.open(_open(rules,10,{}),"estratega","C10")
	var field: Dictionary = state["field"].duplicate(true)
	var shooter: Dictionary = field["units"].filter(func(unit): return unit["id"] == "N")[0]
	var own: Array = field["units"].filter(func(unit): return unit["faction"] == 0).slice(0,2)
	own[0]["hp"] = 10
	own[1]["hp"] = 1
	own[0]["pos"] = shooter["pos"]+Vector2i.LEFT
	own[1]["pos"] = shooter["pos"]+Vector2i.DOWN
	var plan: Array = [own[0]["id"],own[1]["id"]]
	_check(Ground.targets(field,shooter["id"],plan)[0] == own[1]["id"],"the highest level finishes off the wounded first")
	field.erase("finishes")
	_check(Ground.targets(field,shooter["id"],plan) == plan,"the others follow the plan")

func _initialize() -> void:
	Maps.edition = Maps.LATEST
	_first_chapters()
	_missions()
	_words()
	_finisher()
	print("%s campaign levels: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures > 0 else 0)