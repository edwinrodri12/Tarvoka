extends SceneTree
# Camps in battle: the merged copy looks like the finished camp at every
# moment of its assembly, costs far fewer draws, and is animated in high
# quality too (the phone's default), not only in battery saver.
const Camps = preload("res://scripts/ui/CampModels3DV1.gd")
const Actions = preload("res://scripts/ui/CampBattleActions3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
var checks := 0
var failures := 0
var camera: Camera3D

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",what)

func _draws(model: Node3D) -> int:
	var count := 0
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh != null and mesh.is_visible_in_tree():
			count += mesh.mesh.get_surface_count()
	return count

func _bounds(model: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		var part: AABB = mesh.global_transform*mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box

func _photo(model: Node3D, box: AABB) -> Image:
	camera.size = box.size.length()
	camera.position = box.get_center()+Vector3(0.5,0.9,0.75).normalized()*box.size.length()*3.0
	camera.look_at(box.get_center())
	model.visible = true
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	model.visible = false
	return image

func _different(a: Image, b: Image) -> float:
	var count := 0
	var total := 0
	for y in range(0,a.get_height(),3):
		for x in range(0,a.get_width(),3):
			var p := a.get_pixel(x,y)
			var q := b.get_pixel(x,y)
			total += 1
			if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b) > 0.12: count += 1
	return float(count)/total

func _run() -> void:
	root.size = Vector2i(480,480)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#8fb685")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#c9d6e6")
	root.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-38,0)
	root.add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(camera)
	for kind in Camps.CAMPS:
		for lod in [8,13]:
			for damage in 3:
				var name := "%s %d %d" % [kind,lod,damage]
				var plain: Node3D = Camps.build(kind,0,lod,damage)
				Camps.battle_model(kind,0,lod,damage).free()
				var copy: Node3D = Camps.battle_model(kind,0,lod,damage)
				check(Camps.TemplateCache._templates.has("camp|%s|0|%d|%d" % [kind,lod,damage]),name+" is built once and copied")
				root.add_child(plain)
				root.add_child(copy)
				Camps.pose_deploy(plain,1.0)
				var before := _draws(plain)
				var after := _draws(copy)
				check(after*2 < before,"%s draws %d of %d" % [name,after,before])
				if damage == 0: print("DRAWS ",name," ",before," -> ",after)
				check(Array(plain.get_meta_list()).all(func(key): return copy.get_meta(key,null) == plain.get_meta(key)),name+" keeps its public data")
				var box := _bounds(plain)
				# Merged pieces are measured by their vertices, a little tighter than
				# the boxes of separate turned pieces.
				var tight := _bounds(copy)
				check(box.grow(0.001).encloses(tight) and (box.size-tight.size).length() < box.size.length()*0.03,name+" same size")
				plain.visible = false
				copy.visible = false
				for t in [0.0,0.37,0.72,1.0]:
					check(Camps.pose_deploy(plain,t) and Camps.pose_deploy(copy,t),name+" poses")
					if DisplayServer.get_name() == "headless": continue
					var apart := _different(await _photo(plain,box),await _photo(copy,box))
					check(apart < 0.004,"%s at %.2f differs in %.4f" % [name,t,apart])
				plain.free()
				copy.free()
	# The committed order is animated with either level of detail.
	for high in [false,true]:
		var scene := Node3D.new()
		root.add_child(scene)
		scene.set_meta("visual_only",true)
		scene.set_meta("viewer",0)
		var cell := Vector2i(3,2)
		scene.set_meta("public_cells",{cell:{"seen":true,"visible":true}})
		var model: Node3D = Camps.battle_model("medico",0,13 if high else 8,0)
		model.name = "CampamentoTactico_medico_3_2"
		model.set_meta("camp_native_battle",true)
		model.set_meta("owner_public",0)
		model.set_meta("battle_cell",cell)
		scene.add_child(model)
		var player: Node3D = Actions.new()
		scene.add_child(player)
		var state := {"faction":0,"units":[],"camps":[]}
		var after := state.duplicate(true)
		after["camps"] = [{"pos":cell,"kind":"medico","owner":0,"hp":10,"max_hp":10}]
		check(player.play_committed("deploy_camp",state,{"valid":true,"state":after,"camp_pos":cell,"camp_kind":"medico"},0),"assembly plays, high quality %s" % high)
		check(player.active_count() == 1,"one assembly running")
		check(float(model.get_meta("visual_deploy_progress")) == 0.0,"starts folded")
		player.advance(2.0)
		check(float(model.get_meta("visual_deploy_progress")) == 1.0,"ends assembled")
		scene.free()
	print("%s camp battle model: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)