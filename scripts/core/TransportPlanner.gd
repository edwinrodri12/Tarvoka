extends RefCounted

# What the computer does with its transports: soldiers ride only when that
# takes them to a building earlier than their own feet. It plans on what its
# side knows; every order is checked again on the real board.
const Session = preload("res://scripts/core/BattleSession.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Transport = preload("res://scripts/core/TroopTransport.gd")
const Electronic = preload("res://scripts/core/ElectronicWarfare.gd")
const FAR := 999999
const GOALS := 6 # The nearest buildings are enough and keep turns short.
const SAVED_TURNS := 2 # Riding must win at least this much.
const HORIZON := 99
const MAP_WIDE := 5000

# "field": building, soldier -> cost of walking there from every cell.
static func step(state: Dictionary, knowledge: Dictionary, friends: Array, claims: Dictionary, sight: Dictionary, field: Callable) -> Dictionary:
	var none := {"valid":false}
	if not knowledge.get("economy") is Dictionary:
		return none
	var side: int = state["faction"]
	var carriers: Array = friends.filter(func(unit): return Transport.capacity(str(unit.get("role",""))) > 0)
	if carriers.is_empty():
		return none
	var goals: Array = _goals(state,knowledge,side,claims)
	for carrier in carriers:
		if not Transport.aboard(carrier).is_empty():
			var order: Dictionary = _deliver(state,knowledge,carrier,goals,sight,field)
			if order.get("valid",false):
				return order
			# Loaded and nowhere better to be: it does not wander off.
			carrier["moved"] = true
	for carrier in carriers:
		if Transport.aboard(carrier).size() < Transport.capacity(carrier["role"]) and Turns.can_move(carrier,side):
			var order: Dictionary = _collect(state,knowledge,carrier,friends,goals,claims,sight,field)
			if not order.get("valid",false) and int(carrier.get("attack",0)) == 0:
				order = _fetch(state,knowledge,carrier,friends,goals,claims,sight,field)
			if order.get("valid",false):
				return order
	# Empty and unarmed: it has no business near the enemy.
	for carrier in carriers:
		if int(carrier.get("attack",0)) == 0:
			carrier["moved"] = true
	return none

# Only water in between justifies a landing ship: is there a building that
# nobody of this side can walk to?
static func needs_ship(knowledge: Dictionary, side: int) -> bool:
	var ground: Dictionary = {}
	for unit in knowledge["units"]:
		if unit["faction"] != side or int(unit.get("hp",0)) <= 0 or not Economy.can_capture(unit) or ground.has(unit["pos"]):
			continue
		var none: Array[Vector2i] = []
		ground.merge(Rules.reachable(unit["pos"],MAP_WIDE,knowledge["terrain"],none))
	return not ground.is_empty() and knowledge["economy"]["sites"].any(func(site):
		return int(site.get("owner",-1)) != side and site["kind"] != "shipyard" and not ground.has(site["pos"]))

# A jammer goes where it shields most comrades from drones, never closer to
# the enemy than needed, and stays there.
static func shield(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, sight: Dictionary) -> Dictionary:
	var side: int = state["faction"]
	for jammer in friends:
		if jammer.get("role","") != "ew" or not Turns.can_move(jammer,side):
			continue
		var occupied: Dictionary = _free_ground(knowledge,[jammer])
		var best: Vector2i = jammer["pos"]
		var highest: int = _shield_worth(knowledge,enemies,jammer,best)
		var ways: Dictionary = _drive(knowledge,jammer,best,Logistics.movement_budget(jammer))
		for cell in ways:
			if occupied.has(cell) or (Visibility.enabled(state) and not sight.has(cell)):
				continue
			var worth: int = _shield_worth(knowledge,enemies,jammer,cell)
			if worth > highest:
				highest = worth
				best = cell
		jammer["moved"] = true
		if best != jammer["pos"]:
			var order: Dictionary = Session.move(state,jammer["id"],best)
			if order.get("valid",false):
				order.merge({"action":"move","reason":"jam_drones","unit_id":jammer["id"],"destination":best},true)
				return order
	return {"valid":false}

static func _shield_worth(knowledge: Dictionary, enemies: Array, jammer: Dictionary, cell: Vector2i) -> int:
	var worth := 0
	for unit in knowledge["units"]:
		if int(unit.get("hp",0)) > 0 and unit["faction"] == jammer["faction"] and unit["id"] != jammer["id"] and Domains.domain(unit) != Domains.AIR and _gap(unit["pos"],cell) <= Electronic.RADIUS:
			worth += 2
	for enemy in enemies:
		var gap: int = _gap(enemy["pos"],cell)
		if enemy.get("role","") in Electronic.LINKED and gap <= Electronic.RADIUS:
			worth += 3
		elif Domains.GROUND in Domains.targets(enemy) and gap <= int(enemy.get("attack_range",1))+int(enemy["move_points"]):
			worth -= 3
	return worth

static func _goals(state: Dictionary, knowledge: Dictionary, side: int, claims: Dictionary) -> Array:
	var explored: Dictionary = Visibility.explored_cells(state,side) if Visibility.enabled(state) else {}
	return knowledge["economy"]["sites"].filter(func(site):
		return int(site.get("owner",-1)) != side and not claims.has(site["pos"]) and (not Visibility.enabled(state) or explored.has(site["pos"])))

static func _nearest(goals: Array, from: Vector2i) -> Array:
	var sorted: Array = goals.duplicate()
	sorted.sort_custom(func(a,b):
		var near: int = _gap(a["pos"],from)
		var far: int = _gap(b["pos"],from)
		return near < far if near != far else (a["pos"].y*1000+a["pos"].x) < (b["pos"].y*1000+b["pos"].x))
	return sorted.slice(0,GOALS)

static func _gap(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x-b.x)+absi(a.y-b.y)

static func _turns(cost: int, unit: Dictionary) -> int:
	return FAR if cost >= FAR else ceili(float(cost)/maxi(1,int(unit["move_points"])))

# Cost of driving, flying or sailing from a cell to every other one.
static func _drive(knowledge: Dictionary, carrier: Dictionary, from: Vector2i, points: int) -> Dictionary:
	var rivals: Array[Vector2i] = []
	var allies: Array[Vector2i] = []
	for unit in knowledge["units"]:
		if int(unit.get("hp",0)) > 0 and unit["id"] != carrier["id"] and Domains.layer(unit) == Domains.layer(carrier):
			(allies if unit["faction"] == carrier["faction"] else rivals).append(unit["pos"])
	return Rules.reachable(from,points,knowledge["terrain"],rivals,Domains.domain(carrier),Logistics.road_fast(carrier),allies,Weather.from_state(knowledge),Weather.traction(carrier))

# Cells where somebody could stand once out, taken ones apart.
static func _free_ground(knowledge: Dictionary, riders: Array) -> Dictionary:
	var taken: Dictionary = {}
	for unit in knowledge["units"]:
		if int(unit.get("hp",0)) > 0 and Domains.layer(unit) != Domains.AIR and unit not in riders:
			taken[unit["pos"]] = true
	return taken

# Walking cost left after stepping out around "stop"; FAR when impossible.
static func _landing(knowledge: Dictionary, carrier: Dictionary, stop: Vector2i, walk: Dictionary, taken: Dictionary) -> Dictionary:
	var best := {"cost":FAR,"cell":Vector2i(-1,-1)}
	for step_out in Transport.NEIGHBOURS+([Vector2i.ZERO] if Domains.layer(carrier) == Domains.AIR else []):
		var cell: Vector2i = stop+step_out
		var cost: int = int(walk.get(cell,FAR))
		if cost < best["cost"] and not taken.has(cell) and Rules.inside(cell,knowledge["terrain"]):
			best = {"cost":cost,"cell":cell}
	return best

# The best stop for this soldier: turns on board plus turns on foot.
static func _route(knowledge: Dictionary, carrier: Dictionary, rider: Dictionary, from: Vector2i, goals: Array, taken: Dictionary, field: Callable) -> Dictionary:
	var best := {"turns":FAR,"stop":from,"cost":FAR,"ride":FAR}
	var drive: Dictionary = _drive(knowledge,carrier,from,HORIZON)
	for goal in _nearest(goals,from):
		var walk: Dictionary = field.call(goal,rider)
		for stop in drive:
			if _gap(stop,goal["pos"]) > int(rider["move_points"])+2:
				continue
			var landing: Dictionary = _landing(knowledge,carrier,stop,walk,taken)
			if landing["cost"] >= FAR:
				continue
			# Whoever lands walks from the next turn on.
			var turns: int = maxi(1,_turns(int(drive[stop]),carrier))+_turns(landing["cost"],rider)
			if turns < best["turns"] or (turns == best["turns"] and int(drive[stop])+landing["cost"] < best["cost"]):
				best = {"turns":turns,"stop":stop,"cost":int(drive[stop])+landing["cost"],"ride":int(drive[stop])}
	return best

static func _deliver(state: Dictionary, knowledge: Dictionary, carrier: Dictionary, goals: Array, sight: Dictionary, field: Callable) -> Dictionary:
	var side: int = state["faction"]
	var riders: Array = Transport.aboard(carrier)
	var rider: Dictionary = Transport.landed(carrier,0,carrier["pos"])
	var taken: Dictionary = _free_ground(knowledge,[carrier] if Domains.layer(carrier) != Domains.AIR else [])
	var plan: Dictionary = _route(knowledge,carrier,rider,carrier["pos"],goals,taken,field) if Economy.can_capture(rider) else {"turns":FAR}
	if plan["turns"] < FAR and plan["stop"] != carrier["pos"]:
		if not Turns.can_move(carrier,side):
			return {"valid":false}
		var ahead: Dictionary = _advance(state,knowledge,carrier,plan["stop"],sight,"carry_troops")
		if ahead.get("valid",false):
			return ahead
	# There, stuck without fuel, or nothing left to take: everybody out.
	var cells: Dictionary = Transport.landing_cells(knowledge["terrain"],knowledge["units"],carrier,side)
	if not cells.is_empty():
		var exit: Vector2i = cells.keys()[0]
		var nearest := FAR
		for goal in _nearest(goals,carrier["pos"]):
			var walk: Dictionary = field.call(goal,rider)
			for cell in cells:
				if int(walk.get(cell,FAR)) < nearest:
					nearest = walk[cell]
					exit = cell
		var out: Dictionary = Session.unload(state,carrier["id"],riders[0]["id"],exit)
		if out.get("valid",false):
			out.merge({"action":"unload","unit_id":carrier["id"],"passenger_id":riders[0]["id"],"destination":exit},true)
			return out
	return {"valid":false}

# This turn's part of a longer trip.
static func _advance(state: Dictionary, knowledge: Dictionary, carrier: Dictionary, stop: Vector2i, sight: Dictionary, reason: String) -> Dictionary:
	var fog: bool = Visibility.enabled(state)
	var back: Dictionary = _drive(knowledge,carrier,stop,HORIZON)
	var occupied: Dictionary = {}
	for unit in knowledge["units"]:
		if int(unit.get("hp",0)) > 0 and Domains.layer(unit) == Domains.layer(carrier):
			occupied[unit["pos"]] = true
	var best: Vector2i = carrier["pos"]
	var left: int = int(back.get(best,FAR))
	for cell in _drive(knowledge,carrier,carrier["pos"],Logistics.movement_budget(carrier)):
		if occupied.has(cell) or (fog and not sight.has(cell)):
			continue
		if int(back.get(cell,FAR)) < left:
			left = back[cell]
			best = cell
	if best == carrier["pos"]:
		return {"valid":false}
	var order: Dictionary = Session.move(state,carrier["id"],best)
	if order.get("valid",false):
		order.merge({"action":"move","reason":reason,"unit_id":carrier["id"],"destination":best},true)
	return order

# Somebody within reach of the carrier who would walk for too long.
static func _collect(state: Dictionary, knowledge: Dictionary, carrier: Dictionary, friends: Array, goals: Array, claims: Dictionary, sight: Dictionary, field: Callable) -> Dictionary:
	var none := {"valid":false}
	var side: int = state["faction"]
	if goals.is_empty():
		return none
	var taken: Dictionary = _free_ground(knowledge,[carrier])
	var best := {"saved":SAVED_TURNS-1}
	for soldier in friends:
		if not Economy.can_capture(soldier) or not Turns.can_act(soldier,side) or claims.has(soldier["pos"]) or not Transport.fits(carrier["role"],soldier):
			continue
		if Session.Commands.of(soldier) != Session.Commands.of(carrier) or _gap(soldier["pos"],carrier["pos"]) > int(soldier["move_points"])+1:
			continue
		var on_foot: int = _on_foot(soldier,goals,field)
		if on_foot <= SAVED_TURNS:
			continue
		var step_in: Vector2i = soldier["pos"]
		if not Transport.reaches(carrier,step_in):
			step_in = _way_to(state,knowledge,carrier,soldier,sight)
			if step_in.x < 0:
				continue
		var ride: Dictionary = _route(knowledge,carrier,soldier,carrier["pos"],goals,taken,field)
		if ride["turns"] >= FAR:
			continue
		var saved: int = on_foot-ride["turns"]
		if saved > best["saved"]:
			best = {"saved":saved,"soldier":soldier,"cell":step_in}
	if not best.has("soldier"):
		return none
	var id: String = best["soldier"]["id"]
	if best["cell"] != best["soldier"]["pos"]:
		var walk: Dictionary = Session.move(state,id,best["cell"])
		if walk.get("valid",false):
			walk.merge({"action":"move","reason":"board_transport","unit_id":id,"destination":best["cell"]},true)
		return walk
	var aboard: Dictionary = Session.embark(state,id,carrier["id"])
	if aboard.get("valid",false):
		aboard.merge({"action":"embark","unit_id":id,"carrier_id":carrier["id"]},true)
	return aboard

static func _on_foot(soldier: Dictionary, goals: Array, field: Callable) -> int:
	var turns := FAR
	for goal in _nearest(goals,soldier["pos"]):
		turns = mini(turns,_turns(int(field.call(goal,soldier).get(soldier["pos"],FAR)),soldier))
	return turns

# Back for the nearest soldier with a long walk ahead.
static func _fetch(state: Dictionary, knowledge: Dictionary, carrier: Dictionary, friends: Array, goals: Array, claims: Dictionary, sight: Dictionary, field: Callable) -> Dictionary:
	var waiting: Array = friends.filter(func(unit): return Economy.can_capture(unit) and not claims.has(unit["pos"]) and Transport.fits(carrier["role"],unit) and Session.Commands.of(unit) == Session.Commands.of(carrier))
	waiting.sort_custom(func(a,b):
		var near: int = _gap(a["pos"],carrier["pos"])
		var far: int = _gap(b["pos"],carrier["pos"])
		return near < far if near != far else str(a["id"]) < str(b["id"]))
	for soldier in waiting.slice(0,4):
		if _on_foot(soldier,goals,field) > SAVED_TURNS+1:
			return _advance(state,knowledge,carrier,soldier["pos"],sight,"fetch_troops")
	return {"valid":false}

static func _way_to(state: Dictionary, knowledge: Dictionary, carrier: Dictionary, soldier: Dictionary, sight: Dictionary) -> Vector2i:
	var best := Vector2i(-1,-1)
	if not Turns.can_move(soldier,state["faction"]):
		return best
	var taken: Dictionary = _free_ground(knowledge,[])
	var cheapest := FAR
	var walk: Dictionary = _drive(knowledge,soldier,soldier["pos"],Logistics.movement_budget(soldier))
	for cell in walk:
		if int(walk[cell]) < cheapest and Transport.reaches(carrier,cell) and not taken.has(cell) and (not Visibility.enabled(state) or sight.has(cell)):
			cheapest = walk[cell]
			best = cell
	return best