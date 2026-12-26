extends "res://tests/test_campaign_levels.gd"

# The story shows what its orders did: who went where, who fired at whom and
# what it cost. What is told is exactly what the rules did, as far as the
# player can see it, and none of it is part of a mission.
const Tape = preload("res://scripts/core/ActionTape.gd")
const Show = preload("res://scripts/ui/CampaignActionShow.gd")
const Timeline = preload("res://scripts/ui/ActionTimeline.gd")
const Flash = preload("res://scripts/ui/CommanderFlash.gd")
const Native = preload("res://scripts/ui/CampaignNativeBoard3D.gd")
const Move = preload("res://scripts/core/MoveActions.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Timing = preload("res://scripts/ui/HitTiming.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const WHEELS := ["Rueda","Tensor","Pinion","Cardan","Buje"]
var told := {"move":0,"shot":0,"strike":0,"mend":0}
var show := Show.new()
var longest := [0.0,""]
var exchanges := [0,0,0]
var board: Native

func _initialize() -> void:
	_story.call_deferred()

func _story() -> void:
	_every_order()
	_first_orders()
	print("CONTADO ",told," la mas larga ",longest)
	await _every_role()
	await _in_a_hurry()
	print("PASS story motion: %d checks" % checks if failures == 0 else "FAIL story motion: %d of %d" % [failures,checks])
	quit(0 if failures == 0 else 1)

# Every known route, order by order, at the usual level and at the highest.
func _every_order() -> void:
	var records := {}
	var paths: Dictionary = _routes()
	paths[20] = Strait.ATTACK
	paths[27] = Lost.WINNING
	for number in range(7,51):
		var rules: Variant = load("res://scripts/core/CampaignHarborMission.gd") if number == 7 else _rules(number)
		var chapter := "C%02d" % number
		var opening: Dictionary = _open(rules,number,records)
		for level in ["","estratega"]:
			var path: Array = Ways.ROUTES[number] if level != "" else REINFORCED.get(number,Routes.ROUTES[number] if number >= 30 else paths.get(number,[]))
			var state: Dictionary = Level.open(opening,level,chapter)
			var by: Vector2i = Maps.origin(state)
			var helped := false
			for order in path:
				if state["status"] != "active":
					break
				if not helped and Power.quote(number,state)["ready"]:
					helped = true
					var help: Dictionary = _told("%s %s poder" % [chapter,level],state,func(s): return Power.activate(number,s))
					_check(help["valid"],chapter+" the leader helps")
				var result: Dictionary = _told("%s %s %s" % [chapter,level,order],state,func(s): return rules.act(s,_shift(order,by)))
				if not result["valid"]:
					break
				state = result["state"]
			if level == "" and number >= 14:
				var record: Dictionary = rules.narrative_record(state)
				if not record.is_empty():
					records[number] = record

# The board against the same field just opened.
func _same(what: String, field: Dictionary) -> void:
	_check(not board.showing() and board._leaving.is_empty(),what+" it is all told")
	_check(_drawn() == _standing(field),"%s only the living are there: %s and not %s" % [what,_drawn(),_standing(field)])
	var shown := {}
	for id in _drawn():
		shown[id] = _pose(_model(id))
	var plain: Dictionary = _fresh(field)
	for id in shown:
		var worst := [0.0,""]
		for path in shown[id]:
			if not plain[id].has(path):
				_check(false,"%s %s has something more: %s" % [what,id,path])
				continue
			var a: Transform3D = shown[id][path]
			var b: Transform3D = plain[id][path]
			var gap: float = a.origin.distance_to(b.origin)
			if not WHEELS.any(func(part): return part in path): # They stop wherever they stop.
				gap += (a.basis.x-b.basis.x).length()+(a.basis.y-b.basis.y).length()+(a.basis.z-b.basis.z).length()
			if gap > worst[0]:
				worst = [gap,path]
		for path in plain[id]:
			_check(shown[id].has(path),"%s %s misses something: %s" % [what,id,path])
		_check(worst[0] < 0.01,"%s %s stands as if it had always been there: %s" % [what,id,worst])

func _first_orders() -> void:
	var missions := {2:Recon,3:Rescue,4:Convoy,5:Evac,6:Supply}
	var posts := {"C05_N":Evac.POSTS["north"],"C05_S":Evac.POSTS["south"]}
	for number in missions:
		var rules: Variant = missions[number]
		var state: Dictionary = rules.start()
		for step in EARLY[number]:
			var given: Array = []
			for value in step.slice(1):
				if value is Vector2i:
					value = (posts[step[1]] if value == Vector2i.ZERO else value)+Maps.ORIGIN
				given.append(value)
			var result: Dictionary = _told("C%02d %s" % [number,step],state,func(s): return rules.callv(step[0],[s]+given))
			_check(result["valid"],"C%02d accepts %s" % [number,step])
			if not result["valid"]:
				break
			state = result["state"]

# Gives an order with the tape running and without it: the answer is the same,
# and the steps add up to what changed.
func _told(what: String, state: Dictionary, order: Callable) -> Dictionary:
	var plain: Dictionary = order.call(state)
	Tape.begin()
	var result: Dictionary = order.call(state)
	var steps: Array = Tape.end()
	_check(result == plain,what+" is the same with the tape on")
	if result["valid"]:
		_account(what,state["field"],result["state"]["field"],steps)
	else:
		_check(steps.is_empty(),what+" is refused and tells nothing")
	return result

func _account(what: String, before: Dictionary, after: Dictionary, steps: Array) -> void:
	var at := {}
	var life := {}
	var aboard := {}
	for unit in before["units"]:
		at[unit["id"]] = unit["pos"]
		life[unit["id"]] = int(unit["hp"])
	for step in steps:
		told[step["kind"]] += 1
		if step["kind"] == "move":
			var path: Array = step["path"]
			var id: String = step["id"]
			var joined := path.size() > 1
			for i in range(1,path.size()):
				joined = joined and absi(path[i].x-path[i-1].x)+absi(path[i].y-path[i-1].y) == 1
			_check(joined,"%s the way of %s goes from tile to tile: %s" % [what,id,path])
			_check(step.get("lands",false) or at.get(id) == path.front(),"%s %s sets off from where it was" % [what,id])
			at[id] = path.back()
			if step.get("boards",false):
				aboard[id] = true
			continue
		var target: String = step["target"]
		_check(at.get(target) == step["at"] and life[target] > 0,"%s %s is there to be hit or mended" % [what,target])
		if step["kind"] == "mend":
			life[target] += step["amount"]
			continue
		life[target] -= step["damage"]
		_check(step["destroyed"] == (life[target] <= 0),"%s %s falls when its life ends" % [what,target])
		if step["kind"] == "shot":
			var source: String = step["source"]
			_check(at.get(source) == step["from"] and life[source] > 0,"%s %s fires from where it is" % [what,source])
			life[source] = 0 if step["consumed"] else life[source]-step["counter"]
			_check(step["counter_destroyed"] == (life[source] <= 0 and not step["consumed"]),"%s %s falls to the answer" % [what,source])
	for unit in after["units"]:
		var id: String = unit["id"]
		if not life.has(id):
			# A unit just made is there; the rest come out of a transport.
			_check("fabricate" in what or at.get(id) == unit["pos"],"%s %s arrives from somewhere" % [what,id])
			continue
		# The cutter of chapter 7 surrenders: that is no wound.
		_check(life[id] == int(unit["hp"]) or (what.begins_with("C07") and "intercept" in what),"%s %s lost what is told: %d and not %d" % [what,id,life[id],unit["hp"]])
		_check(unit["hp"] <= 0 or at[id] == unit["pos"],"%s %s is where it was seen to go: %s and not %s" % [what,id,at[id],unit["pos"]])
		life.erase(id)
	for id in life:
		_check(aboard.has(id) or life[id] <= 0,"%s %s is not lost without a word" % [what,id])
	_shown(what,before,after,steps)
	_guarded(what,before,after,steps)

# Without fog the map shows every step, and in its order: nobody fires while
# somebody is still on the way there, and everybody ends where the field says.
func _shown(what: String, before: Dictionary, after: Dictionary, steps: Array) -> void:
	show.tell(before,{},after,{},steps)
	var old := {}
	for unit in before["units"]:
		old[unit["id"]] = unit["pos"]
	var ways := {}
	for cue in show.motion_effects:
		_check(not ways.has(cue["id"]),"%s %s walks only once" % [what,cue["id"]])
		ways[cue["id"]] = cue
	for unit in after["units"]:
		var id: String = unit["id"]
		if unit["hp"] > 0 and old.has(id) and old[id] != unit["pos"]:
			_check(ways.has(id) and ways[id]["from"] == old[id] and ways[id]["to"] == unit["pos"],"%s %s is seen going there" % [what,id])
	var shots: Array = show.combat_effects.duplicate()
	var mends: Array = show.mend_effects.duplicate()
	var arrived := 0.0
	var last := 0.0
	var over := 0.0
	for step in steps:
		if step["kind"] == "move":
			if ways.has(step["id"]):
				var cue: Dictionary = ways[step["id"]]
				arrived = maxf(arrived,cue["duration"]-cue["elapsed"])
				over = maxf(over,arrived)
			continue
		var cues: Array = mends if step["kind"] == "mend" else shots
		if cues.is_empty():
			_check(false,"%s every step is shown: %s" % [what,step])
			return
		var effect: Dictionary = cues.pop_front()
		over = maxf(over,Show.COMBAT_EFFECT_SECONDS-effect["elapsed"])
		if step["kind"] == "mend":
			_check(effect["id"] == step["target"] and effect["amount"] == step["amount"] and effect["elapsed"] == -Flash.BRIEF,"%s the repair is told after the card" % what)
			continue
		_check(effect["target_id"] == step["target"] and effect["target"] == step["at"] and effect["damage"] == step["damage"]
			and effect["destroyed"] == step["destroyed"] and effect["actor_id"] == step.get("source","")
			and effect["counter_damage"] == step.get("counter",0),"%s the shot is told as it was" % what)
		if not effect.get("power","").is_empty():
			_check(effect["elapsed"] <= -Flash.BRIEF and effect["elapsed"] >= -Flash.BRIEF-0.8,"%s the power strikes after the card" % what)
			continue
		_check(-effect["elapsed"] >= arrived-0.001 and -effect["elapsed"] >= last-0.001,"%s nobody fires before its time" % what)
		_check((effect.get("note","") == Show.STRANDED) == (step["kind"] == "strike"),"%s says who ran out of fuel" % what)
		last = -effect["elapsed"]+Timeline.AFTER_SHOT
	_check(shots.is_empty() and mends.is_empty(),"%s shows nothing else" % what)
	if over > longest[0]:
		longest = [over,what]

# What the units of the player would watch if there were fog on every map.
func _watching(field: Dictionary) -> Dictionary:
	var open := {}
	for unit in field["units"]:
		if unit["faction"] == 0 and unit["hp"] > 0:
			for y in range(-3,4):
				for x in range(absi(y)-3,4-absi(y)):
					open[unit["pos"]+Vector2i(x,y)] = true
	return {"visible":open,"explored":open}

# Under fog nothing is told of a rival beyond what was being watched.
func _guarded(what: String, before: Dictionary, after: Dictionary, steps: Array) -> void:
	var was: Dictionary = _watching(before)
	var now: Dictionary = _watching(after)
	var units := {}
	var old := {}
	for unit in after["units"]+before["units"]:
		units[unit["id"]] = unit
	for unit in before["units"]:
		old[unit["id"]] = unit["pos"]
	show.tell(before,was,after,now,steps)
	for cue in show.motion_effects:
		_check(units[cue["id"]]["faction"] == cue["side"],what+" the side of who walks")
		if cue["side"] == 0:
			continue
		for cell in cue["path"]:
			_check(was["visible"].has(cell) and now["visible"].has(cell),"%s %s is only followed where it is watched: %s" % [what,cue["id"],cell])
		_check(not cue["enters"] or not was["visible"].has(old.get(cue["id"],Vector2i(-9,-9))),"%s %s comes out of the fog" % [what,cue["id"]])
	for effect in show.combat_effects:
		var target: Dictionary = units[effect["target_id"]]
		_check(target["faction"] == 0 or now["visible"].has(effect["target"]) or was["visible"].has(old.get(target["id"],Vector2i(-9,-9))),"%s nobody is hit out of sight: %s" % [what,target["id"]])
		var source: String = effect["actor_id"]
		if source.is_empty():
			_check(effect["origin"] == Show.NOWHERE and effect["attacker_role"] == "" and effect["counter_damage"] == 0 and not effect["counter_destroyed"] and not effect["consumed"],what+" says nothing of who fired")
		elif units[source]["faction"] != 0:
			_check(now["visible"].has(effect["origin"]) or (old.get(source) == effect["origin"] and was["visible"].has(effect["origin"])),"%s %s is seen firing" % [what,source])
	var own: Callable = func(step): return step["kind"] == "shot" and units[step["target"]]["faction"] == 0
	_check(show.combat_effects.filter(func(effect): return units[effect["target_id"]]["faction"] == 0).size() >= steps.filter(own).size(),what+" the player always knows who is hit")
	show.clear()

# --- the board --------------------------------------------------------------
func _ground(naval: bool) -> Array:
	var map := []
	for y in range(8):
		var row := []
		row.resize(10)
		row.fill("water" if naval else "plain")
		map.append(row)
	return map

func _put(field: Dictionary, steps: Variant = null) -> void:
	if steps != null:
		board.tell(steps)
	board.sync_board(field,"",Vector2i(-1,-1),{},{},{},true,0,{},false)

# The clock of the board, by hand.
func _let(seconds: float) -> void:
	for i in range(ceili(seconds/0.05)):
		board._present(0.05)

func _model(id: String) -> Node3D:
	return board.scene.get_node_or_null("Unidad3D_"+id) as Node3D

func _drawn() -> Array:
	var ids := []
	for child in board.scene.get_children():
		if str(child.name).begins_with("Unidad3D_"):
			ids.append(str(child.name).substr(9))
	ids.sort()
	return ids

func _standing(field: Dictionary) -> Array:
	var ids: Array = field["units"].filter(func(unit): return unit["hp"] > 0).map(func(unit): return unit["id"])
	ids.sort()
	return ids

# Where every part of a unit that can be seen is.
static func _pose(node: Node, path: String = ".") -> Dictionary:
	var poses := {}
	if node is Node3D:
		if not node.visible or (node is MultiMeshInstance3D and (node.multimesh == null or node.multimesh.visible_instance_count == 0)):
			return poses
		poses[path] = node.transform
	for child in node.get_children():
		# Whoever has no name of its own is known by its place.
		poses.merge(_pose(child,path+"/"+(str(child.get_index()) if str(child.name).begins_with("@") else str(child.name))))
	return poses

# How the same field looks to somebody who has just opened it, with everybody
# facing where the board left them.
func _fresh(field: Dictionary) -> Dictionary:
	var headings: Dictionary = board.motion._headings.duplicate(true)
	board.forget()
	board.motion._headings = headings
	board._saved_field.clear()
	_put(field)
	var poses := {}
	for id in _drawn():
		poses[id] = _pose(_model(id))
	return poses

func _order(field: Dictionary, order: Callable) -> Array:
	Tape.begin()
	var done: bool = order.call(field)
	var steps: Array = Tape.end()
	return steps if done else []

static func _walk(field: Dictionary, id: String, to: Vector2i, side: int) -> bool:
	var result: Dictionary = Move.move(field["units"],id,to,side,field["terrain"])
	if result["valid"]:
		field["units"] = result["units"]
	return result["valid"]

# Every unit of the game walks, fires, is hit and answers on this board, and
# ends exactly as if it had always been there.
func _every_role() -> void:
	root.size = Vector2i(1280,720)
	board = Native.new()
	root.add_child(board)
	board.size = Vector2(1280,720)
	await process_frame
	board.set_process(false)
	for role in Roles.PROFILES.keys()+Roles.Arsenal.PROFILES.keys():
		var field: Dictionary = _duel(role,3)
		_open_board(field)
		_check(not board.showing() and _drawn() == ["a","x"],role+" is just there")
		var rest: Vector3 = _model("a").position
		var steps: Array = _order(field,func(f): return _walk(f,"a",Vector2i(4,4),0) or _walk(f,"a",Vector2i(3,4),0))
		_check(steps.size() == 1,role+" walks")
		_put(field,steps)
		_check(board.showing() and _model("a").position.distance_to(rest) < 0.02,"%s sets off from its tile: %s and not %s" % [role,_model("a").position,rest])
		_let(3.0)
		_same(role+" after walking",field)
		for side in [0,1,2]: # It fires, it is hit, and it falls.
			await _exchange(role,side)

# The player goes on, starts again or loads before everything has been told.
func _in_a_hurry() -> void:
	var start := {"units":[Roles.make_unit("a",0,Vector2i(1,2),"tank"),Roles.make_unit("b",0,Vector2i(1,5),"line"),
		Roles.make_unit("x",1,Vector2i(5,2),"tank"),Roles.make_unit("y",1,Vector2i(8,5),"line")],"terrain":_ground(false),"faction":0}
	var field: Dictionary = start.duplicate(true)
	_open_board(field)
	await process_frame
	_put(field,_order(field,func(f): return _walk(f,"a",Vector2i(3,2),0)))
	_let(0.1)
	_put(field)
	_check(board.showing() and board.actions.motion_effects.size() == 1,"to look at another unit stops nothing")
	_put(field,_order(field,func(f): return _walk(f,"b",Vector2i(2,5),0)))
	_check(board.actions.motion_effects.map(func(cue): return cue["id"]) == ["b"],"with the next order the last walk is over")
	_let(0.05)
	var there: Vector3 = _model("a").position
	_let(3.0)
	_check(_model("a").position.distance_to(there) < 0.001,"who was on the way is there already")
	_same("two orders in a row",field)
	# A shot that has left lands, whatever is ordered meanwhile.
	field = start.duplicate(true)
	field["units"][0]["pos"] = Vector2i(4,2)
	field["units"][2]["hp"] = 1
	_open_board(field)
	await process_frame
	var steps: Array = _order(field,func(f): return Ground.fire(f,"a","x",0))
	_check(steps.size() == 1 and steps[0]["destroyed"],"the tank falls")
	_put(field,steps)
	_let(0.1)
	_check(_drawn() == ["a","b","x","y"] and board.unit_status._units.size() == 4,"it is there until it is hit")
	_put(field,_order(field,func(f): return _walk(f,"b",Vector2i(2,5),0)))
	_check(_drawn() == ["a","b","y"] and board.feedback.get_node_or_null("Restos_x") != null,"it falls over the next picture")
	_let(0.5)
	_check(board.feedback.numbers_now().size() == 1 and board.feedback.numbers_now()[0]["destroyed"],"and what happened to it is read")
	_let(4.0)
	_same("a shot and another order",field)
	# One that still waits is not waited for.
	field = start.duplicate(true)
	field["units"] = Turns.begin_turn(field["units"],1)
	field["units"][1]["hp"] = 1
	_open_board(field)
	await process_frame
	steps = _order(field,func(f): return _walk(f,"y",Vector2i(7,5),1) and _walk(f,"x",Vector2i(2,5),1) and Ground.fire(f,"x","b",1))
	if steps.is_empty(): # The tank does not get that far.
		field = start.duplicate(true)
		field["units"][2]["pos"] = Vector2i(4,5)
		field["units"] = Turns.begin_turn(field["units"],1)
		field["units"][1]["hp"] = 1
		_open_board(field)
		steps = _order(field,func(f): return _walk(f,"y",Vector2i(7,5),1) and _walk(f,"x",Vector2i(2,5),1) and Ground.fire(f,"x","b",1))
	_check(steps.size() == 3 and steps[2]["destroyed"],"a round of the rival: %s" % [steps])
	_put(field,steps)
	_let(0.1)
	_check("b" in _drawn(),"nobody has fired yet")
	field["units"] = Turns.begin_turn(field["units"],0)
	_put(field,_order(field,func(f): return _walk(f,"a",Vector2i(2,2),0)))
	_check(_drawn() == ["a","x","y"] and board.feedback.get_node_or_null("Restos_b") == null and board.actions.combat_effects.is_empty(),"what was not seen is not waited for")
	_let(3.0)
	_same("a round and another order",field)
	# Started again, or loaded: it is just there.
	field = start.duplicate(true)
	field["units"][0]["pos"] = Vector2i(4,2)
	_open_board(field)
	await process_frame
	_put(field,_order(field,func(f): return Ground.fire(f,"a","x",0)))
	_let(0.2)
	_put(start)
	_check(not board.showing() and not board.feedback.busy() and board._leaving.is_empty() and _drawn() == ["a","b","x","y"],"nothing of the last battle is seen in the next")
	_same("started again",start)
	_put(field)
	_check(not board.showing() and not board.feedback.busy(),"a mission that is loaded tells nothing")
	# To save battery everything is told as well.
	board.apply_graphics(true)
	field = start.duplicate(true)
	_put(field)
	_put(field,_order(field,func(f): return _walk(f,"a",Vector2i(4,2),0) and Ground.fire(f,"a","x",0)))
	_check(board.showing() and board.actions.battery_saver,"saving battery it is told too")
	_let(6.0)
	_same("saving battery",field)
	board.apply_graphics(false)
	board.hide_board()
	_check(not board.showing(),"without a map there is nothing to tell")

func _duel(role: String, far: int) -> Dictionary:
	var unit: Dictionary = Roles.make_unit("a",0,Vector2i(5-far,4),role)
	var domain: String = Domains.domain(unit)
	var foe: String = "attack_heli" if role in ["sam","mobile_aa"] else {Domains.NAVAL:"destroyer",Domains.AIR:"mobile_aa"}.get(domain,"tank")
	return {"units":[unit,Roles.make_unit("x",1,Vector2i(5,4),foe)],"terrain":_ground(domain == Domains.NAVAL),"faction":0}

# As when a mission is opened: nothing has happened yet.
func _open_board(field: Dictionary) -> void:
	board.forget()
	board._saved_field.clear()
	_put(field)

func _exchange(role: String, side: int) -> void:
	var what: String = role+[" after firing"," after being hit"," after falling"][side]
	var steps: Array = []
	var field: Dictionary
	for far in range(1,5):
		field = _duel(role,far)
		if side > 0:
			field["units"] = Turns.begin_turn(field["units"],1)
		if side == 2:
			field["units"][0]["hp"] = 1
		_open_board(field)
		await process_frame
		steps = _order(field,func(f): return Ground.fire(f,"a","x",0) if side == 0 else Ground.fire(f,"x","a",1))
		if not steps.is_empty():
			break
	if steps.is_empty():
		_check(side == 0 and Roles.make_unit("a",0,Vector2i.ZERO,role)["attack"] <= 1,"%s nobody could" % what)
		return
	exchanges[side] += 1
	var shot: Dictionary = steps[0]
	_put(field,steps)
	# A drone that is spent flies on by itself.
	_check(_drawn() == (["x"] if shot["consumed"] else ["a","x"]) and (board.feedback.get_node_or_null("Restos_a") != null) == shot["consumed"],what+" both are there when it is fired")
	var impact: float = Timing.impact_at(Ground.unit(field,shot["source"])["role"] if not Ground.unit(field,shot["source"]).is_empty() else role)
	_let(impact-0.08)
	_check(board.feedback.numbers_now().is_empty(),what+" nothing is read before it lands")
	_let(0.15)
	var numbers: Array = board.feedback.numbers_now()
	_check(numbers.size() == 1 and numbers[0]["damage"] == shot["damage"] and numbers[0]["destroyed"] == shot["destroyed"],"%s what it cost is read when it lands: %s" % [what,numbers])
	_let(4.5)
	_same(what,field)
	_check(not board.feedback.busy() and board.feedback.get_children().filter(func(child): return not child.is_queued_for_deletion()).size() == 1,what+" nothing is left of it")
