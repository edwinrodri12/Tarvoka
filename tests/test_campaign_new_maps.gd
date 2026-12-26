extends SceneTree

# Every story chapter on the map it starts on now (CampaignAtlas): it can be
# won by the rules of the mission, it can be lost by doing nothing, its save
# replays, and a game saved on the first map keeps that map.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Routes = preload("res://tests/campaign_operation_routes.gd")
const Journey = preload("res://tests/campaign_journey.gd")
const First = preload("res://scripts/core/CampaignMission.gd")
const Recon = preload("res://scripts/core/CampaignReconMission.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const Convoy = preload("res://scripts/core/CampaignConvoyMission.gd")
const Evac = preload("res://scripts/core/CampaignEvacuationMission.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const Supply = preload("res://scripts/core/CampaignLogisticsMission.gd")
const Contracts = preload("res://tests/test_campaign_contracts_mission.gd")
const Dam = preload("res://tests/test_campaign_dam_mission.gd")
const Aid = preload("res://tests/test_campaign_humanitarian_mission.gd")

# Large since their first edition: they keep the map of their own script.
const LARGE := [20,27,49]
# Mountain passes, a border and a retreat: few or no buildings on purpose.
const WILD := [8,10,16,17,43]
const WINTER := ["rail","move:R:7:5","escort:R:6:4","end","move:R:6:5","escort:R:5:4","end","move:R:5:5","escort:R:4:4","end",
	"move:R:4:5","escort:R:3:4","end","move:R:3:5","escort:R:2:4","end","move:R:2:5","escort:R:1:4"]

# The same missions with their reinforcements, and those of the rival.
const REINFORCED := {
	8:["move:B:4:2","move:G1:3:1","end","attack:G2:W1","end","advance","move:V1:3:4","attack:B:R1","end","move:V1:3:3",
		"attack:V1:R4","move:G1:4:2","attack:G1:R1","end","move:V1:-1:2","end","end","move:G1:3:2","end"],
	9:["move:R:5:4","end","withdraw","move:G:2:3","end","move:G:3:4","move:V1:0:4","move:B:4:5","end","move:V1:3:3","end",
		"move:G:3:5","move:L:0:4","move:V1:3:4","end","move:V1:0:3","move:G:1:4","end"],
	10:["move:R:5:3","move:P:4:5","end","move:P:5:5","move:V1:6:3","attack:V1:L","move:G:5:4","move:R:6:5","end","move:T:5:3",
		"move:R:6:2","attack:R:W1","move:P:6:3","attack:P:B","move:G:5:5","attack:V1:B","end","move:G:6:3","attack:G:N",
		"attack:R:W1","move:T:6:4","end","attack:G:N","attack:R:W1","move:T:5:5","end"],
	11:["embark:G","move:A:4:3","unload:5:3","hold","move:R:3:3","move:V1:2:3","move:V2:1:3","end","move:A:5:2","move:V1:4:3","attack:V1:N",
		"attack:G:N","move:V2:6:2","end","move:V2:9:2","end"],
	18:["move:B:5:2","move:A:4:2","move:G1:5:1","move:G2:5:6","end","move:B:6:2","move:G1:6:0","attack:B:N","attack:G1:N",
		"attack:G2:S","end","attack:A:D","move:G2:6:5","attack:G2:P","end","move:A:6:4","attack:A:W1","end"],
	41:["move:A:3:2","task:west","move:B:6:2","task:east","move:R:4:2","task:table","move:V1:3:4","end","move:R:5:1","move:V1:4:3",
		"end","task:north","move:V1:4:2","task:liaison"]
}

var early := {}
# A script error leaves a function halfway without a failure of its own.
var finished_early := false
var finished_three := false
var checks := 0
var failures := 0

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL "+what)
		print("FAIL "+what)

# Only the chapters with reinforcements have a third edition.
static func _edition(chapter: String, wanted: int) -> int:
	return wanted if wanted != Maps.LATEST or Maps.REINFORCEMENTS.has(chapter) else Maps.COUNTRY

static func _shift(order: String, by: Vector2i) -> String:
	var parts: PackedStringArray = order.split(":")
	var n: int = parts.size()
	if n < 3 or not parts[n-1].is_valid_int() or not parts[n-2].is_valid_int():
		return order
	parts[n-2] = str(parts[n-2].to_int()+by.x)
	parts[n-1] = str(parts[n-1].to_int()+by.y)
	return ":".join(parts)

func _routes() -> Dictionary:
	return {
		7:["move:P1:7:2","inspect:P1","move:P2:7:6","relief:P2","rigorous","end","move:P2:8:3","intercept:P2",
			"move:P1:7:4","relief:P1","end","end","end","end","end","end","end"],
		8:["move:B:4:5","move:G2:4:4","end","move:G2:4:3","attack:B:R2","end","hold","attack:G2:R1","attack:G1:R1",
			"attack:B:R2","end","attack:G2:R3","attack:G1:R4","end","move:G2:4:4","end","end","end"],
		9:["move:G:3:4","move:L:0:4","end","withdraw","end","move:R:3:3","end","end","end","move:B:3:4","end"],
		10:["move:R:6:2","move:G:6:5","move:T:5:5","end","move:R:6:3","end","end"],
		11:["embark:G","embark:R","move:A:4:3","unload:5:3","hold","end"],
		12:["move:V:4:5","end","attack:V:S","end","attack:V:S","attack:G1:N","end","attack:G1:N","end","attack:G2:P","end","end"],
		13:["fabricate","move:R:3:2","move:G:5:4","aa:R","end","move:N1:6:4","attack:N1:N","end","move:N1:7:3",
			"attack:N1:N","move:G:6:4","end","end"],
		14:["move:B:5:3","move:G:5:4","end","attack:B:N","end","fabricate","escort:G:3:4","attack:B:N","end",
			"attack:N1:P","escort:R:2:4","end","move:R:2:3","escort:R:1:4","end","move:R:1:3","escort:R:0:4"],
		15:["embark:G","move:R:1:4","embark:R","move:P1:4:5","move:P2:6:6","move:D:3:5","end","attack:P1:C","move:P2:5:6",
			"attack:P2:C","move:D:6:5","end","move:D:7:5","unload:8:5","end","move:D:7:2","unload:8:2","attack:G:N","end",
			"move:G:8:4","end"],
		16:["attack:L:E2","end","attack:G2:E3","attack:B:E2","end","attack:L:E4","attack:G1:E1","attack:B:E2","end",
			"attack:G1:E1","end","end","end"],
		17:["move:D:4:2","move:R:3:2","end","move:R:5:2","restore","move:D:7:2","scan:north","end","move:D:7:4","scan:south",
			"move:R:1:2","end","move:D:4:2","move:R:1:5","end","move:D:1:2","extract"],
		18:["move:B:5:2","move:A:4:2","move:G1:5:1","move:G2:5:6","end","move:B:6:2","move:G1:6:0","attack:B:N","attack:G1:N",
			"attack:G2:S","end","attack:A:D","move:G2:6:5","attack:G2:P","end"],
		19:WINTER,
		21:Contracts.FIRST+Contracts.PROTECTED+Contracts.REST+["publish"],
		22:["move:G1:4:2","move:G2:4:6","move:R:3:4","end","negotiate","end"],
		23:Dam.CONTACT+["reserve"]+Dam.AIRLIFT+Dam.RETURN,
		24:["escort:G:5:4","end","move:S:3:4","attack:S:A","move:G:5:5","escort:G:4:4","end","move:S:2:4","attack:S:A",
			"move:G:4:5","escort:G:3:4","end","move:S:2:3","move:G:3:5","escort:G:2:4","end","move:G:2:5","escort:G:1:4","withdraw:G"],
		25:["move:H:4:4","attack:H:Q","end","move:H:2:4","supply:H","move:A:5:2","attack:A:N1","end","move:H:4:4","attack:H:Q",
			"move:A:2:2","supply:A","end","move:A:3:4","end","move:A:3:5","attack:A:N2","end"],
		26:Aid.FIRST+["truce"]+Aid.MIDDLE+Aid.DIRECT,
		28:["relay","move:E:6:5","move:R:7:5","jam","scan","end","move:R:7:2","jam","end","move:R:8:1","extract"],
		29:["move:U:6:3","attack:U:T","move:R:6:4","move:G:6:6","contact:witnesses","end","move:U:8:5","attack:U:N",
			"move:R:7:3","scan:server","end","move:R:8:2","scan:audit","extract"],
	}

func _open(rules: Variant, number: int, records: Dictionary) -> Dictionary:
	if number in [12,25,29]:
		return rules.begin(number == 12)
	return rules.begin(records) if number >= 30 else rules.start()

func _play(rules: Variant, state: Dictionary, path: Array, name: String) -> Dictionary:
	var by: Vector2i = Maps.origin(state)
	for order in path:
		var command: String = _shift(order,by)
		var result: Dictionary = rules.act(state,command)
		if not result["valid"]:
			var units: Array = []
			for unit in state["field"]["units"]:
				units.append("%s%s=%d" % [unit["id"],unit["pos"]-by,unit["hp"]])
			_check(false,"%s order %s refused, round %d %s %s units %s" % [name,order,state["turn"],state["status"],state["failure"]," ".join(units)])
			return state
		state = result["state"]
	return state

# Tiles a ground unit can walk to: the country is one, not loose pockets.
func _connected(terrain: Array, from: Vector2i) -> Dictionary:
	var seen := {from:true}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var next: Vector2i = cell+step
			if Rect2i(Vector2i.ZERO,Maps.SIZE).has_point(next) and not seen.has(next) and terrain[next.y][next.x] != "water":
				seen[next] = true
				queue.append(next)
	return seen

func _look(number: int, state: Dictionary, drawings: Dictionary) -> void:
	var chapter := "C%02d" % number
	var field: Dictionary = Maps._field(state)
	var terrain: Array = field["terrain"]
	_check(Rules.map_size(terrain) == Maps.SIZE and Rules.valid_terrain(terrain),chapter+" has a valid 16 x 12 map")
	_check(not drawings.has(str(terrain)),"%s is not the map of %s" % [chapter,drawings.get(str(terrain),"")])
	drawings[str(terrain)] = chapter
	var kinds := {}
	for row in terrain:
		for tile in row:
			kinds[tile] = int(kinds.get(tile,0))+1
	_check(kinds.size() >= 3,chapter+" mixes terrain")
	var taken := {}
	for unit in field["units"]:
		taken[unit["pos"]] = str(unit["id"])
	for unit in field["units"]:
		if str(unit.get("domain","ground")) == "ground" and terrain[unit["pos"].y][unit["pos"].x] != "water":
			_check(_connected(terrain,unit["pos"]).size() >= 24,"%s %s is not shut in" % [chapter,unit["id"]])
	var sites: Array = Maps.scenery(chapter,state)
	_check(sites.size() >= 3 or number in WILD,chapter+" has settlements")
	for site in sites:
		_check(terrain[site["pos"].y][site["pos"].x] == "plain" and not taken.has(site["pos"]),"%s building at %s is on free ground" % [chapter,site["pos"]])

func _finish(rules: Variant, number: int, state: Dictionary, first: Dictionary) -> void:
	var chapter := "C%02d" % number
	_check(rules.decode(rules.encode(state)) == state,chapter+" save replays on the new map")
	_check(Maps.edition_of(first) == Maps.FIRST and rules.decode(rules.encode(first)) == first,chapter+" old save keeps its map")

func _small() -> void:
	var drawings := {}
	var records := {}
	var paths: Dictionary = _routes()
	for number in range(7,51):
		var rules: Variant = Catalog.mission(number) if number >= 14 else [
			load("res://scripts/core/CampaignHarborMission.gd"),load("res://scripts/core/CampaignPassMission.gd"),
			load("res://scripts/core/CampaignDepotMission.gd"),load("res://scripts/core/CampaignCrossingMission.gd"),
			load("res://scripts/core/CampaignBridgeMission.gd"),load("res://scripts/core/CampaignValleyMission.gd"),
			load("res://scripts/core/CampaignRefineryMission.gd")][number-7]
		var path: Array = Routes.ROUTES[number] if number >= 30 else paths.get(number,[])
		var chapter := "C%02d" % number
		if number in [20,27]:
			_check(Rules.map_size(rules.start()["field"]["terrain"]) == Vector2i(24,18),chapter+" keeps its large map")
			continue
		Maps.edition = Maps.FIRST
		var first: Dictionary = _play(rules,_open(rules,number,records),path,chapter+" first map")
		if REINFORCED.has(number):
			Maps.edition = Maps.COUNTRY
			var second: Dictionary = _play(rules,_open(rules,number,records),path,chapter+" second edition")
			_check(second["status"] == "won" and Maps.edition_of(second) == Maps.COUNTRY,chapter+" is won without reinforcements")
			_check(rules.decode(rules.encode(second)) == second,chapter+" save of the second edition opens again")
			path = REINFORCED[number]
		Maps.edition = Maps.LATEST
		var opening: Dictionary = _open(rules,number,records)
		_check(Maps.edition_of(opening) == _edition(chapter,Maps.LATEST) or number in LARGE,chapter+" starts on the latest edition")
		if not number in LARGE:
			_look(number,opening,drawings)
		var state: Dictionary = _play(rules,opening,path,chapter)
		_check(first["status"] == "won",chapter+" is won on the first map")
		_check(state["status"] == "won",chapter+" is won on the new map: %s %s" % [state["status"],state["failure"]])
		if number in LARGE:
			records[number] = rules.narrative_record(state)
			continue
		_finish(rules,number,state,first)
		var idle: Dictionary = opening
		for _round in range(40):
			if idle["status"] != "active":
				break
			var order := "end"
			if number >= 30 and rules.choice_pending(idle):
				order = rules.spec["choices"].keys()[0]
			var next: Dictionary = rules.act(idle,order)
			if not next["valid"]:
				break
			idle = next["state"]
		_check(idle["status"] != "won",chapter+" is not won by waiting")
		if number >= 30:
			_check(idle["status"] == "lost",chapter+" ends by waiting")
			records[number] = rules.narrative_record(state)
		print("%s: round %d on the new map, %d on the first, waiting: %s %s" % [chapter,state["turn"],first["turn"],idle["status"],idle["failure"]])

func _step(result: Dictionary, what: String) -> Dictionary:
	_check(result["valid"],what)
	return result["state"]

func _early() -> void:
	for edition in [Maps.FIRST,Maps.COUNTRY,Maps.LATEST]:
		Maps.edition = edition
		var by: Vector2i = Vector2i.ZERO if edition == Maps.FIRST else Maps.ORIGIN
		var tag := " edition %d " % edition
		var s: Dictionary = First.start_c01()
		s = Journey.exercise()
		_check(s["status"] == "completed" and Maps.edition_of(s) == _edition("C01",edition),"C01"+tag+"is completed")
		early["C01"+tag] = [First,s]
		s = Recon.start()
		for row in [["C02_S1",4,3],["C02_S2",4,4],[],["C02_S1",5,2],["C02_S2",7,4],[],["C02_S1",3,3],[],["C02_S1",1,4]]:
			s = _step(Recon.end_turn(s) if row.is_empty() else Recon.move(s,row[0],Vector2i(row[1],row[2])+by),"C02"+tag+str(row))
		s = _step(Recon.extract(s),"C02"+tag+"extracts")
		_check(Recon.available_unlocks(s) == ["G03"] and Maps.edition_of(s) == _edition("C02",edition),"C02"+tag+"is completed")
		early["C02"+tag] = [Recon,s]
		s = Rescue.start()
		s = _step(Rescue.move(s,"C03_E1",Vector2i(3,3)+by),"C03"+tag+"E1")
		s = _step(Rescue.move(s,"C03_E2",Vector2i(4,5)+by),"C03"+tag+"E2")
		s = _step(Rescue.move(s,"C03_G1",Vector2i(3,5)+by),"C03"+tag+"G1")
		s = _step(Rescue.end_turn(s),"C03"+tag+"round 1")
		s = _step(Rescue.move(s,"C03_E1",Rescue.SUBSTATION+by),"C03"+tag+"substation")
		s = _step(Rescue.repair_site(s,"C03_E1","substation"),"C03"+tag+"repairs substation")
		s = _step(Rescue.move(s,"C03_E2",Rescue.HOSPITAL+by),"C03"+tag+"hospital")
		s = _step(Rescue.repair_site(s,"C03_E2","hospital"),"C03"+tag+"repairs hospital")
		s = _step(Rescue.move(s,"C03_G1",Vector2i(5,5)+by),"C03"+tag+"G1 east")
		s = _step(Rescue.end_turn(s),"C03"+tag+"round 2")
		s = _step(Rescue.move(s,"C03_G1",Rescue.EVACUATION+by),"C03"+tag+"evacuation")
		s = _step(Rescue.verify_evacuation(s,"C03_G1"),"C03"+tag+"verifies")
		_check(Rescue.available_unlocks(s) == ["G05"] and Maps.edition_of(s) == _edition("C03",edition),"C03"+tag+"is completed")
		early["C03"+tag] = [Rescue,s]
		s = Convoy.start()
		s = _step(Convoy.move(s,"C04_P1",Vector2i(3,3)+by),"C04"+tag+"P1")
		s = _step(Convoy.inspect(s,"C04_P1","truck"),"C04"+tag+"truck")
		s = _step(Convoy.move(s,"C04_G2",Vector2i(5,2)+by),"C04"+tag+"G2")
		s = _step(Convoy.move(s,"C04_G1",Vector2i(3,5)+by),"C04"+tag+"G1")
		s = _step(Convoy.end_turn(s),"C04"+tag+"round 1")
		s = _step(Convoy.move(s,"C04_P1",Vector2i(6,3)+by),"C04"+tag+"P1 east")
		s = _step(Convoy.move(s,"C04_G2",Vector2i(7,3)+by),"C04"+tag+"G2 east")
		s = _step(Convoy.inspect(s,"C04_P1","last_signal"),"C04"+tag+"signal")
		s = _step(Convoy.inspect(s,"C04_G2","record"),"C04"+tag+"record")
		s = _step(Convoy.end_turn(s),"C04"+tag+"round 2")
		s = _step(Convoy.move(s,"C04_P1",Vector2i(6,2)+by),"C04"+tag+"P1 north")
		var way: Array = [[Vector2i(6,4),Vector2i(6,3)],[Vector2i(6,4),Vector2i(5,3)],[Vector2i(6,3),Vector2i(4,3)],
			[Vector2i(4,2),Vector2i(3,2)],[Vector2i(3,3),Vector2i(2,3)],[Vector2i(2,4),Vector2i(1,4)]]
		for i in range(way.size()):
			if i > 0:
				s = _step(Convoy.end_turn(s),"C04"+tag+"round %d" % (i+2))
			if s["field"]["units"][2]["pos"] != way[i][0]+by:
				s = _step(Convoy.move(s,"C04_G2",way[i][0]+by),"C04"+tag+"guard %d" % i)
			s = _step(Convoy.escort(s,"C04_G2",way[i][1]+by),"C04"+tag+"escort %d" % i)
		_check(Convoy.available_unlocks(s) == ["G04"] and Maps.edition_of(s) == _edition("C04",edition),"C04"+tag+"is completed")
		early["C04"+tag] = [Convoy,s]
		s = Evac.start()
		s = _step(Evac.move(s,"C05_N",Evac.POSTS["north"]+by),"C05"+tag+"north")
		s = _step(Evac.capture(s,"C05_N","north"),"C05"+tag+"captures north")
		s = _step(Evac.move(s,"C05_S",Evac.POSTS["south"]+by),"C05"+tag+"south")
		s = _step(Evac.capture(s,"C05_S","south"),"C05"+tag+"captures south")
		s = _step(Evac.choose_route(s,"road"),"C05"+tag+"road")
		s = _step(Evac.escort(s,Civil.IDS[0],"C05_G",Vector2i(2,4)+by),"C05"+tag+"group 1")
		s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Vector2i(3,4)+by),"C05"+tag+"group 2")
		s = _step(Evac.end_turn(s),"C05"+tag+"round 1")
		s = _step(Evac.escort(s,Civil.IDS[0],"C05_G",Evac.EXIT+by),"C05"+tag+"group 1 out")
		s = _step(Evac.move(s,"C05_R",Vector2i(3,5)+by),"C05"+tag+"R")
		s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Vector2i(2,4)+by),"C05"+tag+"group 2 west")
		s = _step(Evac.end_turn(s),"C05"+tag+"round 2")
		s = _step(Evac.move(s,"C05_R",Vector2i(2,5)+by),"C05"+tag+"R west")
		s = _step(Evac.escort(s,Civil.IDS[1],"C05_R",Evac.EXIT+by),"C05"+tag+"group 2 out")
		_check(Evac.earned_profiles(s) == ["G02"] and Maps.edition_of(s) == _edition("C05",edition),"C05"+tag+"is completed")
		early["C05"+tag] = [Evac,s]
		s = Supply.start()
		s = _step(Supply.move(s,Supply.TRUCK,Vector2i(4,3)+by),"C06"+tag+"truck")
		s = _step(Supply.supply(s,Supply.RECIPIENTS[0]),"C06"+tag+"supplies A")
		s = _step(Supply.decide(s,"priority"),"C06"+tag+"decides")
		s = _step(Supply.end_turn(s),"C06"+tag+"round 1")
		s = _step(Supply.move(s,Supply.TRUCK,Vector2i(7,3)+by),"C06"+tag+"truck east")
		s = _step(Supply.end_turn(s),"C06"+tag+"round 2")
		s = _step(Supply.move(s,Supply.TRUCK,Vector2i(8,4)+by),"C06"+tag+"truck B")
		s = _step(Supply.supply(s,Supply.RECIPIENTS[1]),"C06"+tag+"supplies B")
		s = _step(Supply.end_turn(s),"C06"+tag+"round 3")
		s = _step(Supply.move(s,Supply.TRUCK,Vector2i(5,5)+by),"C06"+tag+"truck back")
		s = _step(Supply.end_turn(s),"C06"+tag+"round 4")
		s = _step(Supply.move(s,Supply.TRUCK,Supply.BASE+by),"C06"+tag+"truck home")
		_check(Supply.available_unlocks(s) == ["G16"] and Maps.edition_of(s) == _edition("C06",edition),"C06"+tag+"is completed")
		early["C06"+tag] = [Supply,s]
	_helicopter()
	_check(early.size() == 18,"the six chapters were played on the three editions")
	# Whatever the edition of today, a save opens on the map it was played on.
	for name in early:
		var rules: Variant = early[name][0]
		_check(rules.decode(rules.encode(early[name][1])) == early[name][1],name+"save opens again")
	var drawings := {}
	var openings: Array = [First.start_c01(),Recon.start(),Rescue.start(),Convoy.start(),Evac.start(),Supply.start()]
	for i in range(openings.size()):
		_look(i+1,openings[i],drawings)
	finished_early = true

