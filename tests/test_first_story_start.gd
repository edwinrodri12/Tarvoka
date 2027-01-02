extends SceneTree
# Whoever begins the story sees how it all started, once and before the mission.
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
var failed := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("FAIL "+what)

func _settle() -> void:
	for i in 4:
		await process_frame

func _run() -> void:
	_check(not ViewMode.prologue_pending(),"scripts that drive the game are not stopped by it")
	ViewMode.play_as_player()
	_check(ViewMode.prologue_pending(),"a new player has not seen it")
	var menu: Menu = Menu.new()
	root.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.show()
	await _settle()
	var played: Array = []
	menu.play_chapter_requested.connect(func(chapter): played.append(chapter))
	menu.focus_chapter(1)
	menu._launch_selected()
	await _settle()
	_check(menu.prologue_is_open() and not menu._mission_briefing.visible,"the prologue comes first")
	_check(not menu._chapter_content.visible and played.is_empty(),"nothing has begun yet")
	menu._prologue._show_page(menu._prologue.PAGES.size()-1,false)
	_check(menu._prologue._next.text == "A LA MISIÓN","its last button says where it leads")
	menu._prologue._skip.pressed.emit()
	await _settle()
	_check(not menu.prologue_is_open() and menu._mission_briefing.visible,"skipping it leads to the mission")
	menu._briefing_to_chapters()
	menu._launch_selected()
	await _settle()
	_check(not menu.prologue_is_open() and menu._mission_briefing.visible,"the second time the mission opens at once")
	menu._briefing_to_chapters()
	ViewMode.reload()
	_check(not ViewMode.prologue_pending() and ViewMode.full_screen(),"it is remembered with the other settings")
	# Asked for from the map, it goes back to the map.
	menu.open_prologue()
	menu._prologue._show_page(menu._prologue.PAGES.size()-1,false)
	_check(menu._prologue._next.text == "VOLVER AL MAPA","from the map it says so")
	menu._prologue._next.pressed.emit()
	await _settle()
	_check(menu._chapter_content.visible and not menu._mission_briefing.visible,"and goes back to it")
	# Leaving the screen in the middle does not open a mission behind it.
	menu.open_prologue(true)
	menu.hide()
	await _settle()
	menu.show()
	await _settle()
	_check(not menu._mission_briefing.visible and not menu.prologue_is_open(),"leaving the story opens nothing")
	menu.free()
	await _settle()
	if failed == 0:
		print("PASS first story start: ",checks," checks")
	quit(1 if failed else 0)