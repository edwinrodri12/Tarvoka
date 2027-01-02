extends RefCounted

# Edwin (24-dic): the powers of the leaders belong to the whole game. In the
# story whoever leads a chapter may use theirs once per mission, from the
# second round. It is one more order of the mission: it is saved with the
# others and played again when the mission is resumed, so a game saved before
# this opens exactly as it was. The first chapters teach the orders and have
# no power, nor have the truces of 26 and 41, where it could do nothing.
# Evolution stays in the skirmish: missions have no income.
const Powers = preload("res://scripts/core/CommanderPowers.gd")
const Actions = preload("res://scripts/core/BattleActions.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")

const ORDER := "power3"
# Missions saved before the figures of the powers were balanced replay theirs.
# In the second set the tide only healed whoever could move again.
const SECOND_ORDER := "power2"
const SECOND_FIGURES := {"gold":350,"mend":2,"tide":3,"heal":3,"rain":2,"shadow":4,"hush":1,"pacto_escarlata":2,"legion_ambar":3,"orden_onix":1}
const FIRST_ORDER := "power"
const FIRST_FIGURES := {"gold":1000,"mend":0,"tide":0,"heal":4,"rain":3,"shadow":8,"hush":0,"pacto_escarlata":2,"legion_ambar":4,"orden_onix":1}
const FIRST_ROUND := 2
# Who leads each chapter, from the eighth on (an index of VisualStyle).
const LEADERS := {8:5,9:0,10:1,11:0,12:2,13:3,14:4,15:6,16:5,17:7,18:1,19:2,20:6,21:4,22:1,23:2,24:0,25:3,27:6,28:5,29:4,
	30:0,31:7,32:0,33:1,34:3,35:4,36:2,37:6,38:0,39:5,40:7,42:4,43:5,44:6,45:1,46:3,47:0,48:7,49:0,50:7}
# Where the mission forbids firing at somebody, the powers spare them too.
const TARGETS := {39:["P"]}
const STRIKES := ["legion_ambar","orden_onix"]
const SOLAR := "confederacion_solar"
const SOLAR_REPAIR := 2

static func available(chapter: int) -> bool:
	return LEADERS.has(chapter)

static func number(chapter: String) -> int:
	return chapter.trim_prefix("C").to_int()

static func key(chapter: int) -> String:
	return Style.FACTIONS[LEADERS[chapter]]["key"] if available(chapter) else ""

static func title(chapter: int) -> String:
	return Powers.POWERS[key(chapter)][0]

static func description(chapter: int) -> String:
	# There is no treasury in a mission: the gold pays for repairs.
	if key(chapter) == SOLAR:
		return "El tesoro paga hasta %d PV de reparaciones y un depósito lleno para cada unidad." % SOLAR_REPAIR
	return Powers.POWERS[key(chapter)][1]

static func used(state: Dictionary) -> bool:
	return state.get("history",[]).any(is_order)

static func is_order(order: String) -> bool:
	return order in [ORDER,SECOND_ORDER,FIRST_ORDER]

# {ready, reason, summary}: what the player reads before confirming.
static func quote(chapter: int, state: Dictionary) -> Dictionary:
	return _quote(chapter,state,{})

static func activate(chapter: int, state: Dictionary, order: String = ORDER) -> Dictionary:
	var changes := {}
	var answer: Dictionary = _quote(chapter,state,changes,{ORDER:Powers.FIGURES,SECOND_ORDER:SECOND_FIGURES}.get(order,FIRST_FIGURES))
	if not answer["ready"]:
		return {"valid":false,"state":state,"summary":answer["reason"]}
	var next: Dictionary = state.duplicate(true)
	for index in changes:
		var unit: Dictionary = next["field"]["units"][index]
		var left: int = changes[index].get("hp",unit["hp"])
		if Tape.listening() and left < unit["hp"]:
			Tape.struck(unit,left,key(chapter))
		elif Tape.listening() and left > unit["hp"]:
			Tape.mended(unit,left)
		unit.merge(changes[index],true)
	next["history"].append(order)
	return {"valid":true,"state":next,"summary":answer["summary"]}

static func _quote(chapter: int, state: Dictionary, changes: Dictionary, figures: Dictionary = Powers.FIGURES) -> Dictionary:
	var answer := {"ready":false,"reason":"","summary":""}
	if not available(chapter) or state.get("status") != "active" or not state.get("history") is Array:
		answer["reason"] = "Este capítulo no tiene poder."
		return answer
	if used(state):
		answer["reason"] = "Ya se ha usado en esta misión."
		return answer
	if state["turn"] < FIRST_ROUND:
		answer["reason"] = "Disponible desde la segunda ronda."
		return answer
	var leader: String = key(chapter)
	answer["summary"] = _repairs(state["field"],changes) if leader == SOLAR else Powers._plan(_seen(chapter,state,leader),0,leader,changes,figures)
	answer["ready"] = not changes.is_empty()
	if not answer["ready"]:
		answer["reason"] = "Todas las unidades están completas." if leader == SOLAR else str(Powers.POWERS[leader][2])
	return answer

# The field with what the rules of the powers ask about.
static func _seen(chapter: int, state: Dictionary, leader: String) -> Dictionary:
	var field: Dictionary = state["field"].duplicate(true)
	field["faction"] = 0
	var fired: Array = _fired(state["history"])
	for unit in field["units"]:
		if unit["id"] in fired:
			unit["volley_spent"] = true
		if leader in STRIKES and unit["faction"] == 1 and TARGETS.has(chapter) and unit["id"] not in TARGETS[chapter]:
			unit["hp"] = 0
	return field

# Units that have fired in this round.
static func _fired(history: Array) -> Array:
	var ids: Array = []
	for order in history:
		if order == "end":
			ids.clear()
		elif order.begins_with("attack:"):
			ids.append(order.get_slice(":",1))
	return ids

static func _repairs(field: Dictionary, changes: Dictionary) -> String:
	var healed := 0
	for i in range(field["units"].size()):
		var unit: Dictionary = field["units"][i]
		if unit["hp"] <= 0 or unit["faction"] != 0:
			continue
		var paid := {}
		var heal: int = mini(SOLAR_REPAIR,Actions._maximum_hp(unit)-unit["hp"])
		if heal > 0:
			paid["hp"] = unit["hp"]+heal
			healed += heal
		if unit.has("fuel") and unit["fuel"] < Logistics.fuel_capacity(unit["role"]):
			paid["fuel"] = Logistics.fuel_capacity(unit["role"])
		if not paid.is_empty():
			changes[i] = paid
	return "" if changes.is_empty() else ("+%d PV · " % healed if healed > 0 else "")+"Unidades atendidas · %d" % changes.size()