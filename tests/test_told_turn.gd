extends SceneTree

# The turn of the computer is resolved at once and then seen on the map: who
# walks, who fires, who falls, who arrives and who leaves, each at its moment.
# What is told is what happened; nothing is told that this player does not see;
# and nobody has to wait for it: a touch is enough to go on.
const Board = preload("res://scripts/ui/TouchBoard.gd")
const View = preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Flash = preload("res://scripts/ui/CommanderFlash.gd")
const NOWHERE := Vector2i(-1,-1)
var checks := 0
var failures := 0

# A rival that does what it is told to.
class Rival extends "res://scripts/core/AIThinking.gd":
	var wanted: Array = []
	var now: Dictionary = {}
	func turn_ready() -> bool: return true
	func ready() -> bool: return true
	func finished() -> bool: return true
	func wait() -> void: pass
	func drop() -> void: pass
	func order() -> Dictionary:
		if wanted.is_empty():
			return {"valid":false}
		var result: Dictionary = wanted.pop_front().call(now)
		if not result.get("valid",false):
			push_error("RIVAL: %s" % [result.get("reason",result.keys())])
			return {"valid":false}
		now = result["state"]
		return result
	func close() -> Dictionary: return Session.end_turn(now)

func _initialize() -> void:
	_go.call_deferred()

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("TOLD TURN: "+what)

func _go() -> void:
	load("res://scripts/ui/BattleViewMode.gd").play_as_player()
	root.size = Vector2i(1280,720)
	await _same_battle()
	await _walks()
	await _falls()
	await _transport()
	await _fog()
	await _goes_on()
	await _captures()
	await _last_look()
	print("PASS told turn: %d checks" % checks if failures == 0 else "FAIL told turn: %d of %d" % [failures,checks])
	quit(0 if failures == 0 else 1)

# --- what is told is what happened ---------------------------------------------
func _match(format: String, fog: bool, quick: bool, background: bool) -> Control:
	var board: Control = Board.new()
	board.autosave_enabled = false
	board.size = Vector2(1280,720)
	root.add_child(board)
	board.quick_show = quick
	board.ai_background = background
	if quick:
		var seat := Control.new() # Somebody is looking at the map.
		board.add_child(seat)
		board.set_sfx_3d_owner(seat)
	if format.is_empty():
		board.new_game(0,true,fog,false,true,true,true,0,0,Vector2i(16,12))
	else:
		var land: Array = board.Scenarios.selected_terrain(0,Vector2i(24,18),0,"temperate")
		var opening: Dictionary = board.Conquest.deploy_format(format,land)
		Session.Progression.enable(opening["economy"])
		var fresh: Dictionary = Session.start(opening["units"],land,0,fog,false,true,true,true)
		Session.adopt_economy(fresh,opening["economy"])
		_check(board._adopt_battle(fresh,false,false),"adopt "+format)
	return board

func _cues(board: Control) -> Array:
	var out: Array = []
	for list in [board.motion_effects,board.combat_effects,board.mend_effects]:
		for cue in list:
			if cue.get("told",false):
				out.append(cue)
	# Everybody in their order: a walk ends where the next shot begins.
	var place := {}
	for i in out.size():
		place[i] = out[i]
	var order: Array = range(out.size())
	order.sort_custom(func(a,b): return a < b if is_equal_approx(place[a]["elapsed"],place[b]["elapsed"]) else place[a]["elapsed"] > place[b]["elapsed"])
	return order.map(func(i): return place[i])

