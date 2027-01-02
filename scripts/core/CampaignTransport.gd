extends RefCounted

const Field = preload("res://scripts/core/CampaignGroundField.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")

const INFANTRY := ["line","scout","piercer","assault","engineer"]

static func embark(field: Dictionary, cargo: Array, carrier_id: String, id: String, capacity: int) -> bool:
    var carrier: Dictionary = Field.unit(field,carrier_id)
    var passenger: Dictionary = Field.unit(field,id)
    if cargo.size() >= capacity or int(carrier.get("hp",0)) <= 0 or not Turns.can_act(passenger,0):
        return false
    if carrier["faction"] != 0 or not passenger["role"] in INFANTRY:
        return false
    if Field.distance(carrier["pos"],passenger["pos"]) != 1:
        return false
    if Tape.listening():
        Tape.boarded(id,passenger["pos"],carrier["pos"])
    field["units"].erase(passenger)
    cargo.append(passenger)
    return true

static func unload(field: Dictionary, cargo: Array, carrier_id: String, destination: Vector2i) -> bool:
    var carrier: Dictionary = Field.unit(field,carrier_id)
    if cargo.is_empty() or not Turns.can_act(carrier,0):
        return false
    var terrain: Array = field["terrain"]
    if not Rules.inside(destination,terrain) or Field.distance(carrier["pos"],destination) != 1:
        return false
    if Rules.movement_cost_for(terrain[destination.y][destination.x]) < 0:
        return false
    for unit in field["units"]:
        if unit["hp"] > 0 and unit["pos"] == destination:
            return false
    var passenger: Dictionary = cargo.pop_front()
    if Tape.listening():
        Tape.landed(passenger["id"],carrier["pos"],destination)
    passenger["pos"] = destination
    passenger["acted"] = true
    passenger["moved"] = true
    field["units"].append(passenger)
    carrier["acted"] = true
    return true
