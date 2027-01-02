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
	await _families()
	current_scene.free()
	for i in 3:
		await process_frame
	if failed == 0:
		print("PASS mission landmarks: ",checks," checks")
	quit(1 if failed else 0)

func _words() -> void:
	for pair in [["BALIZA 1","mast"],["ESTACIÓN","mast"],["HOSPITAL","hospital"],["SUBESTACIÓN","power"],["BASE · COMBUSTIBLE 26","office"],["ESCUELA","house"],["DEPÓSITO · ALIADO","depot"],["CONTROL · RIVAL","control"],["MESA","camp"],["EVACUACIÓN","way_out"],["MINAS","mines"],["NORTE · RIVAL","post"],["N1","post"]]:
		_check(Marks.kind_of(pair[0],"road") == pair[1],"%s is %s" % pair)
	_check(Marks.kind_of("BOYA","water") == "buoy" and Marks.kind_of("· · ?","water") == "","on the water only a named place has a buoy")
	_check(Marks.kind_of("HOSPITAL","forest") == "post","among trees only a flag fits")
	for label in ["ESCOMBROS","OBSTRUCCIÓN · NEUTRAL","CONVOY","CIVILES 1","FAMILIAS","CIVIL","NEUTRO","?","A",""]:
		_check(Marks.kind_of(label,"plain") == "","'%s' needs nothing built" % label)
	_check(Marks.kind_of("HOSPITAL","unknown") == "","what was never seen is not told")
	_check(Marks.owner_of("SUR · ALIADO") == 0 and Marks.owner_of("SUR · RIVAL") == 1 and Marks.owner_of("SUR") == -1,"whose it is")

	var field := {"terrain":[["road","road","water","road"]],"units":[{"hp":5,"pos":Vector2i(3,0)}]}
	var going: Array = Marks.travellers({Vector2i(0,0):"SALIDA",Vector2i(1,0):"CUADRILLA",Vector2i(2,0):"CARGA",Vector2i(3,0):"FAMILIAS"},field,[])
	_check(going == [{"kind":"civilians","cell":Vector2i(1,0),"id":"letrero_CUADRILLA","toward":Vector2i(0,0)}],"who travels is seen, unless it is a ship or a unit: %s" % [going])
	_check(Marks.travellers({Vector2i(1,0):"CONVOY"},field,[{"kind":"convoy","cell":Vector2i(1,0)}]).is_empty(),"the convoy that is there already is not doubled")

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
	var words := {"mast":"BALIZA","hospital":"HOSPITAL","power":"PLANTA","office":"ARCHIVO","house":"ESCUELA","depot":"COPIA","farm":"GRANJA","control":"ADUANA","camp":"MESA","way_out":"SALIDA","mines":"MINAS","post":"NORTE"}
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

# Chapter 26 only had a sign for them: now they walk when the mission says so.
func _families() -> void:
	change_scene_to_file("res://scenes/CampaignChapter26.tscn")
	for i in 400:
		await process_frame
		if current_scene != null and current_scene.scene_file_path.contains("26") and is_instance_valid(current_scene.shell.native.mission_props):
			break
	var board = current_scene.shell.native
	current_scene.set_process(false)
	var from := Vector2i(-1,-1)
	for cell in board._marked:
		if board._marked[cell] == "FAMILIAS":
			from = cell
	_check(from.x >= 0 and board.mission_props.get_child_count() == 1,"the families are on the map")
	var people: Node3D = board.mission_props.get_child(0)
	_check(people.get_meta("mission_prop_cell") == from and people.get_meta("mission_prop_kind") == "civilians","where their sign is")
	var to: Vector2i = from
	for step in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
		if board.cells[from+step]["kind"] in ["road","plain"] and not board._saved_field["units"].any(func(unit): return unit["pos"] == from+step):
			to = from+step
			break
	var labels: Dictionary = board._marked.duplicate()
	labels.erase(from)
	labels[to] = "FAMILIAS"
	board.tell([])
	board.sync_board(board._saved_field.duplicate(true),"",Vector2i(-1,-1),{},{},labels,true,board._saved_faction,board._saved_sight,board._night)
	_check(to != from and board.MissionProps.moving(board.mission_props),"they set off for the next tile")
	for i in 400:
		await process_frame
		if not board.MissionProps.moving(board.mission_props):
			break
	people = board.mission_props.get_child(0)
	var goal: Vector3 = Terrain.world_at(to)
	_check(Vector2(people.position.x-goal.x,people.position.z-goal.z).length() < 0.05,"and they arrive")