func _adds_up(board: Control, name: String, old: Array) -> int:
	var before: Dictionary = board._told_from
	var after: Dictionary = board.state
	var fog: bool = Vision.enabled(before)
	var watched: Dictionary = Vision.visible_cells(before,0) if fog else {}
	if fog:
		watched.merge(Vision.visible_cells(after,0))
	var at := {}
	var hp := {}
	for unit in before["units"]:
		at[unit["id"]] = unit["pos"]
		hp[unit["id"]] = unit["hp"]
	var bad := 0
	# With several rivals, the end of the turn before may still be on screen.
	var cues: Array = _cues(board).filter(func(cue): return not old.any(func(one): return is_same(one,cue)))
	for cue in cues:
		if cue.has("path"):
			bad += int(cue["path"].size() < 2 or cue["path"][0] != cue["from"] or cue["path"][-1] != cue["to"])
			if fog:
				bad += int(cue["side"] != 0 and not cue["path"].all(func(tile): return watched.has(tile)))
			else:
				bad += int(at.has(cue["id"]) and at[cue["id"]] != cue["from"])
				bad += int(cue.get("enters",false) == at.has(cue["id"]))
			at[cue["id"]] = cue["to"]
		elif cue.has("target"):
			if fog:
				bad += int(not watched.has(cue["target"]) or (cue["origin"] != NOWHERE and not watched.has(cue["origin"])))
				continue
			bad += int(at[cue["target_id"]] != cue["target"] or (cue["origin"] != NOWHERE and at[cue["actor_id"]] != cue["origin"]))
			hp[cue["target_id"]] -= cue["damage"]
			bad += int(cue["destroyed"] != (hp[cue["target_id"]] <= 0))
			if cue["origin"] != NOWHERE:
				hp[cue["actor_id"]] -= cue["counter_damage"]
		elif hp.has(cue["id"]):
			hp[cue["id"]] += cue["amount"]
	if not fog:
		for unit in after["units"]:
			if unit["hp"] > 0:
				bad += int(at.get(unit["id"],NOWHERE) != unit["pos"])
				bad += int(hp.has(unit["id"]) and hp[unit["id"]] != unit["hp"])
	_check(bad == 0,"%s: what is told is what happened (%d do not fit)" % [name,bad])
	return cues.size()

func _same_battle() -> void:
	for spec in [["",false,false],["",true,true],["",false,true],["2v2",false,true],["2v2",true,true],["ffa",false,true]]:
		var name := "%s fog %s thread %s" % spec
		var plain := _match(spec[0],spec[1],false,false)
		var told := _match(spec[0],spec[1],true,spec[2])
		var seen := 0
		var longest := 0.0
		for turn in range(6):
			if plain.state["winner"] != -1:
				break
			plain.finish_turn()
			var known: int = told.told_turns
			told.finish_turn()
			_check(plain.told_turns == 0 and plain.motion_effects.all(func(cue): return not cue.has("told")),"without the option nothing is told")
			var frames := 0
			var old: Array = []
			while (told._ai_running or told.telling() or known != told.told_turns) and frames < 60000:
				if known != told.told_turns:
					_check(told.told_turns == known+1,"one turn at a time "+name)
					known = told.told_turns
					seen += _adds_up(told,name,old)
					longest = maxf(longest,told._told_left)
					if spec[2]:
						_check(told._told_left < Board.TOLD_SECONDS+told._cards.size()*Flash.BRIEF+1.4,"it does not take long: %.1f" % told._told_left)
						if turn % 2 == 1:
							told._skip_waiting()
				old = _cues(told)
				await process_frame
				frames += 1
			_check(Codec.encode(plain.state) == Codec.encode(told.state),"the same battle, turn %d %s" % [turn,name])
			_check(plain.last_enemy_turn_report == told.last_enemy_turn_report,"the same report "+name)
		_check(seen > 5,"%s: something is seen (%d)" % [name,seen])
		print("CUENTA ",name,": ",seen," momentos, el turno más largo ",snappedf(longest,0.1)," s")
		plain.free()
		told.free()
		await process_frame

# --- seen on the map -----------------------------------------------------------
func _stage(units: Array, rows: Array = [], fog: bool = false, sites: bool = true) -> Array:
	var map := []
	for y in range(8):
		var row := []
		for x in range(10):
			row.append({".":"plain","f":"forest","=":"road","^":"mountain","~":"water"}[rows[y][x] if y < rows.size() else "."])
		map.append(row)
	var board: Control = Board.new()
	board.autosave_enabled = false
	root.add_child(board)
	board.ai_enabled = true
	board.quick_show = true
	board.state = Session.start(units,map,1,fog,false,sites,true,false,"clear",false,sites)
	_check(not board.state.is_empty() and board.state["units"].size() == units.size(),"the battle begins")
	if sites:
		board.state["economy"]["turn"] = 5
	board.state.erase("opening")
	if fog:
		board.state = Vision.update_exploration(board.state)
	var view: Control = View.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_check(view.open_from_board(board),"and is drawn")
	await process_frame
	return [board,view]

