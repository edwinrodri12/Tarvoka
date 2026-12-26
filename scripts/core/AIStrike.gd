extends RefCounted

# What sets the veteran computer apart: it weighs every "move there and hit
# that one" of its army by what both sides would lose, instead of advancing
# first and firing at whatever ends up in range. It knows no more than the
# others and gets nothing for free.
const Session = preload("res://scripts/core/BattleSession.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const TerrainTactics = preload("res://scripts/core/TerrainTactics.gd")
const PLAIN_VALUE := 250 # Units without a price in the shop.
const KILL := 0.35 # Extra worth of removing an enemy altogether.
const EXPOSURE := 0.3 # Not every enemy in reach will pick this target.

static func value(unit: Dictionary) -> float:
	var price: int = Economy.cost(str(unit.get("role","")))
	return float(price if price > 0 else PLAIN_VALUE)

static func _full(unit: Dictionary) -> float:
	return float(BattleActions._maximum_hp(unit))

# "cells": legal, visible destinations of one unit, without its own tile.
static func plan(knowledge: Dictionary, friends: Array, enemies: Array, cells: Callable) -> Dictionary:
	var best := {"score":0.0}
	var terrain: Array = knowledge["terrain"]
	var economy: Dictionary = knowledge.get("economy",{})
	var sieges: Dictionary = _sieges(economy)
	var hurts: Dictionary = {}
	for unit in friends:
		if not Logistics.can_fire(unit) or BattleActions.Electronic.jammed(unit,knowledge["units"]):
			continue
		var targets: Array = enemies.filter(func(enemy): return Domains.can_attack(unit,enemy))
		if targets.is_empty():
			continue
		var stops: Array = [unit["pos"]]
		if Turns.can_move(unit,unit["faction"]) and sieges.get(unit["pos"],"") != unit["id"]:
			stops.append_array(cells.call(unit))
		var worth: float = value(unit)
		var one_way: bool = unit.get("role","") in BattleActions.ONE_WAY_ROLES
		var here: float = 0.0 if one_way else _exposure(unit,unit["pos"],enemies,hurts)
		for enemy in targets:
			var stop: Vector2i = unit["pos"]
			var safest := INF
			for cell in stops:
				var gap: int = absi(cell.x-enemy["pos"].x)+absi(cell.y-enemy["pos"].y)
				if gap < int(unit.get("attack_min_range",1)) or gap > int(unit.get("attack_range",1)):
					continue
				var risk: float = 0.0 if one_way else _exposure(unit,cell,enemies,hurts)-0.6*TerrainTactics.COVER.get(terrain[cell.y][cell.x],0)
				# Farther from its reach, when the weapon allows it.
				risk -= 0.4*gap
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
			var prize: float = value(enemy)
			var score: float = prize*float(exchange["damage"])/_full(enemy)
			if exchange["defeated"]:
				score += prize*KILL
			if sieges.get(enemy["pos"],"") == enemy["id"]:
				score += 150.0 # It is taking one of our buildings.
			if one_way:
				score -= worth
			else:
				score -= worth*float(exchange["counter_damage"])/_full(unit)
				score -= EXPOSURE*worth*maxf(0.0,_exposure(unit,stop,enemies,hurts)-here)/_full(unit)
			if score > best["score"]:
				best = {"score":score,"unit":unit["id"],"enemy":enemy["id"],"cell":stop,"here":stop == unit["pos"]}
	return best

static func _sieges(economy: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for site in economy.get("sites",[]):
		if site.has("capture"):
			result[site["pos"]] = site["capture"].get("unit","")
	return result

# Damage that the enemies in reach of a tile could do next turn, capped by
# what the unit has left.
static func _exposure(unit: Dictionary, cell: Vector2i, enemies: Array, hurts: Dictionary) -> float:
	var total := 0.0
	for enemy in enemies:
		if absi(cell.x-enemy["pos"].x)+absi(cell.y-enemy["pos"].y) > int(enemy.get("move_points",0))+int(enemy.get("attack_range",1)):
			continue
		var key: String = enemy["id"]+">"+unit["id"]
		if not hurts.has(key):
			hurts[key] = 0.0 if not Domains.can_attack(enemy,unit) else float(Roles.resolve(enemy,unit).get("damage",0))
		total += hurts[key]
	return minf(total,float(unit["hp"]))

static func order(state: Dictionary, chosen: Dictionary) -> Dictionary:
	if not chosen.has("unit"):
		return {"valid":false}
	var result: Dictionary
	if chosen["here"]:
		result = Session.attack(state,chosen["unit"],chosen["enemy"])
		if result.get("valid",false):
			result["action"] = "attack"
	else:
		result = Session.move(state,chosen["unit"],chosen["cell"])
		if result.get("valid",false):
			result.merge({"action":"move","reason":"strike","unit_id":chosen["unit"],"destination":chosen["cell"]},true)
	return result