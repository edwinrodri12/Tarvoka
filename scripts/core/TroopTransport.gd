extends RefCounted

# Troop carriers (MILITARY_UNIT_CATALOG G07, G08, A06 and M07). A passenger
# leaves the board and travels in the record of its carrier, so everything
# that reads the board keeps counting only what stands on it. It captures,
# fights and is seen again once it is on the ground.
const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const CARGO := "cargo"
const CAPACITY := {"apc":2,"ifv":1,"transport_heli":2,"landing_ship":2}
# Taken from the carrier when the passenger lands.
static var LEFT_BEHIND := ["pos","faction","acted","moved","command",CARGO]
static var NEIGHBOURS := [Vector2i(0,-1),Vector2i(1,0),Vector2i(0,1),Vector2i(-1,0)]

static func capacity(role: String) -> int:
	return CAPACITY.get(role,0)

static func aboard(unit: Dictionary) -> Array:
	return unit[CARGO] if unit.get(CARGO) is Array else []

static func on_foot(unit: Dictionary) -> bool:
	return Domains.domain(unit) == Domains.GROUND and Logistics.fuel_capacity(str(unit.get("role",""))) == 0

# Soldiers fit everywhere, vehicles only in the landing ship.
static func fits(carrier_role: String, passenger: Dictionary) -> bool:
	if capacity(carrier_role) == 0 or not aboard(passenger).is_empty():
		return false
	return Domains.domain(passenger) == Domains.GROUND if carrier_role == "landing_ship" else on_foot(passenger)

static func find(units: Array, id: String) -> Dictionary:
	for unit in units:
		if unit["id"] == id:
			return unit
	return {}

# Next to the carrier, or right under it when it flies.
static func reaches(carrier: Dictionary, cell: Vector2i) -> bool:
	var gap: Vector2i = (carrier["pos"]-cell).abs()
	return gap.x+gap.y == 1 or (gap == Vector2i.ZERO and Domains.layer(carrier) == Domains.AIR)

static func can_board(carrier: Dictionary, passenger: Dictionary, side: int) -> bool:
	return int(carrier.get("hp",0)) > 0 and carrier["faction"] == side and Turns.can_act(passenger,side) \
		and Commands.of(carrier) == Commands.of(passenger) and fits(str(carrier.get("role","")),passenger) \
		and aboard(carrier).size() < capacity(carrier["role"]) and reaches(carrier,passenger["pos"])

# Carriers this unit can step into right now, in roster order.
static func carriers_for(state: Dictionary, unit_id: String) -> Array[String]:
	var result: Array[String] = []
	var passenger: Dictionary = find(state["units"],unit_id)
	if passenger.is_empty() or not Turns.can_act(passenger,state["faction"]):
		return result
	for unit in state["units"]:
		if capacity(str(unit.get("role",""))) > 0 and can_board(unit,passenger,state["faction"]):
			result.append(unit["id"])
	return result

static func landed(carrier: Dictionary, index: int, cell: Vector2i) -> Dictionary:
	var unit: Dictionary = carrier[CARGO][index].duplicate(true)
	unit["pos"] = cell
	unit["faction"] = carrier["faction"]
	unit["acted"] = true
	unit["moved"] = true
	if carrier.has(Commands.TAG):
		unit[Commands.TAG] = carrier[Commands.TAG]
	return unit

# Ground beside the carrier where a passenger could stand. "units" may be
# only those that the player sees: the order itself is resolved on the board.
static func landing_cells(terrain: Array, units: Array, carrier: Dictionary, side: int) -> Dictionary:
	var cells: Dictionary = {}
	if aboard(carrier).is_empty() or not Turns.can_act(carrier,side):
		return cells
	for step in NEIGHBOURS+([Vector2i.ZERO] if Domains.layer(carrier) == Domains.AIR else []):
		var cell: Vector2i = carrier["pos"]+step
		if Rules.inside(cell,terrain) and Rules.movement_cost_for(terrain[cell.y][cell.x],Domains.GROUND) >= 0:
			cells[cell] = 1
	for unit in units:
		if int(unit.get("hp",0)) > 0 and cells.has(unit["pos"]) and Domains.layer(unit) != Domains.AIR:
			cells.erase(unit["pos"])
	return cells

static func embark(state: Dictionary, unit_id: String, carrier_id: String) -> Dictionary:
	var units: Array = state["units"].duplicate(true)
	var passenger: Dictionary = find(units,unit_id)
	var carrier: Dictionary = find(units,carrier_id)
	if passenger.is_empty() or carrier.is_empty() or not can_board(carrier,passenger,state["faction"]):
		return {"valid":false}
	units.erase(passenger)
	for key in LEFT_BEHIND:
		passenger.erase(key)
	if passenger.has("reacted"):
		passenger["reacted"] = false # Ready to answer fire when it lands.
	carrier[CARGO] = aboard(carrier)+[passenger]
	return {"valid":true,"units":units}

# Whoever lands has spent the turn, and the carrier does not drive on.
static func unload(state: Dictionary, carrier_id: String, passenger_id: String, cell: Vector2i) -> Dictionary:
	var units: Array = state["units"].duplicate(true)
	var carrier: Dictionary = find(units,carrier_id)
	if carrier.is_empty() or not landing_cells(state["terrain"],units,carrier,state["faction"]).has(cell):
		return {"valid":false}
	var cargo: Array = aboard(carrier)
	for index in range(cargo.size()):
		if cargo[index]["id"] == passenger_id:
			units.append(landed(carrier,index,cell))
			cargo.remove_at(index)
			if cargo.is_empty():
				carrier.erase(CARGO)
			carrier["moved"] = true
			return {"valid":true,"units":units}
	return {"valid":false}