func _walk(id: String, to: Vector2i) -> Callable:
	return func(state: Dictionary) -> Dictionary:
		var result: Dictionary = Session.move(state,id,to)
		result.merge({"action":"move","unit_id":id},true)
		return result

func _fire(id: String, foe: String) -> Callable:
	return func(state: Dictionary) -> Dictionary:
		var result: Dictionary = Session.attack(state,id,foe)
		result.merge({"action":"attack","attacker_id":id,"defender_id":foe},true)
		return result

func _board_it(id: String, carrier: String) -> Callable:
	return func(state: Dictionary) -> Dictionary:
		var result: Dictionary = Session.embark(state,id,carrier)
		result.merge({"action":"embark","unit_id":id,"carrier_id":carrier},true)
		return result

func _land(carrier: String, id: String, to: Vector2i) -> Callable:
	return func(state: Dictionary) -> Dictionary:
		var result: Dictionary = Session.unload(state,carrier,id,to)
		result.merge({"action":"unload","unit_id":carrier,"passenger_id":id,"destination":to},true)
		return result

func _tell(board: Control, orders: Array) -> Dictionary:
	var before: Dictionary = board.state
	var rival := Rival.new()
	rival.wanted = orders
	rival.now = before
	board._thinking = rival
	board._ai_running = true
	board._ai_actions_left = 99
	board._ai_counts = {"move":0,"attack":0,"produce":0,"resupply":0,"deploy_camp":0,"attack_camp":0}
	board._resolve_unseen_turn()
	_check(rival.wanted.is_empty() and not board._ai_running and board.state["faction"] == 0,"the rival does all that it was told to: %d left" % rival.wanted.size())
	return before

# What Main does every frame.
func _sync(pair: Array) -> void:
	var board: Control = pair[0]
	pair[1].sync_live_battle(hash([board.state,board._ai_running,board.telling(),board.selected_id,board.pending_order]))

# Where each one is drawn, frame by frame: Vector3.INF when it is not there.
func _film(pair: Array, ids: Array, seconds: float = 60.0) -> Dictionary:
	var out := {}
	for id in ids:
		out[id] = []
	var board: Control = pair[0]
	var view: Control = pair[1]
	var spent := 0.0
	while (board.telling() or spent == 0.0) and spent < seconds:
		_sync(pair)
		await process_frame
		spent += minf(root.get_process_delta_time(),0.05)
		for id in ids:
			out[id].append(_place(view,id))
	return out

func _place(view: Control, id: String) -> Vector3:
	var model: Node3D = view._scene.get_node_or_null("Unidad3D_"+id)
	return model.position if model != null and model.visible else Vector3.INF

func _far(at: Vector3, tile: Vector2i) -> float:
	var there: Vector3 = Terrain.world_at(tile)
	return Vector2(at.x-there.x,at.z-there.z).length() if at.is_finite() else INF

func _follows(film: Array, path: Array, who: String) -> void:
	var there: Array = film.filter(func(at): return at.is_finite())
	if there.is_empty():
		_check(false,who+" is never seen")
		return
	# The first to move has already begun by the time of the first picture.
	_check(_far(there[0],path[0]) < 1.0,"%s begins at %s and not at %s" % [who,path[0],there[0]/2.4])
	_check(_far(there[-1],path[-1]) < 0.3,"%s ends at %s and not at %s" % [who,path[-1],there[-1]/2.4])
	for tile in path:
		_check(there.any(func(at): return _far(at,tile) < 1.25),"%s goes through %s" % [who,tile])
	var jump := 0.0
	for i in range(1,there.size()):
		jump = maxf(jump,Vector2(there[i].x-there[i-1].x,there[i].z-there[i-1].z).length())
	_check(jump < 2.4,"%s does not jump: %.2f" % [who,jump])

