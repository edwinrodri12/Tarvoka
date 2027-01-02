extends RefCounted

# What sets the two highest levels apart. A wounded unit hits as hard as a
# sound one and the money kept at home does not fight, so:
#  - the veteran buys guards while there are buildings to take and then what
#    does best against the army it sees, with a small sum always kept back;
#  - the strategist spends everything, improves its towns, opens workshops,
#    weighs an attack also by what the others can finish this same turn and
#    does not leave its dear units where the enemy would fire first.
# They see what everybody sees and nothing is cheaper or stronger for them.
const Session = preload("res://scripts/core/BattleSession.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const TerrainTactics = preload("res://scripts/core/TerrainTactics.gd")
const SupplyStrategy = preload("res://scripts/core/SupplyStrategy.gd")
const CampPlanner = preload("res://scripts/core/CampPlanner.gd")
const Strike = preload("res://scripts/core/AIStrike.gd")

# Measured with the computer on both sides (docs/DIFICULTAD_43.md).
# "guards": as many as "spread" of the buildings to take, up to this number.
# "bank": money never spent. "least": use below which nothing is bought.
# "hold": how much a step forward is worth to a unit dearer than "dear".
const VETERAN := {"guards":4,"spread":0.3,"bank":300,"least":0.0,"towns":0,"improve":0,"hold":0,"dear":0}
const STRATEGIST := {"guards":10,"spread":0.5,"bank":0,"least":0.2,"towns":1,"improve":1,"hold":30,"dear":360}
const FEWEST_GUARDS := 3
const CROWD := 0.12 # Each one it already has makes the next one less useful.
const KILL := 1.0 # Worth of removing an enemy, on top of the damage.
const RISK := 0.15 # Not every enemy in reach will pick this unit.
const SIEGE := 150.0 # It is taking one of our buildings.

static func _hurt(attacker: Dictionary, target: Dictionary, table: Dictionary) -> float:
	var key: String = attacker["id"]+">"+target["id"]
	if not table.has(key):
		table[key] = float(Roles.resolve(attacker,target).get("damage",0)) if Domains.can_attack(attacker,target) else 0.0
	return table[key]

static func _cover(knowledge: Dictionary, unit: Dictionary, cell: Vector2i) -> int:
	if Domains.domain(unit) != Domains.GROUND:
		return 0
	return TerrainTactics.COVER.get(knowledge["terrain"][cell.y][cell.x],0)+int(TerrainTactics.city_at(knowledge.get("economy",{}),cell))

# What the unit would lose on that tile in the next turn of the rival, from 0
# to 1: all of it when those in reach can defeat it together.
static func danger(knowledge: Dictionary, unit: Dictionary, cell: Vector2i, enemies: Array, table: Dictionary, gone: String = "") -> float:
	var total := 0.0
	var cover: int = _cover(knowledge,unit,cell)
	for enemy in enemies:
		if absi(cell.x-enemy["pos"].x)+absi(cell.y-enemy["pos"].y) > int(enemy.get("move_points",0))+int(enemy.get("attack_range",1)) or enemy["id"] == gone:
			continue
		var hit: float = _hurt(enemy,unit,table)
		if hit > 0.0:
			total += maxf(1.0,hit-cover)
	return 1.0 if total >= float(unit["hp"]) else 0.5*total/float(unit["hp"])

# The best "move there and hit that one", as AIStrike.plan gives it.
# "cells": legal, visible destinations of one unit, without its own tile.
static func plan(knowledge: Dictionary, friends: Array, enemies: Array, cells: Callable) -> Dictionary:
	var best := {"score":0.0}
	var terrain: Array = knowledge["terrain"]
	var economy: Dictionary = knowledge.get("economy",{})
	var sieges: Dictionary = Strike._sieges(economy)
	var table: Dictionary = {}
	var choices: Array = [] # [unit, enemy, tile, exchange, one-way weapon]
	var pool: Dictionary = {} # What the whole army can still do to each enemy.
	for unit in friends:
		if not Logistics.can_fire(unit) or BattleActions.Electronic.jammed(unit,knowledge["units"]):
			continue
		var targets: Array = enemies.filter(func(enemy): return Domains.can_attack(unit,enemy))
		if targets.is_empty():
			continue
		var stops: Array = [unit["pos"]]
		if Turns.can_move(unit,unit["faction"]) and sieges.get(unit["pos"],"") != unit["id"]:
			stops.append_array(cells.call(unit))
		var one_way: bool = unit.get("role","") in BattleActions.ONE_WAY_ROLES
		var low: int = int(unit.get("attack_min_range",1))
		var high: int = int(unit.get("attack_range",1))
		var risks: Dictionary = {}
		for enemy in targets:
			var stop: Vector2i = unit["pos"]
			var safest := INF
			for cell in stops:
				var gap: int = absi(cell.x-enemy["pos"].x)+absi(cell.y-enemy["pos"].y)
				if gap < low or gap > high:
					continue
				if not risks.has(cell):
					risks[cell] = 0.0 if one_way else danger(knowledge,unit,cell,enemies,table)-0.03*_cover(knowledge,unit,cell)
				# Farther from its reach, when the weapon allows it.
				var risk: float = risks[cell]-0.02*gap
				if risk < safest:
					safest = risk
					stop = cell
			if safest == INF:
				continue
			var shooter: Dictionary = unit.duplicate(false)
			shooter["pos"] = stop
			var exchange: Dictionary = BattleActions.public_preview_exchange(shooter,enemy,terrain,economy,knowledge["units"],knowledge.get("camps",[]))
			if not exchange.get("valid",false) or int(exchange["damage"]) <= 0:
				continue
			choices.append([unit,enemy,stop,exchange,one_way])
			pool[enemy["id"]] = pool.get(enemy["id"],0)+int(exchange["damage"])
	for choice in choices:
		var unit: Dictionary = choice[0]
		var enemy: Dictionary = choice[1]
		var exchange: Dictionary = choice[3]
		var worth: float = Strike.value(unit)
		var dealt: float = float(exchange["damage"])
		var share: float = dealt/Strike._full(enemy)
		if exchange["defeated"]:
			share += KILL
		elif pool[enemy["id"]] >= int(enemy["hp"]):
			share += KILL*dealt/float(enemy["hp"]) # Its part of the kill.
		var score: float = Strike.value(enemy)*share
		if sieges.get(enemy["pos"],"") == enemy["id"]:
			score += SIEGE
		if choice[4]:
			score -= worth
		else:
			var gone: String = enemy["id"] if exchange["defeated"] else ""
			var exposed: float = danger(knowledge,unit,choice[2],enemies,table,gone)-danger(knowledge,unit,unit["pos"],enemies,table,gone)
			score -= worth*(float(exchange["counter_damage"])/Strike._full(unit)+RISK*maxf(0.0,exposed))
		if score > best["score"]:
			best = {"score":score,"unit":unit["id"],"enemy":enemy["id"],"cell":choice[2],"here":choice[2] == unit["pos"]}
	return best

static func _strength(units: Array, side: int) -> float:
	var total := 0.0
	for unit in units:
		if unit["faction"] == side and int(unit["hp"]) > 0 and int(unit.get("attack",0)) > 0:
			total += Strike.value(unit)*(0.5+0.5*float(unit["hp"])/Strike._full(unit))
	return total

# Everybody who neither fights nor takes a building: closer to the enemy, but
# not where it would fire first. The stronger the army, the bolder.
# "route": moves left from each tile to one with somebody in range.
static func settle(state: Dictionary, knowledge: Dictionary, friends: Array, enemies: Array, cells: Callable, route: Callable, pull: float) -> Dictionary:
	var side: int = state["faction"]
	var sieges: Dictionary = Strike._sieges(knowledge.get("economy",{}))
	var edge: float = _strength(knowledge["units"],side)/maxf(1.0,_strength(knowledge["units"],1-side))
	pull *= clampf(edge*edge,0.5,9.0)
	var table: Dictionary = {}
	var best := {}
	var most := 1.0
	for unit in friends:
		if not Turns.can_move(unit,side) or sieges.get(unit["pos"],"") == unit["id"]:
			continue
		var field: Dictionary = route.call(unit)
		if field.is_empty():
			continue
		var worth: float = Strike.value(unit)
		var here: float = -pull*float(field.get(unit["pos"],99))-worth*danger(knowledge,unit,unit["pos"],enemies,table)
		for cell in cells.call(unit):
			if not field.has(cell):
				continue
			var gain: float = -pull*float(field[cell])-worth*danger(knowledge,unit,cell,enemies,table)+2.0*_cover(knowledge,unit,cell)-here
			if gain > most:
				most = gain
				best = {"unit":unit["id"],"cell":cell}
	if best.is_empty():
		return {"valid":false}
	var order: Dictionary = Session.move(state,best["unit"],best["cell"])
	if order.get("valid",false):
		order.merge({"action":"move","reason":"position","unit_id":best["unit"],"destination":best["cell"]},true)
	return order

# Which tiles are joined by land and which by water: a number for each piece.
static func pieces(terrain: Array) -> Dictionary:
	var piece: Dictionary = {}
	var width: int = terrain[0].size()
	var number := 0
	for y in range(terrain.size()):
		for x in range(width):
			if piece.has(Vector2i(x,y)):
				continue
			number += 1
			var wet: bool = terrain[y][x] == "water"
			piece[Vector2i(x,y)] = number
			var queue: Array[Vector2i] = [Vector2i(x,y)]
			while not queue.is_empty():
				var cell: Vector2i = queue.pop_back()
				for next in [cell+Vector2i.UP,cell+Vector2i.RIGHT,cell+Vector2i.DOWN,cell+Vector2i.LEFT]:
					if next.x < 0 or next.y < 0 or next.x >= width or next.y >= terrain.size() or piece.has(next) or (terrain[next.y][next.x] == "water") != wet:
						continue
					piece[next] = number
					queue.append(next)
	return piece

# Whether a unit that leaves from that piece could ever fire at the enemy.
static func _meets(sample: Dictionary, home: int, enemy: Dictionary, land: Dictionary) -> bool:
	if Domains.AIR in [Domains.domain(sample),Domains.domain(enemy)] or home == 0:
		return true
	var span: int = int(sample.get("attack_range",1))
	for y in range(-span,span+1):
		for x in range(absi(y)-span,span-absi(y)+1):
			if land.get(enemy["pos"]+Vector2i(x,y),-1) == home:
				return true
	return false

# How much a new unit of this role does against that army for its price.
static func _use(role: String, side: int, prey: Array, counts: Dictionary, home: int, land: Dictionary) -> float:
	var sample: Dictionary = Roles.make_unit("new",side,Vector2i.ZERO,role)
	if sample.is_empty() or int(sample.get("attack",0)) <= 0:
		return 0.0
	var harm := 0.0
	var hurt := 0.0
	for enemy in prey:
		if Domains.can_attack(sample,enemy) and _meets(sample,home,enemy,land):
			harm += Strike.value(enemy)*minf(1.0,float(Roles.resolve(sample,enemy).get("damage",0))/Strike._full(enemy))
		if Domains.can_attack(enemy,sample):
			hurt += minf(1.0,float(Roles.resolve(enemy,sample).get("damage",0))/float(sample["hp"]))
	harm /= prey.size()
	hurt = 1.0 if role in BattleActions.ONE_WAY_ROLES else hurt/prey.size()
	var reach: float = 0.6+0.1*(int(sample.get("move_points",0))+int(sample.get("attack_range",1)))
	if int(sample.get("attack_range",1)) > 1:
		reach *= 1.2 # Most targets cannot answer.
	return harm*reach/(float(Economy.cost(role))*(0.35+hurt))/(1.0+CROWD*int(counts.get(role,0)))

# How many commands share the side, and so the buildings to take.
static func _partners(economy: Dictionary, side: int, units: Array) -> int:
	if not Session.Commands.present(economy) or Session.Commands.everyone_alone(economy):
		return 1
	var total := 0
	for command in range(Session.Commands.count(economy)):
		total += int(Session.Commands.side_of(economy,command) == side and Session.Commands.fighting(units,command))
	return maxi(1,total)

# One purchase or improvement; not valid when there is nothing left to buy.
static func recruit(state: Dictionary, knowledge: Dictionary, enemies: Array, figures: Dictionary, memory: Dictionary = {}) -> Dictionary:
	var economy: Dictionary = knowledge["economy"]
	var side: int = state["faction"]
	var command: int = Session.Commands.active(economy)
	var strategy: Dictionary = SupplyStrategy.assess(knowledge,side)
	var purse: int = int(economy["credits"][side])-int(figures["bank"])-maxi(int(strategy["reserve"]),int(CampPlanner.service_reservation(knowledge,side)["cost"]))
	var counts: Dictionary = {}
	var guards: Array = []
	var busy: Dictionary = {}
	for unit in knowledge["units"]:
		if int(unit["hp"]) <= 0:
			continue
		busy[[unit["pos"],Domains.layer(unit)]] = true
		if unit["faction"] == side and Session.Commands.same(economy,unit,command):
			counts[unit.get("role","")] = counts.get(unit.get("role",""),0)+1
			if Economy.can_capture(unit):
				guards.append(unit["pos"])
	var open: Array = []
	var towns: Array = []
	var yards: Array = []
	for site in economy["sites"]:
		if int(site.get("owner",-1)) != side:
			open.append(site)
		elif Session.Commands.same(economy,site,command) and int(site.get("produced_turn",-1)) != int(economy["turn"]):
			(towns if site["kind"] == "city" else yards).append(site)
	if yards.is_empty() and towns.is_empty():
		return {"valid":false}
	# Whatever each free workshop could make right now.
	var offers: Dictionary = {}
	for site in yards:
		for role in _roles(economy,site):
			if Economy.cost(role) <= purse and not busy.has([site["pos"],_layer(role)]):
				if not offers.has(role):
					offers[role] = []
				offers[role].append(site)
	# Asked again after every order: with the same money, workshops and
	# enemies the answer does not change.
	var asked: Array = [purse,offers.keys(),enemies.size(),guards.size(),open.size(),strategy["need_truck"]]
	if memory.get("nothing_to_buy") == asked:
		return {"valid":false}
	if strategy["need_truck"]:
		var truck: Dictionary = _buy(state,yards,"logistics",guards)
		if truck.get("valid",false):
			return truck
	if not memory.has("pieces"):
		memory["pieces"] = pieces(knowledge["terrain"])
	var land: Dictionary = memory["pieces"]
	var places: Array = open.map(func(site): return site["pos"])
	if offers.has("line") and guards.size() < clampi(ceili(open.size()*float(figures["spread"])/_partners(economy,side,knowledge["units"])),FEWEST_GUARDS,int(figures["guards"])):
		var guard: Dictionary = _buy(state,offers["line"],"line",places)
		if guard.get("valid",false):
			return guard
	# Buildings that nobody of its own can walk to: somebody has to take them.
	if int(counts.get("transport_heli",0))+int(counts.get("landing_ship",0)) == 0 and not guards.is_empty():
		var ashore: Array = guards.map(func(cell): return land.get(cell,0))
		if open.any(func(site): return site["kind"] != "shipyard" and not land.get(site["pos"],0) in ashore):
			for role in ["transport_heli","landing_ship"]:
				if offers.has(role):
					var carrier: Dictionary = _buy(state,offers[role],role,guards)
					if carrier.get("valid",false):
						return carrier
	var prey: Array = enemies if not enemies.is_empty() else [Roles.make_unit("foe",1-side,places[0] if not places.is_empty() else Vector2i.ZERO,"line")]
	# A better town pays for itself in four turns; the last order of a battle
	# that opens with only three is for the troops.
	if int(figures["towns"]) > 0 and Session.Opening.remaining(state) != 1 and _strength(knowledge["units"],side) >= 0.8*_strength(knowledge["units"],1-side):
		for site in towns:
			var offer: Dictionary = Session.Progression.next_upgrade(economy,site,side)
			if not offer.is_empty() and int(offer["cost"]) <= purse and offer["tier"] == "II":
				return Session.upgrade_facility(state,site["pos"])
	var best := ""
	var makers: Array = []
	var most: float = figures["least"]
	for role in offers:
		var seen: Dictionary = {}
		for site in offers[role]:
			var home: int = land.get(site["pos"],0)
			if seen.has(home):
				continue
			seen[home] = true
			var use: float = _use(role,side,prey,counts,home,land)
			if use > most:
				most = use
				best = role
				makers = offers[role].filter(func(other): return land.get(other["pos"],0) == home)
	if not best.is_empty():
		return _buy(state,makers,best,prey.map(func(enemy): return enemy["pos"]))
	var better: Dictionary = _improve(state,economy,yards,purse,side,prey,counts,land) if int(figures["improve"]) > 0 else {"valid":false}
	if not better.get("valid",false):
		memory["nothing_to_buy"] = asked
	return better

static func _roles(economy: Dictionary, site: Dictionary) -> Array:
	var roles: Array = []
	var levels: Array = Session.Progression.UNLOCKS.get(site["kind"],[])
	for level in range(levels.size()):
		if level <= Session.Progression.tier(site) or not Session.Progression.enabled(economy):
			roles.append_array(levels[level])
	return roles

static func _layer(role: String) -> String:
	return Domains.layer(Roles.make_unit("new",0,Vector2i.ZERO,role))

# Nothing worth buying: the workshop whose next level brings the best unit.
static func _improve(state: Dictionary, economy: Dictionary, yards: Array, purse: int, side: int, prey: Array, counts: Dictionary, land: Dictionary) -> Dictionary:
	var best := {}
	var most := 0.0
	for site in yards:
		var offer: Dictionary = Session.Progression.next_upgrade(economy,site,side)
		if offer.is_empty() or int(offer["cost"]) > purse:
			continue
		var home: int = land.get(site["pos"],0)
		var gain := 0.0
		for role in Session.Progression.UNLOCKS[site["kind"]][Session.Progression.tier(site)+1]:
			gain = maxf(gain,_use(role,side,prey,counts,home,land))
		var now := 0.0
		for role in _roles(economy,site):
			now = maxf(now,_use(role,side,prey,counts,home,land))
		if gain-0.8*now > most:
			most = gain-0.8*now
			best = site
	return {"valid":false} if best.is_empty() else Session.upgrade_facility(state,best["pos"])

# In the workshop closest to any of those places.
static func _buy(state: Dictionary, yards: Array, role: String, places: Array) -> Dictionary:
	var best := {}
	var nearest := 1000
	for site in yards:
		var near := 999
		for place in places:
			near = mini(near,absi(place.x-site["pos"].x)+absi(place.y-site["pos"].y))
		if near < nearest and Economy.can_purchase(state,site["pos"],role):
			nearest = near
			best = site
	if best.is_empty():
		return {"valid":false}
	var order: Dictionary = Session.purchase(state,best["pos"],role)
	if order.get("valid",false):
		order.merge({"action":"produce","factory":best["pos"],"reason":"strategy"},true)
	return order
