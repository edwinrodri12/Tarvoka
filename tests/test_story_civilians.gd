extends SceneTree

# The lorry of chapter 4 and the families of chapter 5: their models, the way
# they take over the map and that the mission knows nothing of all this.
const Props = preload("res://scripts/ui/CampaignPublicProps3D.gd")
const Civil = preload("res://scripts/ui/CivilianModels3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")
const Groups = preload("res://scripts/core/CampaignCivilianEscort.gd")
var checks := 0
var failures := 0
var heard: Array = []

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("STORY CIVILIANS: "+what)

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	load("res://scripts/ui/BattleViewMode.gd").play_as_player()
	root.size = Vector2i(1544,720)
	_models()
	_ways()
	for edition in [Maps.FIRST,Maps.LATEST]:
		Maps.edition = edition
		await _lorry()
		await _families()
	await _saving_battery()
	print("PASS story civilians: %d checks" % checks if failures == 0 else "FAIL story civilians: %d of %d" % [failures,checks])
	quit(0 if failures == 0 else 1)

# --- the models --------------------------------------------------------------

func _models() -> void:
	var paints := {}
	for model: Node3D in [Civil.lorry(),Civil.people(0),Civil.people(1)]:
		var what: String = model.name
		var box := AABB()
		var faces := 0
		for piece: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			paints[piece.material_override] = true
			var arrays: Array = piece.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			faces += indices.size()/3
			var wrong := 0
			for i in range(0,indices.size(),3):
				var a: Vector3 = points[indices[i]]
				var out: Vector3 = (points[indices[i+2]]-a).cross(points[indices[i+1]]-a)
				if out.dot(normals[indices[i]]+normals[indices[i+1]]+normals[indices[i+2]]) < 0.0:
					wrong += 1
			_check(wrong == 0,"%s %s has %d faces inside out" % [what,piece.name,wrong])
			_check(Array(normals).all(func(n): return absf(n.length()-1.0) < 0.01),"%s %s has whole normals" % [what,piece.name])
			var at := Transform3D.IDENTITY
			var up: Node3D = piece
			while up != null:
				at = up.transform*at
				up = up.get_parent()
			for point in points:
				box = AABB(at*point,Vector3.ZERO) if box == AABB() else box.expand(at*point)
		_check(faces > 3000 and faces < 13000,"%s has %d triangles" % [what,faces])
		_check(absf(box.position.y) < 0.02,"%s stands on the ground: %.3f" % [what,box.position.y])
		_check(maxf(box.size.x,box.size.z) < Terrain.CELL*1.12 and minf(box.size.x,box.size.z) < 1.3,"%s fits in its tile: %s" % [what,box])
		_check(box.size.y > 1.2 and box.size.y < 2.1,"%s is no taller than a soldier: %.2f" % [what,box.size.y])
		model.free()
	_check(paints.size() == 1,"everything shares one paint")
	var paint: StandardMaterial3D = paints.keys()[0]
	_check(paint.vertex_color_use_as_albedo and paint.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,"a plain one, with the colours in the vertices")
	var one: Node3D = Civil.people(0)
	var two: Node3D = Civil.people(1)
	var three: Node3D = Civil.people(2)
	for name in ["Hombre","Mujer","Nina"]:
		var body: String = name+"/Cuerpo"
		_check(one.get_node(body).mesh != two.get_node(body).mesh and one.get_node(body).mesh == three.get_node(body).mesh,name+" is somebody else in the other family, and made once")
	# On the march one foot stays where it was put down while the other passes.
	for i in Civil.PEOPLE.size():
		var name: String = Civil.PEOPLE[i]["name"]
		var tall: float = Civil.PEOPLE[i]["tall"]
		var slide := 0.0
		var sunk := 0.0
		var lifted := 0.0
		for step in 60:
			var feet: Array = []
			for done in [step*0.05,step*0.05+0.01]:
				Civil.pose(one,done,1.0)
				feet.append([-1,1].map(func(side):
					var leg: Node3D = one.get_node("%s/Pierna%d" % [name,side])
					return one.get_node(name).position+(leg.position+leg.basis*Vector3(0,-Civil.HIP,0))*tall))
			var side: int = 0 if feet[0][0].y+feet[1][0].y < feet[0][1].y+feet[1][1].y else 1
			sunk = maxf(sunk,absf(feet[0][side].y))
			lifted = maxf(lifted,feet[0][1-side].y)
			var back: float = feet[1][side].z-feet[0][side].z
			if back > 0.0: # Otherwise they are just changing over.
				slide += absf(back-0.01)/60.0
		_check(slide < 0.0005 and sunk < 0.004,"%s neither slides nor sinks: %.5f %.4f" % [name,slide,sunk])
		_check(lifted > 0.03 and lifted < 0.12,"%s lifts the other foot: %.3f" % [name,lifted])
		Civil.pose(one,2.0,0.0)
		_check(absf(one.get_node(name).position.y) < 0.0001 and one.get_node(name).get_children().all(func(piece): return piece.rotation.is_zero_approx()),name+" stands straight when it stops")
	for model in [one,two,three]:
		model.free()
	var lorry: Node3D = Civil.lorry()
	Civil.pose(lorry,Civil.WHEEL*0.5,1.0)
	for wheel in lorry.get_children():
		if wheel.name.begins_with("Rueda"):
			# The top of a wheel goes forward, to -Z, on both sides.
			var top: Vector3 = wheel.basis*(Basis(Vector3.UP,0.0 if wheel.position.x > 0.0 else PI).inverse()*Vector3.UP)
			_check(top.z < -0.4,"%s rolls forward: %s" % [wheel.name,top])
	lorry.free()