func _close(pair: Array) -> void:
	pair[1].close_view()
	pair[1].free()
	pair[0].free()
	await process_frame

# Every kind of craft goes the way it went, one after another.
func _walks() -> void:
	var rows := ["..........",".========.",".=.^^^^.=.",".=.^^^^.=.",".========.","..........","~~~~~~~~~~","~~~~~~~~~~"]
	var roles := {"a":["mlrs",Vector2i(1,1),Vector2i(5,1)],"b":["mobile_aa",Vector2i(1,3),Vector2i(3,4)],"c":["tank",Vector2i(8,1),Vector2i(8,4)],
		"d":["fighter",Vector2i(2,5),Vector2i(6,2)],"e":["bomber",Vector2i(9,5),Vector2i(5,3)],"f":["line",Vector2i(3,5),Vector2i(5,5)],
		"g":["corvette",Vector2i(1,6),Vector2i(4,7)],"h":["submarine",Vector2i(8,7),Vector2i(6,6)],"i":["loitering",Vector2i(0,3),Vector2i(3,3)],"j":["patrol",Vector2i(9,6),Vector2i(7,6)]}
	var units: Array = [Roles.make_unit("z",0,Vector2i(0,0),"line")]
	for id in roles:
		units.append(Roles.make_unit(id,1,roles[id][1],roles[id][0]))
	var pair: Array = await _stage(units,rows,false,false)
	var board: Control = pair[0]
	var view: Control = pair[1]
	var orders: Array = []
	for id in roles:
		orders.append(_walk(id,roles[id][2]))
	_tell(board,orders)
	var paths := {}
	for cue in board.motion_effects:
		paths[cue["id"]] = cue["path"]
	_check(paths.size() == roles.size(),"all of them are told: %s" % [paths.keys()])
	_check(board.telling() and board.acting()["faction"] == 1,"while it lasts it is the turn of the rival")
	var film: Dictionary = await _film(pair,roles.keys())
	for id in roles:
		_follows(film[id],paths.get(id,[roles[id][1],roles[id][2]]),roles[id][0])
	_check(board.acting() == board.state and board.motion_effects.is_empty(),"and then it is over")
	_sync(pair)
	for id in roles:
		_check(_far(_place(view,id),roles[id][2]) < 0.3,"%s stays there" % roles[id][0])
	await _close(pair)

# Who falls is there until then, and what each hit costs is read at its moment.
func _falls() -> void:
	var weak: Dictionary = Roles.make_unit("w",0,Vector2i(4,3),"line")
	weak["hp"] = 1
	var pair: Array = await _stage([weak,Roles.make_unit("t",0,Vector2i(4,6),"tank"),Roles.make_unit("x",1,Vector2i(8,3),"tank"),Roles.make_unit("y",1,Vector2i(5,6),"line"),Roles.make_unit("k",1,Vector2i(4,7),"fpv")])
	var board: Control = pair[0]
	var view: Control = pair[1]
	_tell(board,[_fire("y","t"),_walk("x",Vector2i(5,3)),_fire("x","w"),_fire("k","t")])
	var shots: Array = board.combat_effects.duplicate()
	_check(shots.size() == 3 and shots[1]["destroyed"] and shots[2]["consumed"],"three shots: %s" % [shots.map(func(shot): return shot["target_id"])])
	var from := 0.0
	for shot in shots:
		_check(shot["elapsed"] <= from,"one after another")
		from = shot["elapsed"]
	_sync(pair)
	_check(view._leaving.has("w") and view._leaving.has("k") and not view._leaving.has("y"),"those who fall, or are spent, are kept: %s" % [view._leaving._ones.keys()])
	_check(_far(_place(view,"w"),Vector2i(4,3)) < 0.3,"the fallen soldier is still there")
	var bars: Array = view.status_overlay._units.filter(func(entry): return entry["id"] in ["w","t"])
	_check(bars.size() == 2 and view.status_overlay._shown(bars[0])[0] > 0.0,"with its life")
	var film: Dictionary = await _film(pair,["w","x","y","k"])
	_follows(film["x"],[Vector2i(8,3),Vector2i(5,3)],"tank")
	var alive: int = film["w"].filter(func(at): return at.is_finite()).size()
	_check(alive > 5 and alive < film["w"].size() and film["w"][-1] == Vector3.INF,"it falls at its moment: %d of %d" % [alive,film["w"].size()])
	_check(film["k"][0].is_finite() and film["k"][-1] == Vector3.INF,"and the drone is spent at its own")
	_check(view._leaving.is_empty() and not board.state["units"].any(func(unit): return unit["id"] == "w" and unit["hp"] > 0),"nobody is left behind")
	_check(view._state_snapshot == board.state,"the battle on screen is the real one")
	await _close(pair)

