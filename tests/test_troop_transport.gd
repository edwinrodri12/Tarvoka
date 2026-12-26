extends SceneTree
# Carriers in ordinary battles: G07, G08, A06 and M07.
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Transport = preload("res://scripts/core/TroopTransport.gd")
const Orders = preload("res://scripts/lan/LanOrders.gd")
const View = preload("res://scripts/lan/LanView.gd")
const Results = preload("res://scripts/ui/ResultsData.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("TRANSPORT: "+what)

# Land to the left, sea in the middle column, land to the right.
func _state(roles: Array, fog: bool = false) -> Dictionary:
	var terrain: Array = []
	for y in range(8):
		var row: Array = []
		for x in range(10):
			row.append("water" if x in [4,5] else ("mountain" if y == 7 else "plain"))
		terrain.append(row)
	var units: Array = [Roles.make_unit("E",1,Vector2i(9,6),"line")]
	for entry in roles:
		units.append(Roles.make_unit(entry[0],entry[3] if entry.size() > 3 else 0,entry[2],entry[1]))
	return Session.start(units,terrain,0,fog,false,true,true)

func _unit(state: Dictionary, id: String) -> Dictionary:
	return Transport.find(state["units"],id)

func _saved(state: Dictionary, what: String) -> void:
	_check(Codec.decode(Codec.encode(state)) == state,"saved: "+what)

func _rules() -> void:
	var state: Dictionary = _state([["T","apc",Vector2i(2,2)],["A","line",Vector2i(2,3)],["B","infantry_medic",Vector2i(1,2)],["C","engineer",Vector2i(3,2)],["K","tank",Vector2i(2,1)]])
	_check(Transport.carriers_for(state,"A") == (["T"] as Array[String]) and Transport.carriers_for(state,"K").is_empty(),"soldiers fit, a tank does not")
	var one: Dictionary = Session.embark(state,"A","T")
	_check(one["valid"] and _unit(one["state"],"A").is_empty() and _unit(state,"A")["pos"] == Vector2i(2,3),"on board, the old board untouched")
	_saved(one["state"],"one aboard")
	var two: Dictionary = Session.embark(one["state"],"B","T")
	_check(two["valid"] and not Session.embark(two["state"],"C","T")["valid"],"two seats, not three")
	_check(not Session.embark(state,"A","K")["valid"] and not Session.embark(state,"T","A")["valid"],"only carriers carry")
	# Drives on with both, lets them out and stays there.
	var moved: Dictionary = Session.move(two["state"],"T",Vector2i(3,4))
	_check(moved["valid"] and _unit(moved["state"],"T")["cargo"].size() == 2,"the load travels")
	_saved(moved["state"],"two aboard")
	_check(Session.unload(moved["state"],"T","A",Vector2i(4,4))["valid"] == false,"nobody steps into the sea")
	_check(Session.unload(moved["state"],"T","Z",Vector2i(3,5))["valid"] == false and Session.unload(moved["state"],"T","A",Vector2i(1,4))["valid"] == false,"nobody else, nowhere else")
	var out: Dictionary = Session.unload(moved["state"],"T","B",Vector2i(3,5))
	var medic: Dictionary = _unit(out["state"],"B")
	_check(out["valid"] and medic["pos"] == Vector2i(3,5) and medic["acted"] and medic["hp"] == 8 and medic["faction"] == 0,"the second one may step out first, spent")
	_check(not Session.move(out["state"],"B",Vector2i(3,6))["valid"],"and waits for the next turn")
	var last: Dictionary = Session.unload(out["state"],"T","A",Vector2i(2,4))
	_check(last["valid"] and not _unit(last["state"],"T").has("cargo"),"empty again")
	_saved(last["state"],"everybody out")
	var parked: Dictionary = Session.move(state,"T",Vector2i(3,3))["state"]
	var spent: Dictionary = Session.unload(Session.embark(parked,"A","T")["state"],"T","A",Vector2i(3,4))
	_check(not Session.move(spent["state"],"T",Vector2i(2,3))["valid"],"no driving after a landing")
	# Next turn everybody is ready.
	var later: Dictionary = Session.end_turn(Session.end_turn(last["state"])["state"])["state"]
	_check(not _unit(later,"A")["acted"] and Session.move(later,"A",Vector2i(1,4))["valid"],"ready next turn")
	# A passenger with a spent turn does not board; the rival's carrier neither.
	var tired: Dictionary = state.duplicate(true)
	_unit(tired,"A")["acted"] = true
	_check(not Session.embark(tired,"A","T")["valid"],"spent units stay")
	var rival: Dictionary = _state([["T","apc",Vector2i(2,2),1],["A","line",Vector2i(2,3)]])
	_check(not Session.embark(rival,"A","T")["valid"],"not into the enemy's")
	# IFV takes one.
	var ifv: Dictionary = _state([["T","ifv",Vector2i(2,2)],["A","line",Vector2i(2,3)],["B","line",Vector2i(1,2)]])
	_check(not Session.embark(Session.embark(ifv,"A","T")["state"],"B","T")["valid"],"one seat in the G08")

func _air_and_sea() -> void:
	var state: Dictionary = _state([["H","transport_heli",Vector2i(3,3)],["S","landing_ship",Vector2i(4,5)],["A","line",Vector2i(3,3)],["K","tank",Vector2i(3,5)],["P","apc",Vector2i(3,2)]])
	var flying: Dictionary = Session.embark(state,"A","H")
	_check(flying["valid"],"boards from under the helicopter")
	var over: Dictionary = Session.move(flying["state"],"H",Vector2i(6,4))["state"]
	var landed: Dictionary = Session.unload(over,"H","A",Vector2i(6,4))
	_check(landed["valid"] and _unit(landed["state"],"A")["pos"] == Vector2i(6,4),"lands right below, on the city")
	_saved(landed["state"],"both layers")
	var held: Dictionary = Session.end_turn(landed["state"])["state"]
	_check(held["economy"]["sites"].any(func(site): return site["pos"] == Vector2i(6,4) and (site["owner"] == 0 or site.has("capture"))),"whoever landed captures")
	_check(not Session.embark(state,"K","H")["valid"] and not Session.embark(state,"K","P")["valid"],"no tanks in the air or in the G07")
	var ship: Dictionary = Session.embark(state,"K","S")
	_check(ship["valid"],"a tank fits in the landing ship")
	var far: Dictionary = Session.move(ship["state"],"S",Vector2i(5,5))["state"]
	var beach: Dictionary = Session.unload(far,"S","K",Vector2i(6,5))
	_check(beach["valid"] and _unit(beach["state"],"K")["ammo"] == _unit(state,"K")["ammo"],"on the other shore with its supplies")
	_check(not Session.unload(far,"S","K",Vector2i(5,4))["valid"],"never into the water")
	_saved(far,"at sea")
	# A loaded carrier does not fit in another one.
	var full: Dictionary = _state([["S","landing_ship",Vector2i(4,3)],["P","apc",Vector2i(3,3)],["A","line",Vector2i(3,2)]])
	_check(Session.embark(full,"P","S")["valid"] and not Session.embark(Session.embark(full,"A","P")["state"],"P","S")["valid"],"empty G07 yes, loaded no")

func _loss_and_forgery() -> void:
	var state: Dictionary = Session.embark(_state([["T","apc",Vector2i(2,2)],["A","line",Vector2i(2,3)],["X","tank",Vector2i(3,3),1]]),"A","T")["state"]
	_unit(state,"T")["hp"] = 1
	state = Session.end_turn(state)["state"]
	var hit: Dictionary = Session.attack(Session.move(state,"X",Vector2i(3,2))["state"],"X","T")
	_check(hit["valid"] and hit["state"]["winner"] == 1,"the load is lost with its carrier")
	_saved(hit["state"],"lost load")
	var report: Dictionary = Results.report(hit["state"])
	_check(report["recorded_losses"][0] == 2,"both count as losses")
	var good: Dictionary = Session.embark(_state([["T","apc",Vector2i(2,2)],["A","line",Vector2i(2,3)]]),"A","T")["state"]
	_check(Results.report(Session.surrender(good)["state"])["survivors"][0] == 2,"passengers survive")
	for lie in [[],["x"],[{"id":"A"}],good["units"][1].get("cargo",[]) ]:
		var forged: Dictionary = good.duplicate(true)
		if lie == good["units"][1].get("cargo",[]):
			lie = lie+lie # Twice the same soldier.
		_unit(forged,"T")["cargo"] = lie
		_check(Codec.encode(forged).is_empty() and not Session.move(forged,"T",Vector2i(2,1))["valid"],"forged load refused: %d" % lie.size())
	var other: Dictionary = good.duplicate(true)
	_unit(other,"E")["cargo"] = _unit(good,"T")["cargo"].duplicate(true)
	_unit(other,"T").erase("cargo")
	_check(Codec.encode(other).is_empty(),"a soldier carries nobody")

func _hidden() -> void:
	var state: Dictionary = Session.embark(_state([["T","apc",Vector2i(3,3)],["A","line",Vector2i(2,3)],["W","uav_recon",Vector2i(6,3),1]],true),"A","T")["state"]
	var seen: Dictionary = Session.Visibility.observed_state(state,1)
	_check(not _unit(seen,"T").is_empty() and not _unit(seen,"T").has("cargo"),"the rival sees the vehicle, not the load")
	_check(_unit(Session.Visibility.observed_state(state,0),"T").has("cargo"),"its owner does")
	_check(not _unit(View.guest_state(state),"T").has("cargo"),"nor the other phone")
	var theirs: Dictionary = View.guest_state(Session.embark(View.swapped(_state([["T","apc",Vector2i(3,3)],["A","line",Vector2i(2,3)]],true)),"A","T")["state"])
	_check(_unit(theirs,"T")["faction"] == 0 and Transport.aboard(_unit(theirs,"T")).size() == 1,"a guest keeps its own load")
	var landing: Dictionary = {"kind":"unload","unit":"T","target":"A","cell":Vector2i(3,4)}
	var out: Dictionary = Session.unload(state,"T","A",Vector2i(3,4))
	_check(View.facts(state,landing,out)["unit_id"] == "A" and Board._ai_action_observable(View.swapped(state),{"action":"unload","unit_id":"T","passenger_id":"A","state":View.swapped(out["state"])}),"a landing in sight is shown")
	_check(Orders.valid({"kind":"embark","unit":"A","target":"T"}) and Orders.valid({"kind":"unload","unit":"T","target":"A","cell":Vector2i(3,4)}) and not Orders.valid({"kind":"unload","unit":"T","cell":Vector2i(3,4)}),"orders between phones")

func _on_screen() -> void:
	var board = Board.new()
	root.add_child(board)
	board.autosave_enabled = false
	board.new_game(0,false,false,false,true,true,true)
	board.state = _state([["T","apc",Vector2i(2,2)],["A","line",Vector2i(2,3)],["B","infantry_medic",Vector2i(1,2)]])
	board.selected_id = "A"
	_check(board.cargo_action().get("kind") == "embark" and board.use_cargo_action(),"the button puts it on board")
	_check(board.selected_id == "T" and board.message.contains("1 de 2"),"the carrier stays in hand")
	board.selected_id = "B"
	board.use_cargo_action()
	_check(board.cargo_action()["text"] == "DESEMBARCAR" and board.landing_passenger().is_empty(),"offers to land")
	board.use_cargo_action()
	_check(board.landing_passenger()["id"] == "A" and board.cargo_action()["text"] == "BAJA: GUARDIA","first the first")
	board.use_cargo_action()
	_check(board.landing_passenger()["id"] == "B","then the other")
	board.use_cargo_action()
	_check(board.landing_passenger().is_empty(),"then nobody")
	board.use_cargo_action()
	board.tap_tactical_cell(Vector2i(7,7))
	_check(board.landing_passenger().is_empty() and Transport.aboard(_unit(board.state,"T")).size() == 2,"a tap elsewhere cancels")
	board.selected_id = "T"
	board.use_cargo_action()
	board.tap_tactical_cell(Vector2i(2,1))
	_check(_unit(board.state,"A").get("pos") == Vector2i(2,1) and board.landing_passenger()["id"] == "B","one lands, the next is ready")
	board.tap_tactical_cell(Vector2i(3,2))
	_check(_unit(board.state,"B").get("pos") == Vector2i(3,2) and board.cargo_action().is_empty(),"and out")
	board.queue_free()

# The computer rides when that is faster, and never otherwise.
func _computer() -> void:
	var terrain: Array = []
	for y in range(24):
		var row: Array = []
		for x in range(32):
			row.append("water" if x in [15,16] and y != 22 else "plain")
		terrain.append(row)
	var state: Dictionary = Session.start([Roles.make_unit("E",1,Vector2i(31,23),"line"),Roles.make_unit("H",0,Vector2i(2,3),"transport_heli"),Roles.make_unit("A",0,Vector2i(3,4),"line"),Roles.make_unit("B",0,Vector2i(2,5),"line")],terrain,0,false,false,true,true)
	for site in state["economy"]["sites"]:
		site["owner"] = 0 if site["pos"].x < 16 else (-1 if site["kind"] == "city" else 1)
	state["economy"]["credits"] = [0,0]
	_check(Codec.decode(Codec.encode(state)) == state,"a legal board")
	var seen := {"embark":0,"unload":0}
	var taken := 0
	for turn in range(12):
		for guard in range(24):
			var order: Dictionary = AI.step(state)
			if not order.get("valid",false):
				break
			_check(not Codec.encode(order["state"]).is_empty(),"legal order "+str(order.get("action")))
			if seen.has(order.get("action","")):
				seen[order["action"]] += 1
			state = order["state"]
		var next: Dictionary = Session.end_turn(Session.end_turn(state)["state"])
		if not next["valid"]:
			break
		state = next["state"]
		for site in state["economy"]["sites"]:
			if site["pos"].x >= 16 and site["owner"] == 0 and taken == 0:
				taken = turn+1
	print("computer: ",seen," first building across after turn ",taken)
	_check(seen["embark"] >= 2 and seen["unload"] >= 2 and taken > 0,"the computer uses its helicopter")

func _run() -> void:
	_computer()
	_rules()
	_air_and_sea()
	_loss_and_forgery()
	_hidden()
	_on_screen()
	print("PASS troop transport: %d checks" % checks if failures == 0 and checks > 60 else "FAIL troop transport: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)