# --- the way -----------------------------------------------------------------

func _tiles(rows: Array) -> Dictionary:
	var kinds := {".":"plain","=":"road","F":"forest","~":"water","?":"plain"}
	var cells := {}
	for y in rows.size():
		for x in rows[y].length():
			cells[Vector2i(x,y)] = {"kind":kinds[rows[y][x]],"visible":rows[y][x] != "?","seen":true}
	return cells

func _ways() -> void:
	var cells: Dictionary = _tiles(["..=.","F==.","~.?."])
	for row in [
		[Vector2i(0,0),Vector2i(1,0),[],[Vector2i(0,0),Vector2i(1,0)],"the next tile"],
		[Vector2i(0,0),Vector2i(2,0),[],[Vector2i(0,0),Vector2i(1,0),Vector2i(2,0)],"two in a row"],
		[Vector2i(0,0),Vector2i(2,0),[Vector2i(1,0)],[],"somebody in between"],
		[Vector2i(1,0),Vector2i(2,1),[],[Vector2i(1,0),Vector2i(2,0),Vector2i(2,1)],"round a corner"],
		[Vector2i(1,0),Vector2i(2,1),[Vector2i(2,0)],[Vector2i(1,0),Vector2i(1,1),Vector2i(2,1)],"round the other one"],
		[Vector2i(3,0),Vector2i(2,1),[],[Vector2i(3,0),Vector2i(2,0),Vector2i(2,1)],"along the road rather than over the grass"],
		[Vector2i(0,0),Vector2i(1,1),[Vector2i(1,0)],[],"a wood is not crossed in one go"],
		[Vector2i(0,0),Vector2i(0,1),[],[Vector2i(0,0),Vector2i(0,1)],"but one may stop in it"],
		[Vector2i(1,2),Vector2i(0,2),[],[],"not into the water"],
		[Vector2i(1,2),Vector2i(2,2),[],[],"not out of sight"],
		[Vector2i(1,2),Vector2i(3,2),[],[],"nor through where nobody sees"],
		[Vector2i(0,0),Vector2i(3,0),[],[],"three tiles is no order of an escort"],
		[Vector2i(0,0),Vector2i(0,0),[],[],"nowhere"],
		[Vector2i(0,0),Vector2i(-1,0),[],[],"off the map"]]:
		_check(Array(Props.route(cells,row[0],row[1],row[2])) == row[3],row[4])