# A soldier may get into a transport and out of it, further on, in one turn.
func _transport() -> void:
	for stays_in in [false,true]:
		var pair: Array = await _stage([Roles.make_unit("z",0,Vector2i(0,0),"line"),Roles.make_unit("s",1,Vector2i(9,4),"line"),Roles.make_unit("c",1,Vector2i(7,4),"apc")])
		var board: Control = pair[0]
		var view: Control = pair[1]
		var orders: Array = [_walk("s",Vector2i(8,4)),_board_it("s","c"),_walk("c",Vector2i(3,4))]
		if not stays_in:
			orders.append(_land("c","s",Vector2i(2,4)))
		_tell(board,orders)
		var film: Dictionary = await _film(pair,["s","c"])
		_follows(film["c"],[Vector2i(7,4),Vector2i(5,4),Vector2i(3,4)],"transport")
		var walk: Array = film["s"]
		_check(_far(walk[0],Vector2i(9,4)) < 0.3 and walk.any(func(at): return _far(at,Vector2i(7,4)) < 1.3),"the soldier walks up to it and gets in")
		_check(walk.any(func(at): return at == Vector3.INF),"and is not seen while it is inside")
		_check((walk[-1] == Vector3.INF) if stays_in else _far(walk[-1],Vector2i(2,4)) < 0.3,"%s" % ("it stays in" if stays_in else "it gets out further on"))
		var away := 0
		for i in walk.size():
			if _far(walk[i],Vector2i(5,4)) < 1.0:
				away += 1
		_check(away == 0,"it never walks the way that it is driven")
		_check(view._leaving.is_empty(),"nobody is left behind")
		await _close(pair)

# With fog only what is watched is told, and nothing of what is not.
func _fog() -> void:
	var pair: Array = await _stage([Roles.make_unit("z",0,Vector2i(0,3),"line"),Roles.make_unit("x",1,Vector2i(6,3),"apc"),Roles.make_unit("y",1,Vector2i(2,4),"line"),
		Roles.make_unit("k",1,Vector2i(9,6),"tank")],[],true)
	var board: Control = pair[0]
	var view: Control = pair[1]
	var sight: Dictionary = Vision.visible_cells(board.state,0)
	_check(not sight.has(Vector2i(6,3)) and sight.has(Vector2i(2,4)),"one is out of sight and another is not")
	var edge := 6
	while not sight.has(Vector2i(edge-1,3)):
		edge -= 1
	edge -= 1
	var to := Vector2i(edge-1,3)
	_check(to.x > 0,"it can come into sight: %s" % to)
	_tell(board,[_walk("x",to),_walk("k",Vector2i(8,6)),_walk("y",Vector2i(4,5))])
	_check(not Vision.visible_cells(board.state,0).has(Vector2i(4,5)),"another one goes out of it")
	var told: Array = board.motion_effects.map(func(cue): return cue["id"])
	_check(told == ["x","y"],"who is never seen is not told: %s" % [told])
	var film: Dictionary = await _film(pair,["x","y","k"])
	_check(film["k"].all(func(at): return at == Vector3.INF),"nor drawn")
	var shown: Array = film["x"].filter(func(at): return at.is_finite())
	_check(shown.size() > 2 and shown.all(func(at): return at.x < (edge+0.6)*2.4),"it comes out of the fog, from its edge")
	_check(_far(film["x"][-1],to) < 0.3,"and gets to its place")
	var leaving: Array = film["y"].filter(func(at): return at.is_finite())
	_check(_far(leaving[0],Vector2i(2,4)) < 0.3 and film["y"][-1] == Vector3.INF,"who goes into the fog is seen until then")
	_check(leaving.all(func(at): return sight.has(Vector2i(roundi(at.x/2.4),roundi(at.z/2.4)))),"and not beyond")
	_check(view._leaving.is_empty(),"nobody is left behind")
	await _close(pair)

