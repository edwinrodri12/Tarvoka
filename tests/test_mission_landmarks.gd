extends SceneTree
# What stands on the places that a mission names (MissionLandmarks3D).
const Marks = preload("res://scripts/ui/MissionLandmarks3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("FAIL "+what)

func _tile(kind: String, seen: bool = true) -> Dictionary:
	return {"kind":kind,"seen":seen,"visible":seen}

func _run() -> void:
	_words()
	await _pieces()
	await _mission()
	current_scene.free()
	for i in 3:
		await process_frame
	if failed == 0:
		print("PASS mission landmarks: ",checks," checks")
	quit(1 if failed else 0)

func _words() -> void:
	for pair in [["BALIZA 1","mast"],["ESTACIÓN","mast"],["HOSPITAL","hospital"],["SUBESTACIÓN","power"],["BASE · COMBUSTIBLE 26","office"],["ESCUELA","house"],["DEPÓSITO · ALIADO","depot"],["CONTROL · RIVAL","control"],["FAMILIAS","camp"],["EVACUACIÓN","way_out"],["MINAS","mines"],["NORTE · RIVAL","post"],["N1","post"]]:
		_check(Marks.kind_of(pair[0],"road") == pair[1],"%s is %s" % pair)
	_check(Marks.kind_of("BOYA","water") == "buoy" and Marks.kind_of("· · ?","water") == "","on the water only a named place has a buoy")
	_check(Marks.kind_of("HOSPITAL","forest") == "post","among trees only a flag fits")
	for label in ["ESCOMBROS","OBSTRUCCIÓN · NEUTRAL","CONVOY","CIVILES 1","?","A",""]:
		_check(Marks.kind_of(label,"plain") == "","'%s' needs nothing built" % label)
	_check(Marks.kind_of("HOSPITAL","unknown") == "","what was never seen is not told")
	_check(Marks.owner_of("SUR · ALIADO") == 0 and Marks.owner_of("SUR · RIVAL") == 1 and Marks.owner_of("SUR") == -1,"whose it is")

func _pieces() -> void:
	var cells := {}
	for x in 6:
		cells[Vector2i(x,0)] = _tile("plain")
	cells[Vector2i(3,0)] = _tile("plain",false)
	cells[Vector2i(4,0)]["building"] = {"kind":"city"}
	var marked := {}
	for cell in cells:
		marked[cell] = "HOSPITAL"
	marked[Vector2i(9,9)] = "HOSPITAL"
	var parent := Node3D.new()
	root.add_child(parent)
	_check(Marks.build(parent,cells,marked,[Vector2i(5,0)],[Color.BLUE,Color.RED]) == 3,"not out of sight, over a building, over a convoy nor off the map")
	_check(parent.get_child(0).mesh == parent.get_child(1).mesh,"the same piece is made once")
	await process_frame
	for child in parent.get_children():
		child.free()
	# Everything fits in its tile however the map is turned, and stands on the ground.
	var words := {"mast":"BALIZA","hospital":"HOSPITAL","power":"PLANTA","office":"ARCHIVO","house":"ESCUELA","depot":"CARGA","farm":"GRANJA","control":"ADUANA","camp":"CIVIL","way_out":"SALIDA","mines":"MINAS","post":"NORTE"}
	for kind in words:
		for heading in [0.0,PI*0.25,PI*0.5]:
			Marks.build(parent,cells,{Vector2i(1,0):words[kind]},[],[Color.BLUE,Color.RED])
			Marks.place(parent,cells,heading)
			var piece: MeshInstance3D = parent.get_child(0)
			_check(piece.get_meta("landmark") == kind,"%s is built" % kind)
			var box: AABB = Transform3D(Basis(Vector3.UP,-heading),Vector3.ZERO)*piece.transform*piece.get_aabb()
			var middle: Vector3 = Terrain.world_at(Vector2i(1,0)).rotated(Vector3.UP,-heading)
			var half: float = Terrain.CELL*0.5+0.06
			_check(box.position.x > middle.x-half and box.end.x < middle.x+half and box.position.z > middle.z-half and box.end.z < middle.z+half,"%s stays inside its tile %s" % [kind,box])
			_check(box.size.y > 0.75 and box.size.y < 2.7,"%s has a height that is seen: %.2f" % [kind,box.size.y])
			_check(piece.mesh.get_surface_count() <= 3,"%s is cheap to draw" % kind)
			await process_frame # Made and freed in the same frame, the engine complains.
			piece.free()
	_check(Marks.mesh("post",Color.RED) != Marks.mesh("post",Color.BLUE),"the flag is of its owner's colour")
	parent.free()

func _mission() -> void:
	load("res://scripts/ui/BattleViewMode.gd").play_as_player()
	change_scene_to_file("res://scenes/CampaignChapter01.tscn")
	for i in 400:
		await process_frame
		if current_scene != null and is_instance_valid(current_scene.shell.native.landmarks):
			break
	var board = current_scene.shell.native
	_check(board.landmarks.get_child_count() == 2,"the two beacons of the first mission stand on the map")
	var before: Node3D = board.landmarks
	board._raise_landmarks()
	_check(board.landmarks == before,"they are not made again when nothing changed")
	_check(not JSON.stringify(board._saved_field).contains("landmark"),"nothing of it enters the game itself")