# --- the missions ------------------------------------------------------------

func _open(number: int) -> Control:
	var screen: Control = load("res://scenes/CampaignChapter%02d.tscn" % number).instantiate()
	screen.checkpoint_path = "user://tarvoka_campaign_c%02d_test_civilians.json" % number
	screen.completion_path = "user://tarvoka_campaign_c%02d_test_civilians_archive.json" % number
	root.add_child(screen)
	await process_frame
	screen.board.use_native_3d = true
	screen.mission = screen.Mission.start()
	screen._refresh()
	if screen.shell.briefing_open():
		screen.shell.toggle_briefing()
	screen.board.native_board.actions._sfx.cue_requested.connect(func(cue): heard.append(cue))
	return screen

func _do(screen: Control, method: String, args: Array) -> void:
	heard.clear()
	Tape.begin()
	_check(screen._apply(screen.Mission.callv(method,[screen.mission]+args)),"%s %s" % [method,args])

func _of(native: Control, id: String) -> Node3D:
	for prop in native.mission_props.get_children():
		if prop.get_meta("mission_prop_id") == id:
			return prop
	return null

func _spot(native: Control, cell: Vector2i) -> Vector3:
	return Terrain.world_at(cell)+Vector3.UP*Terrain.model_surface_y(native.cells,cell)

# Follows whoever has just been sent from one tile to another. The clock is
# moved by hand: nothing here depends on how fast the computer draws.
func _follow(screen: Control, id: String, from: Vector2i, to: Vector2i, stays: bool) -> void:
	var native: Control = screen.board.native_board
	var what := "%s from %s to %s" % [id,from,to]
	var state: Dictionary = screen.mission.duplicate(true)
	var prop: Node3D = _of(native,id)
	_check(prop != null and Props.moving(native.mission_props) and native.showing(),what+" is seen leaving")
	if prop == null:
		return
	var model: Node3D = prop.get_child(0)
	_check(prop.position.distance_to(_spot(native,from)) < 0.001,what+" starts where it was")
	var steps: int = absi(to.x-from.x)+absi(to.y-from.y)
	var last: Vector3 = prop.position
	var longest := 0.0
	var gone := 0.0
	var time := 0.0
	var off := 0.0
	var lost := false
	while Props.moving(native.mission_props) and time < 5.0:
		native._present(0.02)
		time += 0.02
		if not is_instance_valid(prop):
			break
		var step: Vector3 = prop.position-last
		longest = maxf(longest,step.length())
		gone += step.length()
		if step.length() > 0.02 and time > Props.SPEED_UP and time < Props.TILE_SECONDS[prop.get_meta("mission_prop_kind")]*steps:
			off = maxf(off,(model.basis*Vector3.FORWARD).angle_to(Vector3(step.x,0,step.z)))
		last = prop.position
		var near := Vector2i(roundi(last.x/Terrain.CELL),roundi(last.z/Terrain.CELL))
		lost = lost or not native.cells[near]["visible"] or native.cells[near]["kind"] == "water"
	_check(time > 0.5 and time < 2.0,what+" takes %.2f s" % time)
	_check(longest < 0.15,what+" goes little by little: %.3f" % longest)
	_check(gone > Terrain.CELL*(0.75*steps) and gone < Terrain.CELL*steps+0.1,what+" covers %.2f" % gone)
	_check(not lost,what+" never leaves the ground in sight")
	_check(off < 0.35,what+" looks where it goes: %.2f" % off)
	_check(is_instance_valid(prop) == stays,what+(" stays there" if stays else " leaves the map"))
	if stays:
		_check(prop.position.distance_to(_spot(native,to)) < 0.001 and not prop.get_meta("mission_motion_active"),what+" arrives")
		var heading: Vector2i = prop.get_meta("mission_prop_heading")
		_check((model.basis*Vector3.FORWARD).angle_to(Vector3(heading.x,0,heading.y)) < 0.01,what+" rests facing its way")
		for piece in model.find_children("Pierna*","MeshInstance3D",true,false):
			_check(piece.rotation.is_zero_approx(),what+" stands straight")
	_check(screen.mission == state,what+" changes nothing of the mission")

