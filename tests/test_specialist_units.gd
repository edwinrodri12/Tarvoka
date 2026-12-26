extends SceneTree
# Jammers (G15) and submarines (M06) do what the shop says.
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Electronic = preload("res://scripts/core/ElectronicWarfare.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Doctrine = preload("res://scripts/core/CombatDoctrine.gd")
const View = preload("res://scripts/lan/LanView.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Terrain3D = preload("res://scripts/ui/BattleTerrain3D.gd")
const Orders3D = preload("res://scripts/ui/Battle3DOrders.gd")
const Minimap = preload("res://scripts/ui/BattleMinimap.gd")
const Report = preload("res://scripts/ui/BattleReport.gd")
const Detail = preload("res://scripts/ui/UnitDetailData.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SPECIALISTS: "+what)

func _state(roles: Array, fog: bool, sea: bool) -> Dictionary:
	var terrain: Array = []
	for y in range(8):
		var row: Array = []
		row.resize(10)
		row.fill("water" if sea and y < 6 else "plain")
		terrain.append(row)
	var units: Array = []
	for entry in roles:
		units.append(Roles.make_unit(entry[0],entry[3],entry[2],entry[1]))
	return Session.start(units,terrain,0,fog,false,false,true)

func _unit(state: Dictionary, id: String) -> Dictionary:
	return Session.Transport.find(state["units"],id)

func _jammer() -> void:
	var state: Dictionary = _state([["D","fpv",Vector2i(4,4),0],["T","tank",Vector2i(5,4),1],["J","ew",Vector2i(7,4),1],["K","tank",Vector2i(4,3),0]],false,false)
	_check(Electronic.jammed(_unit(state,"D"),state["units"]) and not Electronic.jammed(_unit(state,"K"),state["units"]),"three tiles, drones only")
	_check(not Session.attack(state,"D","T")["valid"] and Hints.for_unit(state,"D")["attacks"].is_empty(),"no attack, and none offered")
	_check(not Hints.for_unit(state,"D")["moves"].is_empty(),"it may leave")
	_check(Hints.unit_summary(state,"D",0).contains("INTERFERIDO"),"and says why")
	var far: Dictionary = state.duplicate(true)
	_unit(far,"J")["pos"] = Vector2i(8,4)
	_check(Session.attack(far,"D","T")["valid"],"four tiles away it works")
	var dead: Dictionary = state.duplicate(true)
	_unit(dead,"J")["hp"] = 0
	_check(Session.attack(dead,"D","T")["valid"],"a destroyed jammer is silent")
	var own: Dictionary = state.duplicate(true)
	_unit(own,"J")["faction"] = 0
	_check(Session.attack(own,"D","T")["valid"],"one's own does not disturb")
	# The owner knows its link is gone even without seeing the jammer.
	var fog: Dictionary = _state([["D","fpv",Vector2i(4,4),0],["T","tank",Vector2i(5,4),1],["J","ew",Vector2i(4,7),1]],true,false)
	fog["terrain"][5][4] = "mountain"
	fog["terrain"][6][4] = "mountain"
	fog = Visibility.update_exploration(fog)
	var seen: Dictionary = Visibility.observed_state(fog,0)
	_check(_unit(seen,"J").is_empty() and _unit(seen,"D").get("jammed",false) and not Session.attack(fog,"D","T")["valid"],"marked for its owner")
	_check(not _unit(fog,"D").has("jammed") and not Codec.encode(fog).is_empty(),"the battle itself stays clean")
	# The computer does not insist: its turn ends.
	var turn: Dictionary = fog
	var steps := 0
	while steps < 30:
		var order: Dictionary = AI.step(turn)
		if not order.get("valid",false):
			break
		steps += 1
		_check(order.get("action") != "attack" or order.get("attacker_id") != "D" or not Electronic.jammed(_unit(turn,"D"),turn["units"]),"no jammed shot")
		turn = order["state"]
	_check(steps < 30,"the computer finishes its turn")

func _submarine() -> void:
	var state: Dictionary = _state([["P","missile_boat",Vector2i(2,2),0],["S","submarine",Vector2i(5,2),1],["L","line",Vector2i(9,7),1]],true,true)
	var sight: Dictionary = Visibility.visible_cells(state,0)
	_check(sight.has(Vector2i(5,2)) and not Visibility.is_unit_visible(state,0,"S"),"in sight and unseen")
	_check(_unit(Visibility.observed_state(state,0),"S").is_empty() and not state["contacts"]["0"].has("S"),"nobody is told")
	_check(not Session.attack(state,"P","S")["valid"] and Hints.for_unit(state,"P")["attacks"].is_empty() and Hints.for_unit(state,"P")["moves"].has(Vector2i(5,2)),"no target; its tile looks free")
	_check(Orders3D.legal_intent(state,"P",Vector2i(5,2)).get("kind") == "move","the map offers it like any other")
	_check(Minimap.safe_snapshot(state,0)["units"].size() == 1,"not on the minimap")
	_check(Report.operational_snapshot(state,0)["contacts"] == 0,"not in the report")
	var bump: Dictionary = Session.move(state,"P",Vector2i(5,2))
	_check(bump["valid"] and bump.get("interrupted",false) and _unit(bump["state"],"P")["pos"] == Vector2i(4,2),"running into it stops the ship")
	_check(Visibility.is_unit_visible(bump["state"],0,"S") and Session.attack(bump["state"],"P","S")["valid"],"next to it, found")
	for entry in Visibility.SONAR:
		var hunter: Dictionary = _state([["P",entry,Vector2i(1,2),0],["S","submarine",Vector2i(1+Visibility.SONAR[entry],2),1]],true,true)
		var beyond: Dictionary = _state([["P",entry,Vector2i(1,2),0],["S","submarine",Vector2i(2+Visibility.SONAR[entry],2),1]],true,true)
		_check(Visibility.is_unit_visible(hunter,0,"S") == Visibility.visible_cells(hunter,0).has(_unit(hunter,"S")["pos"]) and not Visibility.is_unit_visible(beyond,0,"S"),"sonar of "+entry)
	var frigate: Dictionary = _state([["P","frigate",Vector2i(1,2),0],["S","submarine",Vector2i(4,2),1]],true,true)
	_check(Session.attack(frigate,"P","S")["valid"],"a frigate hunts it")
	var clear: Dictionary = _state([["P","missile_boat",Vector2i(2,2),0],["S","submarine",Vector2i(5,2),1]],false,true)
	_check(Visibility.is_unit_visible(clear,0,"S"),"without fog everything is seen")
	_check(not Codec.encode(state).is_empty() and Codec.decode(Codec.encode(state)) == state,"saved")
	# On another phone it does not exist either, nor does its shot name it.
	var theirs: Dictionary = View.guest_state(View.swapped(state))
	_check(_unit(theirs,"S").is_empty() and not _unit(theirs,"P").is_empty(),"nor on the other phone")
	var strike: Dictionary = _state([["P","missile_boat",Vector2i(2,2),1],["S","submarine",Vector2i(4,2),0]],true,true)
	var shot: Dictionary = Session.attack(strike,"S","P")
	_check(shot["valid"] and View.facts(strike,{"kind":"attack","unit":"S","target":"P"},shot)["attacker_id"] == "?","an unknown attacker")
	# The scene draws what the player knows.
	var scene: Node3D = Terrain3D.build(state,"",0)
	var other: Node3D = Terrain3D.build(state,"",1)
	_check(scene.get_node_or_null("Unidad3D_S") == null and scene.get_node_or_null("Unidad3D_P") != null and other.get_node_or_null("Unidad3D_S") != null,"not in the 3D map")
	scene.free()
	other.free()

# Nobody sells something that does not exist.
func _honest() -> void:
	for role in Arsenal.ORDER:
		var text: String = Arsenal.profile(role)["note"]+str(Doctrine.PROFILES[role])
		for word in ["pendiente","implementad","futur"]:
			_check(not text.to_lower().contains(word),"%s: %s" % [role,word])

func _run() -> void:
	_jammer()
	_submarine()
	_honest()
	print("PASS specialist units: %d checks" % checks if failures == 0 and checks > 100 else "FAIL specialist units: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)