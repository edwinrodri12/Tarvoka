extends SceneTree

# From one chapter straight into the next: the victory offers it, the passage
# plays once over the mission already built, and the mission starts by itself.
const Journey = preload("res://tests/campaign_journey.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Cards = preload("res://scripts/core/CampaignCards.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Shell = preload("res://scripts/ui/CampaignBattleShell.gd")
const Interlude = preload("res://scripts/ui/CampaignInterlude.gd")
const Film = preload("res://scripts/ui/CampaignFilm3D.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Main = preload("res://scenes/Main.tscn")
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

func _slot(number: int) -> String:
	return "user://tarvoka_campaign_c%02d_v1.json" % number

func _photo(name: String) -> void:
	var folder := OS.get_environment("SHEET_OUT")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"/passage_"+name+".png")

func _run() -> void:
	if not Profile.begin([_slot(1),_slot(2),_slot(3),_slot(8),_slot(9)]):
		push_error("Requires an isolated external QA profile")
		quit(1)
		return
	for number in range(1,51):
		var card: Dictionary = Cards.card(number)
		check(not str(card.get("briefing","")).is_empty() and not str(card.get("objective","")).is_empty(),"card %d" % number)
		# Orders name units by their letter; each one is explained.
		var letters := Cards.letters(number,card.get("objective",""))
		for found in RegEx.create_from_string("(?:Con|con|junto a) ([A-Z])(?![\\p{L}])").search_all(card["objective"]):
			check(letters.contains(found.get_string(1)+": "),"letter %s in chapter %d" % [found.get_string(1),number])
		if number == 31:
			check(letters == "En el mapa · D: Dron de reconocimiento · R: Rastreador","letters of chapter 31 "+letters)
		if Cards.NEW_UNIT.has(number):
			check(not Roles.label(Cards.NEW_UNIT[number]).is_empty(),"unit %d" % number)
	# From the campaign map, the first chapter begins with its introduction.
	var main := Main.instantiate()
	root.add_child(main)
	current_scene = main
	await _settle()
	main._launch_story_chapter(1)
	await _settle(12)
	var screen := current_scene
	check(screen.shell.chapter == 1 and is_instance_valid(screen.shell.interlude),"introduction of chapter 1")
	check(not has_meta(Shell.ENTRANCE),"entrance used")
	var passage: Interlude = screen.shell.interlude
	var flight: bool = Film.possible(screen.shell.native)
	check(passage.shot == ("field" if flight else "command") and passage.filming() == flight and passage.size.is_equal_approx(screen.size),"covers the mission")
	check(passage.get_index() == screen.get_child_count()-1,"above everything")
	# Each tap ends the words or brings the next ones.
	for tap in passage._lines.size()*2 if flight else 2:
		check(passage.shot != "task","words to hear %d" % tap)
		passage.advance()
	check(passage.shot == "task" and passage.start_button.visible and not passage.filming(),"from the map to the task")
	passage.start_button.pressed.emit()
	await _settle()
	check(screen.shell.interlude == null and screen.mission["status"] == "active","chapter 1 running")
	check(not screen.shell.next_button.visible,"no next chapter before winning")
	# A finished chapter opens on its result and offers the next one.
	var won: Dictionary = Journey.exercise()
	check(FirstStore.save(won,FirstStore.DEFAULT_PATH) and Access.remember_c01(won),"victory kept")
	check(change_scene_to_file("res://scenes/CampaignChapter01.tscn") == OK,"open 1")
	await _settle(12)
	screen = current_scene
	check(screen.shell.interlude == null and screen.shell.next_button.visible,"next chapter offered")
	check(Rect2(Vector2.ZERO,screen.size).encloses(screen.shell.next_button.get_global_rect()),"button on screen")
	await _photo("win")
	screen.shell.next_button.pressed.emit()
	await _settle(12)
	screen = current_scene
	check(screen.shell.chapter == 2 and is_instance_valid(screen.shell.interlude),"straight into chapter 2")
	check(screen.shell.interlude.shot == "route","the route first")
	check(screen.mission.is_empty(),"nothing starts during the passage")
	await _photo("route")
	check(screen.shell.go_back(),"the back button skips it")
	await _settle()
	check(screen.shell.interlude == null and screen.mission.get("status") == "active","chapter 2 running")
	check(FileAccess.file_exists(_slot(2)),"chapter 2 saved")
	# Coming back to a mission under way: no story again, it simply resumes.
	var under_way: Dictionary = screen.mission.duplicate(true)
	Shell.announce(self,2)
	check(change_scene_to_file("res://scenes/CampaignChapter02.tscn") == OK,"open 2")
	await _settle(12)
	screen = current_scene
	check(screen.shell.interlude == null and screen.mission == under_way,"resumes without the story")
	# Opened by any other way, a chapter waits for the player as before.
	check(change_scene_to_file("res://scenes/CampaignChapter03.tscn") == OK,"open 3")
	await _settle(12)
	screen = current_scene
	check(screen.shell.interlude == null and screen.mission.is_empty(),"no surprise start")
	# Word left for one chapter never starts another.
	Shell.announce(self,9)
	check(change_scene_to_file("res://scenes/CampaignChapter03.tscn") == OK,"open 3 again")
	await _settle(12)
	check(current_scene.shell.interlude == null and not has_meta(Shell.ENTRANCE),"word for another chapter dropped")
	# The common field screen of the later chapters.
	# The recorded victories belong to the first edition of the maps.
	var edition: Variant = StoryMaps.edition
	StoryMaps.edition = StoryMaps.FIRST
	Journey.through_orders()
	StoryMaps.edition = edition
	Shell.announce(self,8)
	check(change_scene_to_file("res://scenes/CampaignChapter08.tscn") == OK,"open 8")
	await _settle(12)
	screen = current_scene
	if is_instance_valid(screen.shell.interlude):
		screen.shell.interlude.close()
		await _settle()
	screen.mission["status"] = "won"
	screen.shell.sync()
	check(screen.shell.next_button.visible,"field screen offers the next")
	screen.shell.next_button.pressed.emit()
	await _settle(12)
	check(current_scene.shell.chapter == 9 and is_instance_valid(current_scene.shell.interlude),"field screen opens chapter 9")
	current_scene.shell.interlude.skip_button.pressed.emit()
	await _settle()
	check(current_scene.mission.get("status") == "active","chapter 9 running")
	await _photo("nine")
	print("%s campaign passage: checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)