func _still(screen: Control, id: String, cell: Vector2i, heading: Vector2i, why: String) -> void:
	var native: Control = screen.board.native_board
	var prop: Node3D = _of(native,id)
	_check(prop != null and not Props.moving(native.mission_props) and prop.position.distance_to(_spot(native,cell)) < 0.001,"%s is at %s %s" % [id,cell,why])
	_check(prop != null and prop.get_meta("mission_prop_heading") == heading,"%s looks to %s %s" % [id,heading,why])

# A mission that opens, or that is resumed: nobody is on the way.
func _present(screen: Control, state: Dictionary) -> void:
	screen.mission = state
	screen._refresh()

func _lorry() -> void:
	var by: Vector2i = Vector2i.ZERO if Maps.edition == Maps.FIRST else Maps.ORIGIN
	var screen: Control = await _open(4)
	var id := "C04_CONVOY"
	var at: Vector2i = Vector2i(7,4)+by
	_still(screen,id,at,Vector2i.LEFT,"as the mission opens, towards the way out")
	for row in [["move",["C04_P1",Vector2i(3,3)+by]],["inspect",["C04_P1","truck"]],["move",["C04_G2",Vector2i(5,2)+by]],["move",["C04_G1",Vector2i(3,5)+by]],["end_turn",[]],
		["move",["C04_P1",Vector2i(6,3)+by]],["move",["C04_G2",Vector2i(7,3)+by]],["inspect",["C04_P1","last_signal"]],["inspect",["C04_G2","record"]],["end_turn",[]],
		["move",["C04_P1",Vector2i(6,2)+by]]]:
		_do(screen,row[0],row[1])
	_still(screen,id,at,Vector2i.LEFT,"while the others move")
	var way: Array = [[Vector2i(6,4),Vector2i(6,3)],[Vector2i(6,4),Vector2i(5,3)],[Vector2i(6,3),Vector2i(4,3)],[Vector2i(4,2),Vector2i(3,2)],[Vector2i(3,3),Vector2i(2,3)],[Vector2i(2,4),Vector2i(1,4)]]
	var halfway := {}
	for i in way.size():
		if i > 0:
			_do(screen,"end_turn",[])
		if screen.mission["field"]["units"][2]["pos"] != way[i][0]+by:
			_do(screen,"move",["C04_G2",way[i][0]+by])
		_do(screen,"escort",["C04_G2",way[i][1]+by])
		_check("engine_wheeled" in heard,"its engine is heard")
		_check(screen.board.native_board.mission_props.get_meta("mission_prop_count") == screen.view["obstructions"].size()+1,"there is only one lorry")
		if i == way.size()-1:
			_check(screen.mission["status"] == "completed" and screen.shell.veil.visible and screen.shell.side.modulate.a == 0.0,"the report waits until it is safe")
		if i == 1:
			# The next order comes before it arrives: it is already there.
			var arriving: Vector2i = _of(screen.board.native_board,id).get_meta("mission_prop_heading")
			_do(screen,"end_turn",[])
			_still(screen,id,way[i][1]+by,arriving,"when the round ends")
			halfway = screen.mission.duplicate(true)
		else:
			_follow(screen,id,at,way[i][1]+by,true)
		at = way[i][1]+by
	for i in 40:
		await process_frame
	_check(not screen.shell.veil.visible,"and then it is shown")
	_present(screen,screen.Mission.start())
	_still(screen,id,Vector2i(7,4)+by,Vector2i.LEFT,"when the mission begins again")
	_present(screen,halfway)
	_still(screen,id,Vector2i(5,3)+by,Vector2i.LEFT,"when it is resumed")
	screen.free()

