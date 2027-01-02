extends SceneTree

# Choosing the level of the story on the screen: on the campaign map, before the
# first order, in the middle of a mission and with one already saved.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Journey = preload("res://tests/campaign_journey.gd")
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")
const Difficulty = preload("res://scripts/core/Difficulty.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")

var checks := 0
var failures := 0

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL "+what)
		print("FAIL "+what)

func _settle(frames: int = 3) -> void:
	for index in range(frames):
		await process_frame

func _initialize() -> void:
	call_deferred("_run")

# As the finger does it.
func _press(picker: Control, level: String) -> void:
	picker.buttons[Difficulty.index(level)].pressed.emit()

func _mission(screen: Control) -> Dictionary:
	return screen.shell._mission.call()

func _open(number: int) -> Control:
	var screen: Control = load("res://scenes/CampaignChapter%02d.tscn" % number).instantiate()
	root.add_child(screen)
	await _settle(3)
	return screen

func _start(screen: Control) -> void:
	if screen.has_method("_begin"):
		screen._begin()
	elif screen.get("begin") is Button:
		screen.begin.pressed.emit()

func _map() -> void:
	var menu := Menu.new()
	root.add_child(menu)
	menu.show()
	await _settle(2)
	menu.focus_chapter(10)
	_check(menu.level_picker.level() == "" and menu.level_picker.note.text.contains("8 rondas"),"the map opens at the usual level: "+menu.level_picker.note.text)
	_press(menu.level_picker,"estratega")
	_check(Difficulty.preferred() == "estratega","the map remembers the level")
	_check(menu.level_picker.note.text.contains("5 rondas en lugar de 8") and menu.level_picker.note.text.contains("2 puntos más y remata"),"the map says what it means here: "+menu.level_picker.note.text)
	menu.focus_chapter(48)
	_check(menu.level_picker.level() == "estratega" and menu.level_picker.note.text.contains("6 rondas en lugar de 10"),"each chapter has its own figures: "+menu.level_picker.note.text)
	menu.focus_chapter(9)
	_check(menu.level_picker.note.text.contains("Resistes 6 rondas"),"holding out keeps its rounds: "+menu.level_picker.note.text)
	menu.free()
	var again := Menu.new()
	root.add_child(again)
	again.show()
	await _settle(2)
	_check(again.level_picker.level() == "estratega","it is still there when the menu is opened again")
	_press(again.level_picker,"")
	again.free()

