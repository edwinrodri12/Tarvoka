extends RefCounted

# The orders of a match, written the same way for both phones. The phone
# that keeps the battle checks their shape here and their legality with the
# same rules as any other order.
const Session = preload("res://scripts/core/BattleSession.gd")
const FIELDS := {
	"move":["unit","cell"], "attack":["unit","target"], "deploy_camp":["unit","camp"], "attack_camp":["unit","cell"],
	"resupply":["unit"], "power":[], "upgrade":["cell"], "refit":["unit","kit"], "purchase":["cell","role"],
	"embark":["unit","target"], "unload":["unit","target","cell"], "end_turn":[]
}

static func valid(order: Variant) -> bool:
	if not order is Dictionary or not order.get("kind") is String or not FIELDS.has(order["kind"]):
		return false
	var fields: Array = FIELDS[order["kind"]]
	if order.size() != fields.size()+1:
		return false
	for field in fields:
		var value: Variant = order.get(field)
		if field == "cell":
			if not value is Vector2i:
				return false
		elif not value is String or value.is_empty() or value.length() > 64:
			return false
	return true

static func apply(state: Dictionary, order: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	match order["kind"]:
		"move": result = Session.move(state,order["unit"],order["cell"])
		"attack": result = Session.attack(state,order["unit"],order["target"])
		"deploy_camp": result = Session.deploy_camp(state,order["unit"],order["camp"])
		"attack_camp": result = Session.attack_camp(state,order["unit"],order["cell"])
		"resupply": result = Session.resupply(state,order["unit"])
		"power": result = Session.activate_power(state)
		"upgrade": result = Session.upgrade_facility(state,order["cell"])
		"refit": result = Session.refit_unit(state,order["unit"],order["kit"])
		"purchase": result = Session.purchase(state,order["cell"],order["role"])
		"embark": result = Session.embark(state,order["unit"],order["target"])
		"unload": result = Session.unload(state,order["unit"],order["target"],order["cell"])
		"end_turn": result = Session.end_turn(state)
	return result

# As the board presents the orders of a rival, person or computer.
static func shown(order: Dictionary, result: Dictionary) -> Dictionary:
	var next: Dictionary = result.duplicate(false)
	next["action"] = "produce" if order["kind"] == "purchase" else order["kind"]
	if order["kind"] in ["attack","attack_camp"]:
		next["attacker_id"] = order["unit"]
	elif order.has("unit"):
		next["unit_id"] = order["unit"]
	if order["kind"] == "attack":
		next["defender_id"] = order["target"]
	return next