func _families() -> void:
	var by: Vector2i = Vector2i.ZERO if Maps.edition == Maps.FIRST else Maps.ORIGIN
	var screen: Control = await _open(5)
	var native: Control = screen.board.native_board
	var first: String = Groups.IDS[0]
	var second: String = Groups.IDS[1]
	for row in [[first,Vector2i(3,3)],[second,Vector2i(3,5)]]:
		_still(screen,row[0],row[1]+by,Vector2i.LEFT,"as the mission opens")
	for row in [["move",["C05_N",Vector2i(4,2)+by]],["capture",["C05_N","north"]],["move",["C05_S",Vector2i(4,6)+by]],["capture",["C05_S","south"]],["choose_route",["road"]]]:
		_do(screen,row[0],row[1])
	_do(screen,"escort",[first,"C05_G",Vector2i(2,4)+by])
	_follow(screen,first,Vector2i(3,3)+by,Vector2i(2,4)+by,true)
	native.actions._sfx.advance(0.05)
	_check(heard.any(func(cue): return cue.begins_with("step_")),"their steps are heard: %s" % [heard])
	_do(screen,"escort",[second,"C05_R",Vector2i(3,4)+by])
	_still(screen,first,Vector2i(2,4)+by,Vector2i.LEFT,"while the others walk") if not Props.moving(native.mission_props) else null
	_follow(screen,second,Vector2i(3,5)+by,Vector2i(3,4)+by,true)
	_check(_of(native,second).get_meta("mission_prop_heading") == Vector2i.LEFT,"they turn to the way out")
	_do(screen,"end_turn",[])
	_do(screen,"escort",[first,"C05_G",Vector2i(1,4)+by])
	_check(native.mission_props.get_meta("mission_prop_count") == screen.view["obstructions"].size()+1,"only those who are still on the map count")
	_follow(screen,first,Vector2i(2,4)+by,Vector2i(1,4)+by,false)
	_check(_of(native,first) == null and _of(native,second) != null,"one family is safe")
	_do(screen,"move",["C05_R",Vector2i(3,5)+by])
	_check(_of(native,first) == null and not Props.moving(native.mission_props),"and does not come back")
	_do(screen,"escort",[second,"C05_R",Vector2i(2,4)+by])
	_follow(screen,second,Vector2i(3,4)+by,Vector2i(2,4)+by,true)
	_do(screen,"end_turn",[])
	_do(screen,"move",["C05_R",Vector2i(2,5)+by])
	_do(screen,"escort",[second,"C05_R",Vector2i(1,4)+by])
	_check(screen.mission["status"] == "completed" and screen.shell.veil.visible,"the report waits until everybody is safe")
	_follow(screen,second,Vector2i(2,4)+by,Vector2i(1,4)+by,false)
	screen.free()

func _saving_battery() -> void:
	var by: Vector2i = Maps.ORIGIN
	var screen: Control = await _open(5)
	var native: Control = screen.board.native_board
	native.apply_graphics(true)
	screen._refresh()
	for row in [["move",["C05_N",Vector2i(4,2)+by]],["capture",["C05_N","north"]],["move",["C05_S",Vector2i(4,6)+by]],["capture",["C05_S","south"]],["choose_route",["road"]],
		["escort",[Groups.IDS[0],"C05_G",Vector2i(2,4)+by]]]:
		_do(screen,row[0],row[1])
	_check(_of(native,Groups.IDS[0]).get_node("Evacuados").get_child_count() == 3,"the same people as ever")
	_still(screen,Groups.IDS[0],Vector2i(2,4)+by,Vector2i.LEFT,"at once, to save battery")
	screen.free()