func _in_mission() -> void:
	Difficulty.prefer("estratega")
	var screen: Control = await _open(10)
	_start(screen)
	await _settle(2)
	_check(Level.of(_mission(screen)) == "estratega","the mission begins at the level chosen")
	_check(screen.shell.status.text.contains("/5"),"and counts its rounds: "+screen.shell.status.text)
	var picker: Control = screen.shell.level_picker
	screen.shell.open_briefing()
	_check(screen.shell.level_box.is_visible_in_tree() and picker.level() == "estratega","the briefing shows the level")
	_press(picker,"veterano")
	await _settle(2)
	_check(Level.of(_mission(screen)) == "veterano" and not screen.shell.level_dialog.visible,"before the first order it changes at once")
	_check(Difficulty.preferred() == "veterano","and is remembered")
	screen._apply("end")
	await _settle(2)
	var played: Dictionary = _mission(screen).duplicate(true)
	var saved := FileAccess.get_file_as_bytes(screen.checkpoint_path)
	screen.shell.open_briefing()
	_press(picker,"recluta")
	await _settle(2)
	_check(screen.shell.level_dialog.visible and screen.shell.level_dialog.dialog_text.contains("Recluta"),"in the middle of the mission it asks first")
	_check(_mission(screen) == played,"asking changes nothing")
	screen.shell.level_dialog.get_cancel_button().pressed.emit()
	await _settle(2)
	_check(not screen.shell.level_dialog.visible and picker.level() == "veterano","going on playing keeps the level")
	_check(_mission(screen) == played and FileAccess.get_file_as_bytes(screen.checkpoint_path) == saved and Difficulty.preferred() == "veterano","and the mission")
	_press(picker,"recluta")
	await _settle(2)
	_check(screen.shell.go_back() and not screen.shell.level_dialog.visible,"Back closes the question")
	await _settle(2)
	_check(picker.level() == "veterano" and _mission(screen) == played,"and answers no")
	# Saved, and opened again with another level in mind.
	screen.free()
	Difficulty.prefer("estratega")
	screen = await _open(10)
	screen.shell.open_briefing()
	_check(not screen.shell.level_box.visible,"a saved mission does not offer a level it will not have")
	_start(screen)
	await _settle(2)
	screen.shell.open_briefing()
	_check(_mission(screen) == played and screen.shell.level_box.visible and screen.shell.level_picker.level() == "veterano","it goes on at its own level")
	_press(screen.shell.level_picker,"recluta")
	await _settle(2)
	screen.shell.level_dialog.get_ok_button().pressed.emit()
	await _settle(3)
	_check(Level.of(_mission(screen)) == "recluta" and _mission(screen)["turn"] == 1 and Level.untouched(_mission(screen)),"saying yes begins again at the new level")
	_check(Difficulty.preferred() == "recluta" and screen.shell.status.text.contains("/12"),"with its rounds: "+screen.shell.status.text)
	# Lost: the level is for the next try and nothing is asked.
	for guard in range(20):
		if _mission(screen)["status"] == "active":
			screen._apply("end")
	await _settle(2)
	_check(_mission(screen)["status"] == "lost","waiting loses")
	var lost: Dictionary = _mission(screen).duplicate(true)
	screen.shell.open_briefing()
	_press(screen.shell.level_picker,"")
	await _settle(2)
	_check(not screen.shell.level_dialog.visible and _mission(screen) == lost and Difficulty.preferred() == "","after losing, the level is for the next try")
	screen.free()

# Every kind of mission screen: the first chapters, the field ones and the rest.
func _everywhere() -> void:
	for number in range(1,30):
		var chapter := "C%02d" % number
		for level in ["estratega","recluta"]:
			for name in DirAccess.get_files_at("user://"):
				if name.begins_with("tarvoka_campaign_c%02d_v1.json" % number):
					DirAccess.remove_absolute("user://"+name)
			Difficulty.prefer(level)
			var screen: Control = await _open(number)
			_start(screen)
			await _settle(2)
			var mission: Dictionary = _mission(screen)
			_check(not mission.is_empty() and Level.of(mission) == level,"%s begins at %s: %s" % [chapter,level,Level.of(mission) if not mission.is_empty() else "nothing"])
			screen.shell.open_briefing()
			await _settle(1)
			_check(screen.shell.level_box.is_visible_in_tree() and screen.shell.level_picker.level() == level,"%s shows %s" % [chapter,level])
			if number > 1 and Level.ROUNDS[chapter] != Level.rounds(level,chapter):
				_check(screen.shell.status.text.contains(str(Level.rounds(level,chapter))),"%s counts %d rounds: %s" % [chapter,Level.rounds(level,chapter),screen.shell.status.text])
			var place: Rect2 = screen.shell.level_box.get_global_rect()
			_check(screen.shell.get_global_rect().encloses(place),"%s level stays on the screen" % chapter)
			screen.free()
			await _settle(1)

func _run() -> void:
	_check(Storage.begin("campaign_level_picker"),"isolated profile")
	root.content_scale_size = Vector2i(1280,720)
	root.size = Vector2i(1280,720)
	Maps.edition = Maps.FIRST # The journey is written for the first map.
	Journey.through_orders()
	Maps.edition = Maps.LATEST
	_check(Access.can_start_scenario(29),"the campaign is open up to chapter 29")
	await _map()
	await _in_mission()
	await _everywhere()
	var slots: Array = []
	for name in DirAccess.get_files_at("user://"):
		slots.append("user://"+name.trim_suffix(".bak").trim_suffix(".tmp"))
	_check(Storage.finish(slots),"profile restored")
	print("%s campaign level picker: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures > 0 else 0)