# Nobody has to wait for it.
func _goes_on() -> void:
	for how in ["tap","leave"]:
		var weak: Dictionary = Roles.make_unit("w",0,Vector2i(2,5),"line")
		weak["hp"] = 1
		var pair: Array = await _stage([Roles.make_unit("z",0,Vector2i(1,1),"line"),weak,Roles.make_unit("x",1,Vector2i(8,3),"tank"),Roles.make_unit("y",1,Vector2i(3,5),"line")])
		var board: Control = pair[0]
		var view: Control = pair[1]
		_tell(board,[_walk("x",Vector2i(4,3)),_fire("y","w")])
		var after: String = Codec.encode(board.state)
		await _film(pair,["x"],0.12)
		_check(board.telling() and view._telling and view._leaving.has("w"),"it is being told")
		_check("adelantar" in view.immersive_hud.idle_label.text,"it says how to go on: "+view.immersive_hud.idle_label.text)
		_check(view.immersive_hud.end_turn_button.disabled and "RIVAL" in view.immersive_hud.turn_label.text.to_upper(),"and whose turn it is: "+view.immersive_hud.turn_label.text)
		view._end_turn_3d()
		_check(board.telling() and Codec.encode(board.state) == after,"nobody gives an order in the meantime")
		if how == "tap":
			_check(not view.tap_battle_cell(Vector2i(1,1)) and board.selected_id.is_empty(),"a touch only brings the end")
		else:
			view.close_view()
		_check(not board.telling() and Codec.encode(board.state) == after,"and nothing else happens (%s)" % how)
		if how == "tap":
			_sync(pair)
			await process_frame
			_check(view._scene.get_node_or_null("Unidad3D_w") == null and view._leaving.is_empty(),"nobody is left behind")
			_check(not view.immersive_hud.end_turn_button.disabled and "TU" in view.immersive_hud.turn_label.text.to_upper(),"it is the turn of the player: "+view.immersive_hud.turn_label.text)
			_check(view.tap_battle_cell(Vector2i(1,1)) or board.selected_id == "z" or view._selected_hint_unit_id == "z","who can give orders at once")
			var spent := 0.0
			while not board.motion_effects.is_empty() and spent < 1.0:
				await process_frame
				spent += minf(root.get_process_delta_time(),0.05)
			await process_frame
			_check(spent < 0.8 and _far(_place(view,"x"),Vector2i(4,3)) < 0.3,"who was already on the way gets there: %.2f s" % spent)
		await process_frame
		await _close(pair)
	# A player who is not at the map is not told anything, and waits for nothing.
	var pair: Array = await _stage([Roles.make_unit("z",0,Vector2i(1,1),"line"),Roles.make_unit("x",1,Vector2i(8,3),"tank")])
	var board: Control = pair[0]
	pair[1].close_view()
	board._away = Board.BACK_AT_THE_MAP+1.0
	_tell(board,[_walk("x",Vector2i(5,3))])
	_check(not board.telling() and board.motion_effects.is_empty() and board.told_turns == 0,"nothing is told to an empty seat")
	await _close(pair)

