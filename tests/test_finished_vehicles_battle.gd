extends SceneTree

# Edwin (S23 Ultra, 23-dic): the carrier, IFV, artillery, SPG and rocket
# launcher were drawn in battle with much older reduced models than the ones
# in the shop. High quality must draw the finished sculpts, still animated.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const VEHICLES := {"apc":"apc","ifv":"apc","mlrs":"mlrs","artillery":"mlrs","spg":"mlrs"}
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FINISHED: "+what)

func _triangles(model: Node3D) -> int:
	var total := 0
	for part in model.find_children("*","MeshInstance3D",true,false):
		if part.mesh != null and part.is_visible_in_tree():
			total += part.mesh.get_faces().size()/3
	return total

func _rockets(model: Node3D) -> int:
	var shown := 0
	for shot in range(12):
		var rocket := model.find_child("G11V8_Cohete_%02d" % shot,true,false) as Node3D
		if rocket != null and rocket.is_visible_in_tree():
			shown += 1
	return shown

func _run() -> void:
	var units: Array = []
	var row := 0
	for role in VEHICLES:
		units.append(Roles.make_unit("A_"+role,0,Vector2i(2,row),role))
		units.append(Roles.make_unit("B_"+role,1,Vector2i(7,row),role))
		row += 1
	var state: Dictionary = Session.start(units,Scenarios.terrain(0))
	for high in [true,false]:
		var scene: Node3D = Terrain.build(state,"",0,false,false,false,false,false,high)
		root.add_child(scene)
		await process_frame
		for role in VEHICLES:
			var art: String = VEHICLES[role]
			for id in ["A_"+role,"B_"+role]:
				var model := scene.get_node_or_null("Unidad3D_"+id) as Node3D
				_check(model != null,"missing "+id)
				if model == null:
					continue
				var finished: bool = bool(model.get_meta(Cache.FINISHED[art],false))
				_check(finished == high,"%s finished=%s at high=%s" % [id,finished,high])
				if not high:
					continue
				_check(_triangles(model) > 40000,"%s has only %d triangles" % [id,_triangles(model)])
				var rest: Transform3D = model.transform
				var shown := 0
				for step in range(21):
					_check(Models.pose_model(art,model,"attack",float(step)/20.0,Vector2i(0,-1)),id+" attack")
					shown = maxi(shown,_rockets(model))
				if role == "mlrs":
					_check(shown > 0,id+" fires no visible rocket")
				else:
					_check(shown == 0,id+" shows launcher rockets on another weapon")
				Models.restore_model_pose(art,model)
				_check(Models.pose_model(art,model,"move",0.4,Vector2i(0,-1)),id+" move")
				Models.restore_model_pose(art,model)
				_check(model.transform.is_equal_approx(rest),id+" does not return to rest")
		if high:
			var driver: Node = scene.get_node_or_null("G11V29_AccionesBatalla")
			_check(driver != null,"no launcher driver")
			if driver != null:
				var launcher := scene.get_node("Unidad3D_A_mlrs") as Node3D
				var other := scene.get_node("Unidad3D_B_mlrs") as Node3D
				var home: Vector3 = launcher.position
				_check(driver.play("A_mlrs","attack",home,Vector2i(1,0)),"driver rejects the finished launcher")
				driver.set_process(false)
				var seen := 0
				for i in range(16):
					driver.advance(0.1)
					seen = maxi(seen,_rockets(launcher))
					_check(_rockets(other) == 0,"the other launcher fires too")
				driver.advance(1.0)
				_check(seen > 0 and not driver.active() and _rockets(launcher) == 0,"salvo seen=%d" % seen)
				_check(driver.play("A_mlrs","move",home+Vector3(-2,0,0),Vector2i(1,0)),"driver move")
				driver.set_process(false)
				driver.advance(0.4)
				_check(launcher.position.x < home.x and launcher.position.x > home.x-2.0,"move does not travel")
				driver.advance(2.0)
				_check(launcher.position.is_equal_approx(home),"move does not arrive")
		scene.queue_free()
		await process_frame
	if failures == 0:
		print("PASS finished vehicles: high quality draws and animates the finished sculpts")
	quit(0 if failures == 0 else 1)