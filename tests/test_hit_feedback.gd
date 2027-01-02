extends SceneTree

# Every role shows that it was hit: the reaction, the number and the falling
# health bar come with the impact and not with the shot, a defeated unit is
# seen falling after the scene was rebuilt without it, and nothing of it
# touches the battle or shows what fog hides.
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const View = preload("res://scripts/ui/Battle3DMapView.gd")
const Feedback = preload("res://scripts/ui/BattleHitFeedback3D.gd")
const Motion = preload("res://scripts/ui/BattlePublicMotion3D.gd")
const Timing = preload("res://scripts/ui/HitTiming.gd")
const Player = preload("res://scripts/audio/SfxPlayerV1.gd")
const Domains = preload("res://scripts/core/Domains.gd")
var failures := 0
var view: Control

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL " + text)

func _board(units: Array, kind: String, fog: bool = false) -> Control:
	var map := []
	for y in range(8):
		var row := []
		row.resize(10)
		row.fill(kind)
		map.append(row)
	var board := Board.new()
	board.autosave_enabled = false
	root.add_child(board)
	board.ai_enabled = false
	board.set_process(false)
	board.state = Session.start(units,map,0,fog)
	return board

# A public exchange as TouchBoard records it, with chosen damage.
func _exchange(board: Control, damage: int, counter: int) -> void:
	var after: Dictionary = board.state.duplicate(true)
	for i in range(after["units"].size()-1,-1,-1):
		var unit: Dictionary = after["units"][i]
		unit["hp"] -= damage if unit["id"] == "b" else (counter if unit["id"] == "a" else 0)
		if unit["hp"] <= 0:
			after["units"].remove_at(i)
	var before: Dictionary = board.state
	board._record_attack_effect(before,{"state":after,"damage":damage,"counter_damage":counter},"a","b")
	board.state = after

func _until(board: Control, seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		var dt: float = minf(left,0.02)
		for effect in board.combat_effects:
			effect["elapsed"] += dt
		view._process(dt)
		await process_frame
		left -= dt

func _run() -> void:
	view = View.new()
	root.add_child(view)
	view.set_process(false)
	var roles: Array = Roles.PROFILES.keys() + Roles.Arsenal.PROFILES.keys()
	_check(roles.size() >= 30,"only %d roles" % roles.size())
	for role in roles:
		var foe := Roles.make_unit("b",1,Vector2i(5,4),role)
		var naval: bool = Domains.domain(foe) == Domains.NAVAL
		var shooter: String = "destroyer" if naval else "tank"
		var board := _board([Roles.make_unit("a",0,Vector2i(4,4),shooter),foe],"water" if naval else "plain")
		_check(view.open_from_board(board),"open "+role)
		_exchange(board,1,0)
		var saved: Dictionary = board.state.duplicate(true)
		view._refresh_from_board()
		var model := view._scene.get_node_or_null("Unidad3D_b") as Node3D
		if model == null:
			_check(false,"no model "+role)
			continue
		var feedback: Node3D = view.hit_feedback
		await _until(board,0.10)
		var hp: int = foe["hp"]
		_check(feedback.numbers_now().is_empty() and feedback.hits_now().is_empty(),"early hit "+role)
		_check(feedback.health("b",hp-1)[0] == float(hp),"bar fell before the impact "+role)
		await _until(board,Timing.impact_at(shooter)-0.10)
		var moved := 0.0
		for i in range(8):
			await _until(board,0.04)
			moved = maxf(moved,(model.position-view.Terrain.world_at(Vector2i(5,4))).slide(Vector3.UP).length())
		_check(feedback.numbers_now().size() == 1 and feedback.numbers_now()[0]["text"] == "-1","number "+role)
		if role not in Motion.HEADING_ONLY or role in Motion.SHAKE_ONLY:
			_check(moved > 0.02,"no recoil "+role)
		await _until(board,1.5)
		_check(feedback.health("b",hp-1) == [float(hp-1),float(hp-1)] and not feedback.busy(),"still busy "+role)
		_check((model.position-view.Terrain.world_at(Vector2i(5,4))).slide(Vector3.UP).length() < 0.01,"did not return "+role)
		_check(board.state == saved,"state changed "+role)
		board.free()
	# Defeat and counter-attack: the wreck outlives the rebuilt scene.
	for role in ["line","tank","attack_heli","destroyer","mlrs"]:
		var kind: String = "water" if role == "destroyer" else "plain"
		var foe := Roles.make_unit("b",1,Vector2i(5,4),role)
		var board := _board([Roles.make_unit("a",0,Vector2i(4,4),"destroyer" if role == "destroyer" else "tank"),foe,Roles.make_unit("c",1,Vector2i(9,7),role)],kind)
		view.open_from_board(board)
		_exchange(board,int(foe["hp"]),0)
		view._refresh_from_board()
		_check(view._scene.get_node_or_null("Unidad3D_b") == null and view.hit_feedback.get_node_or_null("Restos_b") != null,"wreck "+role)
		await _until(board,0.6)
		_check(view.hit_feedback.numbers_now().size() == 1 and view.hit_feedback.numbers_now()[0]["destroyed"],"destroyed note "+role)
		await _until(board,2.0)
		_check(view.hit_feedback.get_node_or_null("Restos_b") == null and not view.hit_feedback.busy(),"wreck stays "+role)
		board.free()
	var duel := _board([Roles.make_unit("a",0,Vector2i(4,4),"line"),Roles.make_unit("b",1,Vector2i(5,4),"line")],"plain")
	view.open_from_board(duel)
	_exchange(duel,2,3)
	view._refresh_from_board()
	await _until(duel,Timing.SHOT_TO_IMPACT+0.06)
	_check(view.hit_feedback.hits_now().map(func(h): return h["id"]) == ["b"],"defender first")
	await _until(duel,Timing.COUNTER_AFTER-0.15)
	_check(view.hit_feedback.strikes_now().size() == 1 and view.hit_feedback.strikes_now()[0]["id"] == "b","defender answers")
	await _until(duel,0.15)
	_check(view.hit_feedback.hits_now().map(func(h): return h["id"]) == ["a"],"attacker hit by the answer")
	# Closing the view in the middle leaves nothing behind.
	view.close_view(false)
	_check(not view.hit_feedback.busy(),"clean close")
	duel.free()
	# Badly hurt vehicles smoke; an enemy's does not when its health is private.
	var hurt := Roles.make_unit("b",1,Vector2i(5,4),"tank")
	hurt["hp"] = 2
	var private := _board([Roles.make_unit("a",0,Vector2i(4,4),"tank"),hurt],"plain")
	view.open_from_board(private)
	_check(view.hit_feedback._wounded.size() == 1,"smoke")
	private.state["enemy_intel"] = "basic"
	view.open_from_board(private)
	_check(view.hit_feedback._wounded.is_empty(),"private health")
	private.free()
	# One long frame after the shot must not play the impact with it.
	var player := Player.new()
	root.add_child(player)
	player.play_receipt({"origin":Vector2i(1,1),"target":Vector2i(2,1),"attacker_role":"line","defender_role":"tank","damage":2})
	player._process(0.40)
	_check(player._pending.size() == 1 and is_equal_approx(float(player._pending[0]["delay"]),Timing.SHOT_TO_IMPACT-Timing.MAX_STEP),"impact buried by a long frame")
	player.queue_free()
	view.close_view(false)
	view.queue_free()
	await process_frame
	if failures == 0:
		print("PASS hit feedback: %d roles react, numbers and bars wait for the impact, wrecks, answers, private health and sound" % roles.size())
	quit(0 if failures == 0 else 1)
