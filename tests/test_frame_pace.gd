extends SceneTree
# FramePace.gd: 60 frames a second where something happens, 30 while somebody
# thinks, and everything back with the first touch or order.
const Pace = preload("res://scripts/ui/FramePace.gd")
const Reduced = preload("res://tests/reduced_models.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",what)

func _frames(count: int) -> void:
	for i in count:
		await process_frame

# The seconds without a touch have gone by.
func _wait_over() -> void:
	Pace._stirred = Time.get_ticks_msec()-Pace.PATIENCE_MS-1

func _run() -> void:
	# Whole parts of the screen, never below what is asked for.
	for row in [[60.0,0,30],[59.94,0,30],[90.0,0,30],[120.0,60,30],[119.88,60,30],[144.0,72,36],[165.0,83,33]]:
		_check(Pace.limit(row[0],Pace.SMOOTH) == row[1],"smooth at %s: %d" % [row[0],Pace.limit(row[0],Pace.SMOOTH)])
		_check(Pace.limit(row[0],Pace.CALM) == row[2],"calm at %s: %d" % [row[0],Pace.limit(row[0],Pace.CALM)])
	# A computer keeps its own.
	Pace.begin()
	_wait_over()
	Pace.step(true)
	_check(Engine.max_fps == 0,"a computer has no limit")
	Pace.pretend = 120.0
	Pace.begin()
	_check(Engine.max_fps == 60,"sixty from the start")
	Pace.step(true)
	_check(Engine.max_fps == 60,"not calm until some time goes by")
	_wait_over()
	Pace.step(true)
	_check(Engine.max_fps == 30,"calm")
	Pace.step(false)
	_check(Engine.max_fps == 60,"something happens")
	Reduced.units(); Reduced.buildings()
	# The true battle: calm with the player's turn, not while an order is seen.
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await _frames(3)
	main.board.autosave_enabled = false
	main.board.new_game(6,true,false,false,true,true,true,0,431,Vector2i(16,12))
	main._open_battle_3d()
	await _frames(20)
	var view = main.battle_3d_view
	_check(view != null and view.is_visible_in_tree(),"the battle is up")
	_wait_over()
	await _frames(2)
	_check(Engine.max_fps == 30,"nobody touches the battle: %d" % Engine.max_fps)
	main.board.motion_effects.append({"id":"x","elapsed":0.0,"duration":5.0,"from":Vector2i.ZERO,"to":Vector2i.ZERO,"path":[],"viewer":0,"side":0,"role":"line"})
	await _frames(2)
	_check(Engine.max_fps == 60,"somebody moves")
	main.board.motion_effects.clear()
	_wait_over()
	await _frames(2)
	_check(Engine.max_fps == 30,"calm again")
	view.hide()
	await _frames(2)
	_check(Engine.max_fps == 60,"out of the battle")
	Pace.pretend = 0.0
	Engine.max_fps = 0
	main.queue_free()
	await _frames(3)
	print("PASS frame pace: sixty, thirty while thinking, all back at the first order" if failures == 0 else "FAILED %d" % failures)
	quit(1 if failures > 0 else 0)