# The rescue helicopter goes over the rubble that stops everybody else.
func _helicopter() -> void:
	var s: Dictionary = Rescue.start()
	var by: Vector2i = Maps.ORIGIN
	s = _step(Rescue.move(s,"C03_G2",Vector2i(4,2)+by),"C03 guard to the rubble")
	s = _step(Rescue.move(s,"V1",Vector2i(4,4)+by),"C03 helicopter to the rubble")
	s = _step(Rescue.end_turn(s),"C03 helicopter round 1")
	var reach: Dictionary = Rescue.reachable(s,"V1")
	_check(reach.has(Vector2i(6,4)+by) and not reach.has(Vector2i(5,4)+by),"C03 the helicopter crosses the rubble and does not stop on it")
	_check(not Rescue.move(s,"V1",Vector2i(5,4)+by)["valid"],"C03 nobody lands on the rubble")
	var over: Dictionary = _step(Rescue.move(s,"V1",Vector2i(6,4)+by),"C03 helicopter over the rubble")
	_check(Rescue.decode(Rescue.encode(over)) == over,"C03 the helicopter is saved")
	var site: Dictionary = s
	for cell in [Rescue.SUBSTATION]:
		site = _step(Rescue.move(s,"V1",cell+by),"C03 helicopter over the substation")
		_check(not Rescue.repair_site(site,"V1","substation")["valid"] and Rescue.site_action(site,"V1").is_empty(),"C03 only engineers repair")

