extends SceneTree

# The flight over the map before a mission (CampaignFilm3D): it is shown over
# the board that is going to be played, and leaves it exactly as it was.
const Shell = preload("res://scripts/ui/CampaignBattleShell.gd")
const Interlude = preload("res://scripts/ui/CampaignInterlude.gd")
const Cards = preload("res://scripts/core/CampaignCards.gd")
const Film = preload("res://scripts/ui/CampaignFilm3D.gd")
const Language = preload("res://scripts/lang/Language.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL "+what)

func _settle(frames: int = 8) -> void:
	for frame in frames:
		await process_frame

# All that the film touches.
func _look(board: Control) -> Dictionary:
	var camera: Camera3D = board.camera
	var env: Environment = (board.preview.get_node("CampaignWorld") as WorldEnvironment).environment
	var units := {}
	for node in board.scene.get_children():
		if str(node.name).begins_with("Unidad3D_"):
			units[str(node.name)] = [node.transform,node.visible]
	for node in board.landmarks.get_children():
		units[str(node.name)] = [node.transform,node.visible]
	return {"projection":camera.projection,"camera":camera.transform,"size":camera.size,"scene":board.scene.transform,
		"sky":env.background_color,"fog":env.fog_enabled,"units":units,"children":board.scene.get_child_count(),
		"cues":board.actions.motion_effects.size(),"field":board._saved_field.duplicate(true)}

func _same(before: Dictionary, after: Dictionary, what: String) -> void:
	for key in before:
		if key == "units":
			for unit in before.units:
				var moved: bool = not before.units[unit][0].is_equal_approx(after.units.get(unit,[Transform3D(),false])[0])
				check(not moved and after.units.has(unit) and before.units[unit][1] == after.units[unit][1],"%s: %s where it was" % [what,unit])
		elif key == "camera" or key == "scene":
			check(before[key].is_equal_approx(after[key]),"%s: %s" % [what,key])
		else:
			check(before[key] == after[key],"%s: %s" % [what,key])

# The country around the map: its sea is never white, and the haze of the
# distance lies over all of it instead of under the plain.
func _beyond(board: Control, number: int) -> void:
	var land: Node3D = board.scene.get_node_or_null("TierraDeAlrededor")
	if land == null:
		check(board.scene.has_meta("fog_of_war") or number == 17,"land around %d" % number)
		return
	var sheets: Array = land.get_children()
	var air: MeshInstance3D = sheets.pop_back()
	var haze: float = (air.mesh as ArrayMesh).get_aabb().position.y
	for sheet: MeshInstance3D in sheets:
		var arrays: Array = sheet.mesh.surface_get_arrays(0)
		var tint: Color = arrays[Mesh.ARRAY_COLOR][0]
		check(tint.get_luminance() < 0.9,"colour of the land around %d" % number)
		check(haze > sheet.mesh.get_aabb().end.y,"haze over the land around %d" % number)

func _open(number: int) -> Control:
	check(change_scene_to_file("res://scenes/CampaignChapter%02d.tscn" % number) == OK,"open %d" % number)
	for frame in 120:
		await process_frame
		if current_scene != null and is_instance_valid(current_scene.shell.native.scene):
			break
	await _settle(6)
	return current_scene

func _run() -> void:
	var slots: Array[String] = []
	for number in range(1,51):
		slots.append("user://tarvoka_campaign_c%02d_v1.json" % number)
	if not Profile.begin(slots):
		push_error("Requires an isolated external QA profile")
		quit(1)
		return
	# As the player opens them: in 3D.
	load("res://scripts/ui/BattleViewMode.gd").play_as_player()
	# A plain map, one with fog of war, a city with something that flies, a river.
	for number in [1,7,17,22,30]:
		var screen := await _open(number)
		var board: Control = screen.shell.native
		check(Film.possible(board),"something to see in %d" % number)
		var before := _look(board)
		var mission: Dictionary = screen.mission.duplicate(true)
		var passage := Interlude.new(number,board)
		screen.add_child(passage)
		await _settle(2)
		if passage.shot == "route":
			passage._next()
		check(passage.shot == "field" and passage.filming(),"flight in %d" % number)
		var film: Film = passage._film
		check(board.camera.projection == Camera3D.PROJECTION_PERSPECTIVE and not board.actions.motion_effects.is_empty(),"seen from the ground in %d" % number)
		var parts := 0.0
		for take in film.takes:
			parts += take["part"]
		check(is_equal_approx(parts,1.0),"the takes fill the film of %d" % number)
		check(passage._flight >= passage._lines[-1]["done"],"time to read in %d" % number)
		var said := ""
		for line in passage._lines:
			check(line["text"].length() <= 210,"lines that fit in %d" % number)
			said += line["text"]
		check(said.replace(" ","") == Interlude._spoken(Cards.card(number)["briefing"]).replace(" ","").replace("\n",""),"the whole briefing in %d" % number)
		_beyond(board,number)
		# The camera never goes underground nor too near of what it looks at.
		for i in 41:
			film.show_at(passage._flight*i/40.0)
			var eye: Vector3 = board.camera.position
			check(eye.y > 2.5 and eye.is_finite(),"camera over the land in %d" % number)
			# What the mission names has its front towards the camera of the take.
			for piece: Node3D in board.landmarks.get_children():
				check((piece.basis.z*Vector3(1,0,1)).dot(board.camera.basis.z*Vector3(1,0,1)) > 0.0,"%s faces the camera in %d" % [piece.name,number])
		await _settle(3)
		if number == 1:
			# To the end by itself.
			passage._clock = passage._flight+1.0
			await _settle(3)
			check(passage.shot == "task","goes on alone")
		elif number == 17:
			passage._next()
		passage.close()
		await _settle(4)
		check(not film.alive() and board.scene.get_node_or_null("TierraDeAlrededor") == null,"nothing left in %d" % number)
		_same(before,_look(board),"chapter %d" % number)
		check(screen.mission == mission,"the mission of %d untouched" % number)
	# The map is built again below the film: it ends instead of failing.
	var rebuilt := await _open(5)
	var again := Interlude.new(5,rebuilt.shell.native)
	rebuilt.add_child(again)
	await _settle(2)
	again._next()
	rebuilt.shell.native.scene = Node3D.new()
	await _settle(3)
	check(again.shot == "task","goes on without its map")
	again.close()
	# To save battery the commander speaks from a card.
	var saving := await _open(12)
	saving.shell.native._battery_saver = true
	check(not Film.possible(saving.shell.native),"battery saver")
	for board in [saving.shell.native,null]:
		var card := Interlude.new(12,board)
		saving.add_child(card)
		card._next()
		check(card.shot == "command" and not card.filming(),"told from a card")
		card.close()
		await _settle(2)
	# In another language, by whole sentences as well.
	Language.choose("en")
	var english := Interlude.new(3)
	english._speech(Interlude._spoken(Cards.card(3)["briefing"]))
	check(english._lines[0]["text"].begins_with("Violet Syndicate") or english._lines[0]["text"].begins_with("The Violet Syndicate"),"in English: "+english._lines[0]["text"])
	english.free()
	print("%s campaign film: checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)