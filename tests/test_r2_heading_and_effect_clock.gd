extends SceneTree

# R2 regression (#1857): units face each route segment, keep the last
# heading after stopping and across scene rebuilds, hot-seat sides keep
# separate memories, deployment faces the far side, infantry rigs are not
# double-rotated, and a long frame cannot swallow a presentation effect.
const Motion = preload("res://scripts/ui/BattlePublicMotion3D.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const TankRig = preload("res://scripts/ui/TankVisualRig3D.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")

class FakeBoard extends Control:
	var motion_effects: Array = []
	var combat_effects: Array = []
	const COMBAT_EFFECT_SECONDS := 0.6

var failures := 0
var checks := 0

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("check failed: " + label)

func _unit(scene: Node3D, id: String, role: String, cell: Vector2i, side: int) -> Node3D:
	var model: Node3D = Models.build(role, side, true, 8)
	model.name = "Unidad3D_" + id
	model.set_meta("cell", cell)
	model.set_meta("faction", side)
	model.set_meta("tarvoka_logical_role", role)
	scene.add_child(model)
	return model

func _initialize() -> void:
	var motion = Motion.new()
	var board := FakeBoard.new()
	var scene := Node3D.new()
	var cells := {}
	for y in range(8):
		for x in range(10):
			cells[Vector2i(x,y)] = {"kind":"plain","seen":true,"visible":true}
	var tank := _unit(scene, "T", "tank", Vector2i(3,2), 0)
	var east: float = TankRig.heading_yaw(Vector2i.RIGHT)
	var south: float = TankRig.heading_yaw(Vector2i.DOWN)
	_check(is_equal_approx(east, -90.0), "east yaw convention")
	# Route east then south; sample both segments.
	var cue := {"id":"T","from":Vector2i(1,1),"to":Vector2i(3,2),"path":[Vector2i(1,1),Vector2i(2,1),Vector2i(3,1),Vector2i(3,2)],
		"duration":0.9,"elapsed":0.15,"viewer":0,"side":0,"role":"tank","ai":false}
	board.motion_effects = [cue]
	motion.step(scene, cells, board, 0)
	_check(is_equal_approx(tank.rotation_degrees.y, east), "faces first segment (east)")
	cue["elapsed"] = 0.8
	motion.step(scene, cells, board, 0)
	_check(is_equal_approx(tank.rotation_degrees.y, south), "turns to last segment (south)")
	board.motion_effects = []
	motion.step(scene, cells, board, 0)
	_check(is_equal_approx(tank.rotation_degrees.y, south), "keeps heading after stopping")
	_check(motion.heading_of(0, "T") == Vector2i.DOWN, "heading recorded for viewer 0")
	_check(motion.heading_of(1, "T") == Vector2i.ZERO, "other viewer has no sighting")
	# Rebuild: fresh model, reset controller, persisted heading reapplied.
	motion.reset()
	tank.free()
	var rebuilt := _unit(scene, "T", "tank", Vector2i(3,2), 0)
	_check(is_equal_approx(rebuilt.rotation_degrees.y, 0.0), "fresh build faces default")
	motion.apply_headings(scene, Vector2i(10,8), 0)
	_check(is_equal_approx(rebuilt.rotation_degrees.y, south), "rebuild keeps last heading")
	# Hot-seat viewer 1 gets deployment default, not viewer 0's memory.
	motion.apply_headings(scene, Vector2i(10,8), 1)
	_check(is_equal_approx(rebuilt.rotation_degrees.y, east), "viewer 1 uses deployment default")
	_check(Motion.default_heading(Vector2i(8,2), Vector2i(10,8)) == Vector2i.LEFT, "right half faces west")
	_check(Motion.default_heading(Vector2i(2,20), Vector2i(10,30)) == Vector2i.UP, "tall map uses vertical axis")
	# Attack: turret aims relative to the persisted hull heading.
	motion.apply_headings(scene, Vector2i(10,8), 0)
	# Infantry keeps an unrotated root; its rig turns the soldier node.
	var soldier := _unit(scene, "G", "line", Vector2i(1,5), 0)
	Motion.apply_rest_heading(soldier, "line", Vector2i.RIGHT)
	_check(is_equal_approx(soldier.rotation_degrees.y, 0.0), "infantry root not rotated")
	var body: Node3D = soldier.find_child("Infanteria_3D", true, false) as Node3D
	if body != null:
		_check(not is_equal_approx(body.rotation_degrees.y, 0.0), "infantry rig faces heading")
	# Clear on session replacement.
	motion.clear_headings()
	_check(motion.heading_of(0, "T") == Vector2i.ZERO, "headings cleared")
	# Presentation clock: a 1 s frame advances an effect by at most one step.
	var touch: Control = Board.new()
	touch.motion_effects.clear()
	touch.motion_effects.append({"id":"T","from":Vector2i(1,1),"to":Vector2i(2,1),"path":[Vector2i(1,1),Vector2i(2,1)],"duration":0.32,"elapsed":0.0,"viewer":0})
	touch._process(1.0)
	_check(touch.motion_effects.size() == 1, "long frame does not drop the route")
	if touch.motion_effects.size() == 1:
		_check(is_equal_approx(float(touch.motion_effects[0]["elapsed"]), Board.MAX_EFFECT_STEP), "route advanced by capped step")
	for i in range(10):
		touch._process(0.05)
	_check(touch.motion_effects.is_empty(), "route still completes")
	touch.free()
	scene.free()
	board.free()
	if failures > 0:
		push_error("FAIL R2 heading/clock: %d of %d" % [failures, checks])
		quit(1)
		return
	print("PASS R2 heading and effect clock: %d checks" % checks)
	quit(0)