func _orders(rules: Variant, state: Dictionary, path: Array, name: String) -> Dictionary:
	return _play(rules,state.duplicate(true),path,name)

static func _hp(state: Dictionary, id: String) -> int:
	for unit in state["field"]["units"]:
		if unit["id"] == id:
			return unit["hp"]
	return -1

static func _where(state: Dictionary, id: String) -> Vector2i:
	for unit in state["field"]["units"]:
		if unit["id"] == id:
			return unit["pos"]-Maps.origin(state)
	return Vector2i(-99,-99)

# Three missions that used to be won in their very first turn. What they ask
# for since their reinforcements, and that the old saves are not asked for it.
func _three() -> void:
	Maps.edition = Maps.LATEST
	var bridge: Variant = load("res://scripts/core/CampaignBridgeMission.gd")
	var over: Array = ["embark:G","move:A:4:3","unload:5:3","hold"]
	var s: Dictionary = _orders(bridge,bridge.start(),over+["end"],"C11")
	_check(s["status"] == "active" and s["ownership"].values() == [0],"C11 holding the post is not enough while the ambulance waits")
	_check("open" in s["events_seen"] and bridge.markers(s).values() == ["PUEBLO"],"C11 says where the ambulance goes")
	_check(_where(s,"W1") == Vector2i(12,5) and _where(s,"N") == Vector2i(6,3),"C11 the rival vehicle waits for its round")
	var empty: Dictionary = _orders(bridge,s,["move:G:5:2","end"],"C11 empty post")
	_check(empty["ownership"].values() == [1] and _where(empty,"N") == Vector2i(5,3),"C11 the guard takes back a post left empty")
	_check("armor" in empty["events_seen"] and _where(empty,"W1") == Vector2i(12,5),"C11 the rival vehicle is announced before it moves")
	_check(_where(_orders(bridge,empty,["end"],"C11 third round"),"W1") != Vector2i(12,5),"C11 and it comes in the third round")
	# The ambulance alone among all of them: nobody fires.
	var alone: Dictionary = s.duplicate(true)
	for unit in alone["field"]["units"]:
		if unit["id"] == "V2":
			unit["pos"] = Vector2i(7,4)+Maps.ORIGIN
		elif unit["faction"] == 0:
			unit["pos"] = Vector2i(-3+unit["id"].unicode_at(0)%4,-2)+Maps.ORIGIN
	for i in range(3):
		alone = _step(bridge.act(alone,"end"),"C11 round with the ambulance alone")
	_check(_hp(alone,"V2") == _hp(s,"V2"),"C11 nobody fires at the ambulance")
	var cut: Dictionary = _orders(bridge,bridge.start(),["embark:R","move:G:3:3","move:A:4:3","unload:5:3","cut","end","move:A:3:2","move:R:2:3","cut_bridge:G","end"],"C11 cut")
	_check(cut["status"] == "won" and not cut["bridge_intact"] and cut["turn"] == 2,"C11 the bridge can still be cut: "+cut["status"])
	_check(bridge.narrative_flags(cut) == ["c11_puente_inutilizado"] and bridge.markers(cut).is_empty(),"C11 and the town is no longer the goal")
	var city: Variant = Catalog.mission(18)
	var one: Array = REINFORCED[18].slice(0,REINFORCED[18].size()-3)
	s = _orders(city,city.start(),one,"C18")
	_check(s["status"] == "active" and s["ownership"].values() == [0,0] and _hp(s,"D") == 0 and s["events_seen"].back() == "second","C18 one drone is not enough")
	_check(city.progress_text(s).contains("Drones 1/2"),"C18 counts them: "+city.progress_text(s))
	var late: Dictionary = _orders(city,s,["end","end"],"C18 late")
	_check(late["status"] == "lost" and late["failure"] == "city" and late["turn"] == 5 and _where(late,"W1") in city.CITY,"C18 the second one reaches the city in round 5")
	var step: Variant = Catalog.mission(41)
	var table: Array = ["move:A:3:2","task:west","move:B:6:2","task:east","move:R:4:2","task:table"]
	s = _orders(step,step.begin({}),table+["end"],"C41")
	_check(s["status"] == "active" and "third" in s["events_seen"],"C41 the table is not the end")
	_check(step.markers(s).values() == ["NORTE"],"C41 says what comes next: %s" % [step.markers(s)])
	var by: Vector2i = Maps.ORIGIN
	var near: Dictionary = _orders(step,s,["move:R:5:1"],"C41 near")
	_check(not step.act(near,"task:north")["valid"],"C41 nobody stops a column that is not there")
	_check(not step.act(_orders(step,s,["move:V1:4:3"],"C41 early"),"task:liaison")["valid"],"C41 the liaison waits for the third column")
	_check(not step.act(near,"attack:R:W1")["valid"] and _orders(step,near,["end"],"C41 there")["status"] == "active","C41 nobody fires")
	near = _step(step.act(_orders(step,near,["end"],"C41 there"),"task:north"),"C41 stops the third column")
	near = _orders(step,near,["end","end"],"C41 stopped")
	_check(near["status"] == "active" and _where(near,"W1").y < 2 and _hp(near,"R") == 6,"C41 the column stays where it was stopped")
	var clash: Dictionary = _orders(step,s,["end","end"],"C41 clash")
	_check(clash["status"] == "lost" and clash["failure"] == "clash" and _where(clash,"W1").y >= 2,"C41 the column enters the market if nobody goes")
	_check(step.required(step.start(Maps.COUNTRY)) == ["west","east","table"] and step.reachable(step.start(Maps.COUNTRY),"V1").is_empty(),"C41 an old save asks for what it asked")
	_check(by == Maps.origin(s),"C41 on its map")
	finished_three = true
func _initialize() -> void:
	_early()
	_small()
	_three()
	_check(finished_three,"the three longer missions were read to the end")
	_check(finished_early,"the early chapters were read to the end")
	print("%s story maps: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures > 0 else 0)