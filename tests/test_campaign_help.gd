extends SceneTree

# Two defeats in a mission let the story go on: the mission stays pending and
# earns nothing, and every later chapter can be played and won without it.
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Help = preload("res://scripts/core/CampaignHelp.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Shell = preload("res://scripts/ui/CampaignBattleShell.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Routes = preload("res://tests/campaign_operation_routes.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
var failures := 0
var checks := 0
var finished := false

func _initialize() -> void:
	call_deferred("_start")

func check(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL "+what)
		print("FAIL "+what)

func _settle(frames: int = 12) -> void:
	for frame in frames:
		await process_frame

func _photo(name: String) -> void:
	var folder := OS.get_environment("SHEET_OUT")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"/help_"+name+".png")

func _start() -> void:
	if not Profile.begin([Help.DEFAULT_PATH,"user://tarvoka_campaign_c08_v1.json","user://tarvoka_campaign_c31_v1.json"]):
		push_error("Requires an isolated external QA profile")
		quit(1)
		return
	await _run()
	check(finished,"the test reaches its end")
	print("%s campaign help: checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)

func _open(number: int) -> Control:
	check(change_scene_to_file("res://scenes/CampaignChapter%02d.tscn" % number) == OK,"open %d" % number)
	await _settle()
	return current_scene

# Doing nothing loses the mission, round after round.
func _lose(screen: Control, number: int) -> void:
	for _round in range(40):
		if screen.mission.get("status") != "active":
			break
		screen._apply(screen.briefing["choices"].keys()[0] if screen.mission_rules.choice_pending(screen.mission) else "end")
		await _settle(2)
	check(screen.mission.get("status") == "lost","chapter %d is lost by waiting" % number)

func _run() -> void:
	# The file: nothing without defeats, and damaged data opens nothing.
	check(not Help.pass_over(8) and not Help.passed(8),"no way on without defeats")
	for text in ["","[]","{\"passed\":[8]}","{\"passed\":8,\"defeats\":[1]}","{\"passed\":[8],\"defeats\":{\"8\":1}}","{\"passed\":[\"8\",50,0,-1],\"defeats\":{\"50\":9,\"0\":9,\"x\":9}}"]:
		var file := FileAccess.open(Help.DEFAULT_PATH,FileAccess.WRITE)
		file.store_string(text)
		file.close()
		Help.reload()
		check(not Help.passed(8) and not Help.passed(50) and not Help.passed(0) and not Access.can_start_c09(),"stray file: "+text)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Help.DEFAULT_PATH))
	Help.reload()
	for number in [7,30]:
		for _time in Help.DEFEATS:
			Help.defeat(number)
		check(Help.offers(number) and Help.pass_over(number),"chapter %d passed" % number)
	Help.reload()
	check(Help.passed(7) and Help.passed(30) and Help.defeats(7) == Help.DEFEATS,"kept in the file")
	# Two real missions lost twice on their screens.
	for number in [8,31]:
		check(not _can(number+1),"chapter %d still closed" % (number+1))
		var screen: Control = await _open(number)
		screen._begin()
		await _settle(4)
		check(screen.mission.get("status") == "active","chapter %d opens after the one passed over" % number)
		await _lose(screen,number)
		check(Help.defeats(number) == 1 and not screen.shell.next_button.visible,"chapter %d: the first defeat only lets you repeat" % number)
		screen.shell.sync()
		check(Help.defeats(number) == 1,"a refresh is not another defeat")
		# Opening a lost mission again is not another defeat either.
		screen = await _open(number)
		screen._begin()
		await _settle(4)
		check(screen.mission.get("status") == "lost" and Help.defeats(number) == 1,"chapter %d: reading the defeat does not count" % number)
		screen._restart()
		await _settle(4)
		await _lose(screen,number)
		var button: Button = screen.shell.next_button
		check(Help.defeats(number) == 2 and button.visible and button.text.begins_with("SEGUIR CON LA HISTORIA"),"chapter %d: the story may go on" % number)
		check(Rect2(Vector2.ZERO,screen.size).encloses(button.get_global_rect()),"button on screen")
		check(button.get_combined_minimum_size().x <= button.size.x+0.5,"text fits")
		check(not _can(number+1),"nothing opens until it is pressed")
		await _photo("c%02d" % number)
		button.pressed.emit()
		await _settle()
		check(current_scene.shell.chapter == number+1,"straight into chapter %d" % (number+1))
		check(_can(number+1) and not _can(number+2),"only the next one opens")
		if is_instance_valid(current_scene.shell.interlude):
			current_scene.shell.interlude.close()
			await _settle()
		check(current_scene.mission.get("status") == "active","chapter %d running" % (number+1))
	# The map shows it as pending and grants nothing.
	var progress: Dictionary = Access.progress_snapshot()
	check(progress["completed"].is_empty() and progress["earned"].is_empty() and progress["earned_profiles"].is_empty(),"no reward")
	for number in [8,9,31,32]:
		check(progress["status"][number] == "available","chapter %d available on the map" % number)
	check(progress["status"][10] == "locked" and progress["status"][33] == "locked","the rest still closed")
	var menu := Menu.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	current_scene.queue_free()
	root.add_child(menu)
	await _settle()
	menu.focus_chapter(8)
	check(menu._status.text == "PENDIENTE · PUEDES REPETIRLA" and not menu._play.disabled,"pending on the map: "+menu._status.text)
	menu.focus_chapter(9)
	check(menu._status.text == "DISPONIBLE","next one available")
	await _photo("map")
	menu.queue_free()
	# Every later operation is won with an empty history too.
	Maps.edition = Maps.LATEST
	var history: Dictionary = Ledger.snapshot(49)["chapters"]
	for number in range(30,51):
		for records in [{},history]:
			var rules: Object = Catalog.mission(number)
			var state: Dictionary = rules.begin(records)
			var by: Vector2i = Maps.origin(state)
			for order in Routes.ROUTES[number]:
				var parts: PackedStringArray = order.split(":")
				if parts.size() >= 3 and parts[parts.size()-1].is_valid_int():
					parts[parts.size()-2] = str(parts[parts.size()-2].to_int()+by.x)
					parts[parts.size()-1] = str(parts[parts.size()-1].to_int()+by.y)
				var result: Dictionary = rules.act(state,":".join(parts))
				if not result["valid"]:
					break
				state = result["state"]
			check(state["status"] != "lost" and rules.decode(rules.encode(state)) == state,"chapter %d plays without the history" % number)
			if state["status"] != "won":
				print("chapter %d with %d records: %s at round %d" % [number,records.size(),state["status"],state["turn"]])
	finished = true

func _can(number: int) -> bool:
	return Access.can_start_c09() if number == 9 else (Access.can_start_c10() if number == 10 else Access.can_start_scenario(number))