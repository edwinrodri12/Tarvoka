extends SceneTree

# F1/F2 regression (#1857). Fog limits information, never physical mobility;
# owned buildings grant local sight. Every check compares against the same
# board without fog or against a board that differs only in hidden data.
const Session = preload("res://scripts/core/BattleSession.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Orders = preload("res://scripts/ui/Battle3DOrders.gd")
const FogMove = preload("res://scripts/core/FogMovement.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	_parity_all_destinations()
	_hidden_occupant()
	_hidden_terrain()
	_charted_coastal_order()
	_no_blind_attack()
	_building_sight()
	_save_roundtrip()
	if failures > 0:
		push_error("FAIL fog mobility F1/F2: %d of %d checks" % [failures, checks])
		quit(1)
		return
	print("PASS fog mobility F1/F2: %d checks" % checks)
	quit(0)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("check failed: " + label)

func _board(fill: String = "plain") -> Array:
	var terrain := []
	for y in range(8):
		var row := []
		row.resize(10)
		row.fill(fill)
		terrain.append(row)
	return terrain

# Mixed relief so costs, road bonus, mountains and water all matter.
func _mixed_board() -> Array:
	var terrain := _board()
	for x in range(10):
		terrain[4][x] = "road"
	for cell in [Vector2i(4,2), Vector2i(5,2), Vector2i(6,5), Vector2i(2,6)]:
		terrain[cell.y][cell.x] = "forest"
	for cell in [Vector2i(6,1), Vector2i(3,6)]:
		terrain[cell.y][cell.x] = "mountain"
	for x in range(7, 10):
		for y in range(0, 3):
			terrain[y][x] = "water"
	return terrain

func _start(units: Array, terrain: Array, fog: bool, weather: String = "clear") -> Dictionary:
	return Session.start(Logistics.equip_army(units), terrain, 0, fog, false, false, true, false, weather)

func _unit(state: Dictionary, id: String) -> Dictionary:
	for unit in state["units"]:
		if unit["id"] == id:
			return unit
	return {}

# F1 core criterion: with no contact, every destination legal without fog is
# offered with fog (hint + 3D order) and resolves to the identical army.
func _parity_all_destinations() -> void:
	var cases := [
		["fighter", Vector2i(1,3), "plain", "clear"],
		["line", Vector2i(1,4), "mixed", "clear"],
		["tank", Vector2i(0,4), "mixed", "clear"],
		["tank", Vector2i(0,4), "mixed", "snow"],
		["fighter", Vector2i(1,3), "mixed", "clear"],
		["patrol", Vector2i(9,0), "mixed", "clear"],
	]
	for case in cases:
		var terrain: Array = _board() if case[2] == "plain" else _mixed_board()
		var units := [Roles.make_unit("M",0,case[1],case[0]), Roles.make_unit("E",1,Vector2i(9,7),"line")]
		var open := _start(units, terrain, false, case[3])
		var fogged := _start(units, terrain, true, case[3])
		var open_moves: Dictionary = Hints.for_unit(open,"M")["moves"]
		var fog_moves: Dictionary = Hints.for_unit(fogged,"M")["moves"]
		var label := "%s@%s %s" % [case[0], str(case[1]), case[3]]
		_check(not open_moves.is_empty(), label + " has moves")
		var hidden_offered := 0
		for cell in open_moves:
			_check(fog_moves.has(cell), label + " offers " + str(cell))
			var intent: Dictionary = Orders.legal_intent(fogged,"M",cell)
			_check(intent.get("kind","") == "move", label + " 3D order " + str(cell))
			if not Vision.visible_cells(fogged,0).has(cell):
				hidden_offered += 1
			var a: Dictionary = Session.move(open,"M",cell)
			var b: Dictionary = Session.move(fogged,"M",cell)
			_check(a["valid"] and b["valid"], label + " both valid " + str(cell))
			if a["valid"] and b["valid"]:
				_check(a["state"]["units"] == b["state"]["units"], label + " same army " + str(cell))
				_check(not b.get("interrupted", false), label + " not interrupted " + str(cell))
		if case[0] == "fighter" and case[2] == "plain":
			_check(hidden_offered > 0, "A07 reaches cells outside its sight")
			_check(fog_moves.has(Vector2i(7,3)), "A07 Android case (7,3) offered")
		# Inputs are never mutated by previews or orders.
		_check(fogged == _start(units, terrain, true, case[3]), label + " immutable")

# Two boards indistinguishable to faction 0: identical previews; the order
# never stacks, never passes through, and always spends the relocation.
func _short_sighted(id: String, pos: Vector2i) -> Dictionary:
	# Guard (move 3) with sight 1 so cells within reach stay hidden.
	var unit := Roles.make_unit(id,0,pos,"line")
	unit["vision"] = 1
	return unit

func _hidden_occupant() -> void:
	var terrain := _board()
	var empty_units := [_short_sighted("M",Vector2i(1,3)), Roles.make_unit("E",1,Vector2i(9,7),"line")]
	var trap_units := empty_units.duplicate(true)
	trap_units.append(Roles.make_unit("H",1,Vector2i(4,3),"line"))
	var empty := _start(empty_units, terrain, true)
	var trap := _start(trap_units, terrain, true)
	_check(not Vision.is_unit_visible(trap,0,"H"), "hidden occupant is hidden")
	var empty_hints: Dictionary = Hints.for_unit(empty,"M")
	var trap_hints: Dictionary = Hints.for_unit(trap,"M")
	_check(empty_hints["moves"] == trap_hints["moves"], "identical movement preview")
	_check(empty_hints["attacks"] == trap_hints["attacks"], "identical attack preview")
	var dest := Vector2i(4,3)
	_check(trap_hints["moves"].has(dest), "hidden cell offered as destination")
	_check(Orders.legal_intent(empty,"M",dest) == Orders.legal_intent(trap,"M",dest), "identical 3D intent")
	var clean: Dictionary = Session.move(empty,"M",dest)
	_check(clean["valid"] and _unit(clean["state"],"M")["pos"] == dest and not clean.get("interrupted",false), "empty board arrives")
	var blocked: Dictionary = Session.move(trap,"M",dest)
	_check(blocked["valid"] and blocked.get("interrupted",false), "occupied board interrupts")
	var mover: Dictionary = _unit(blocked["state"],"M")
	_check(mover["pos"] != dest, "never stacks")
	_check(mover["pos"].x < 4, "never passes through")
	_check(bool(mover.get("moved",false)), "relocation spent")
	if FogMove.CONTACT_POLICY == FogMove.POLICY_HALT:
		_check(mover["pos"] == Vector2i(3,3), "halts on last cell before contact")
	var again: Dictionary = Session.move(blocked["state"],"M",Vector2i(1,4))
	_check(not again["valid"], "no second free probe")
	_check(blocked["state"]["units"].size() == trap["units"].size(), "no unit lost")
	# Hidden occupant on the route, destination beyond it.
	var route_units := empty_units.duplicate(true)
	route_units.append(Roles.make_unit("H",1,Vector2i(3,3),"line"))
	var route_board := _start(route_units, terrain, true)
	_check(not Vision.is_unit_visible(route_board,0,"H"), "route occupant hidden")
	var through: Dictionary = Session.move(route_board,"M",dest)
	_check(through["valid"] and through.get("interrupted",false) and _unit(through["state"],"M")["pos"].x < 3, "route contact halts before occupant")
	# Air over a hidden ground occupant is a different layer: no contact.
	var air_units := [Roles.make_unit("F",0,Vector2i(1,3),"fighter"), Roles.make_unit("E",1,Vector2i(9,7),"line"), Roles.make_unit("H",1,Vector2i(7,3),"line")]
	var air := _start(air_units, terrain, true)
	var over: Dictionary = Session.move(air,"F",Vector2i(7,3))
	_check(over["valid"] and not over.get("interrupted",false) and _unit(over["state"],"F")["pos"] == Vector2i(7,3), "air ends over hidden ground occupant")
	# Air into a hidden aircraft on the same layer is contact.
	var sky_units := [Roles.make_unit("F",0,Vector2i(1,3),"fighter"), Roles.make_unit("E",1,Vector2i(9,7),"line"), Roles.make_unit("G",1,Vector2i(7,3),"fighter")]
	var sky := _start(sky_units, terrain, true)
	_check(not Vision.is_unit_visible(sky,0,"G"), "hidden aircraft hidden")
	var clash: Dictionary = Session.move(sky,"F",Vector2i(7,3))
	_check(clash["valid"] and clash.get("interrupted",false) and _unit(clash["state"],"F")["pos"] != Vector2i(7,3), "air never stacks on hidden aircraft")

# Unexplored terrain never shapes the preview; real costs apply on resolve.
func _hidden_terrain() -> void:
	var plain := _board()
	var walled := _board()
	for y in range(8):
		walled[y][3] = "water"
	var units := [_short_sighted("M",Vector2i(1,3)), Roles.make_unit("E",1,Vector2i(9,7),"line")]
	var a := _start(units, plain, true)
	var b := _start(units, walled, true)
	_check(not Vision.explored_cells(b,0).has(Vector2i(3,3)), "wall unexplored")
	_check(Hints.for_unit(a,"M")["moves"] == Hints.for_unit(b,"M")["moves"], "preview independent of hidden terrain")
	var beyond := Vector2i(4,3)
	_check(Hints.for_unit(b,"M")["moves"].has(beyond), "unexplored beyond offered")
	var r: Dictionary = Session.move(b,"M",beyond)
	_check(r["valid"] and r.get("interrupted",false) and _unit(r["state"],"M")["pos"] == Vector2i(2,3), "hidden water stops ground unit")
	var r2: Dictionary = Session.move(a,"M",beyond)
	_check(r2["valid"] and not r2.get("interrupted",false) and _unit(r2["state"],"M")["pos"] == beyond, "dry hidden tile reached")

func _no_blind_attack() -> void:
	var terrain := _board()
	var units := [Roles.make_unit("R",0,Vector2i(1,3),"artillery"), Roles.make_unit("H",1,Vector2i(8,3),"line"), Roles.make_unit("E",1,Vector2i(9,7),"line")]
	var state := _start(units, terrain, true)
	_check(not Vision.is_unit_visible(state,0,"H"), "target hidden")
	_check(Orders.legal_intent(state,"R",Vector2i(8,3),"H").is_empty(), "no blind 3D attack")
	_check(not Session.attack(state,"R","H")["valid"], "no blind engine attack")
	_check(not Hints.for_unit(state,"R")["attacks"].has(Vector2i(8,3)), "no blind attack hint")

# F2: owned economy sites see radius SITE_VISION_RADIUS without troops.
func _building_sight() -> void:
	var terrain := _board()
	var units := [Roles.make_unit("A",0,Vector2i(0,7),"line"), Roles.make_unit("B",1,Vector2i(9,7),"line")]
	var state: Dictionary = Session.start(units,terrain,0,true,false,true,false)
	var city := Vector2i(2,1)
	var sight0 := Vision.visible_cells(state,0)
	var sight1 := Vision.visible_cells(state,1)
	_check(sight0.has(city) and sight0.has(Vector2i(3,1)) and sight0.has(Vector2i(2,2)), "own city and neighbors visible")
	_check(not sight0.has(Vector2i(4,1)), "radius is local")
	_check(not sight1.has(city), "rival does not see our city")
	_check(not sight0.has(Vector2i(3,4)) or Vision.visible_cells(Session.start(units,terrain,0,true,false,false,false),0).has(Vector2i(3,4)), "neutral city grants nothing")
	# Capture: ownership changes move the sight with it.
	var captured: Dictionary = state.duplicate(true)
	for site in captured["economy"]["sites"]:
		if site["pos"] == city:
			site["owner"] = 1
	captured = Vision.update_exploration(captured)
	_check(not Vision.visible_cells(captured,0).has(city), "previous owner loses sight")
	_check(Vision.visible_cells(captured,1).has(city), "new owner gains sight")
	_check(Vision.explored_cells(captured,0).has(city), "explored memory kept")
	var observed := Vision.observed_state(captured,0)
	for site in observed["economy"]["sites"]:
		if site["pos"] == city:
			_check(site["owner"] == -2, "lost site ownership masked")
	# Malformed entries grant nothing.
	var bad: Dictionary = state.duplicate(true)
	bad["economy"]["sites"].append({"kind":"city","pos":"x","owner":0})
	bad["economy"]["sites"].append({"kind":"city","pos":Vector2i(40,40),"owner":0})
	_check(Vision.visible_cells(bad,0) == sight0, "malformed sites ignored")
	# Fog disabled is unchanged.
	var open: Dictionary = Session.start(units,terrain,0,false,false,true,false)
	_check(Vision.visible_cells(open,0).size() == 80, "fog off sees all")

func _save_roundtrip() -> void:
	var terrain := _board()
	var units := [Roles.make_unit("F",0,Vector2i(1,3),"fighter"), Roles.make_unit("E",1,Vector2i(9,7),"line")]
	var state := _start(units, terrain, true)
	var moved: Dictionary = Session.move(state,"F",Vector2i(7,3))
	_check(moved["valid"], "fog move valid")
	var decoded: Variant = Codec.decode(Codec.encode(moved["state"]))
	_check(decoded == moved["state"], "fog move survives save/load")
	_check(Vision.explored_cells(moved["state"],0).has(Vector2i(9,3)), "arrival explores")


func _charted_coastal_order() -> void:
	var terrain := _board()
	for y in range(8):
		for x in range(3,10):
			terrain[y][x]="water"
	var unit := _short_sighted("M",Vector2i(1,3))
	unit["vision"]=3
	var state := _start([unit,Roles.make_unit("E",1,Vector2i(1,7),"line")],terrain,true)
	var water := Vector2i(3,3)
	_check(Vision.explored_cells(state,0).has(water),"coast tile already charted")
	_check(Orders.legal_intent(state,"M",water).get("kind")=="move","charted sea tap stages an approach")
	var result := Session.move(state,"M",water)
	_check(result.get("valid",false) and result.get("interrupted",false),"coast order stops short")
	_check(_unit(result["state"],"M")["pos"]==Vector2i(2,3),"an infantry advances to the coast without entering water")
	_check(_unit(state,"M")["pos"]==Vector2i(1,3),"the source board is unchanged")