# The card of a building that is being taken comes with who takes it.
func _captures() -> void:
	var pair: Array = await _stage([Roles.make_unit("z",0,Vector2i(0,0),"line"),Roles.make_unit("x",1,Vector2i(8,3),"line")])
	var board: Control = pair[0]
	var view: Control = pair[1]
	var free: Array = board.state["economy"]["sites"].filter(func(site): return site["owner"] != 1 and Session.move(board.state,"x",site["pos"]).get("valid",false) and site["kind"] != "shipyard")
	if free.is_empty():
		for site in board.state["economy"]["sites"]:
			if site["kind"] == "city" and site["owner"] != 1:
				free = [site]
				for unit in board.state["units"]:
					if unit["id"] == "x":
						unit["pos"] = site["pos"]+Vector2i(2 if site["pos"].x < 8 else -2,0)
				view.open_from_board(board)
				break
	_check(not free.is_empty(),"there is something to take")
	_tell(board,[_walk("x",free[0]["pos"])])
	var font: Font = ThemeDB.fallback_font
	var area := Rect2(Vector2.ZERO,Vector2(4000,4000))
	var written: Array = []
	while board.telling():
		_sync(pair)
		await process_frame
		var tag: Dictionary = view.status_overlay._captures[0]
		var model: Node3D = tag["model"]
		written.append([Vector2(model.position.x,model.position.z).distance_to(tag["rest"]),view.status_overlay._tags(area,1.0,font).size()])
	_check(written[0][1] == 0 and written[-1][1] == 1,"nothing is written before it arrives: %s … %s" % [written[0],written[-1]])
	_check(written.all(func(row): return row[1] == int(row[0] <= view.status_overlay.ON_ITS_WAY)),"and it is as soon as it does")
	_sync(pair)
	_check(view.tap_battle_cell(Vector2i(0,0)) or board.selected_id == "z" or view._selected_hint_unit_id == "z","once told, the player gives orders without skipping anything")
	await _close(pair)

# The last blow is seen before the report covers it, whoever wins.
func _last_look() -> void:
	for wins in [0,1]:
		var main: Control = load("res://scenes/Main.tscn").instantiate()
		root.add_child(main)
		for i in range(5):
			await process_frame
		var board: Control = main.board
		board.autosave_enabled = false
		board.quick_show = true
		main.home_menu.hide()
		board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(10,8))
		var last: Dictionary = Roles.make_unit("w",1-wins,Vector2i(4,3),"line")
		last["hp"] = 1
		var map := []
		for y in range(8):
			var row := []
			row.resize(10)
			row.fill("plain")
			map.append(row)
		board.ai_enabled = true
		board.state = Session.start([last,Roles.make_unit("t",wins,Vector2i(5,3),"tank")],map,wins,false,false,true,true,false,"clear",false,true)
		board.state["economy"]["turn"] = 5
		board.state.erase("opening")
		main._open_battle_3d()
		for i in range(5):
			await process_frame
		var view: Control = main.battle_3d_view
		_check(view.visible and board.state["winner"] == -1,"the last battle")
		if wins == 0:
			view.tap_battle_cell(Vector2i(5,3))
			view.tap_battle_cell(Vector2i(4,3))
			if board.state["winner"] == -1:
				view.tap_battle_cell(Vector2i(4,3))
		else:
			_end_with(board,[_fire("t","w")])
		_check(board.state["winner"] == wins,"somebody wins: %s" % [board.state["winner"]])
		var spent := 0.0
		var shown := 0.0
		while not (is_instance_valid(main.results_panel) and main.results_panel.visible) and spent < 15.0:
			await process_frame
			spent += minf(root.get_process_delta_time(),0.05)
			if view.visible and view.last_look():
				shown = spent
				_check(main._terminal_results_blocked(),"the report waits")
		_check(shown > 0.9 and shown < View.LAST_LOOK+0.2,"the last blow is seen for %.1f s" % shown)
		_check(spent < 12.0 and not view.last_look(),"and then comes the report, at %.1f s" % spent)
		main.free()
		await process_frame

# As "_tell", for a turn that nobody closes: the battle is over.
func _end_with(board: Control, orders: Array) -> void:
	var rival := Rival.new()
	rival.wanted = orders
	rival.now = board.state
	board._thinking = rival
	board._ai_running = true
	board._ai_actions_left = 99
	board._ai_counts = {"move":0,"attack":0,"produce":0,"resupply":0,"deploy_camp":0,"attack_camp":0}
	board._resolve_unseen_turn()