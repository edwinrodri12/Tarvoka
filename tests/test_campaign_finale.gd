extends SceneTree

# The end of the campaign: what it tells in each peace, that it can be read,
# skipped, closed and seen again, that it leaves the mission as it was and that
# the music comes back. What it announces was in the story before.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Finale = preload("res://scripts/ui/CampaignFinale.gd")
const Epilogue = preload("res://scripts/core/CampaignEpilogue.gd")
const Outcome = preload("res://scripts/core/CampaignMeridianOutcome.gd")
const Peace = preload("res://scripts/core/CampaignPriceOfPeace.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Routes = preload("res://tests/campaign_operation_routes.gd")
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Director = preload("res://scripts/audio/AudioDirector.gd")
const KINDS := ["light","peace","queue","voice","plan","radar","end"]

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

func _state(context: String) -> Dictionary:
	return {"context":context,"done":["towns"],"status":"won"}

func _words() -> void:
	var heard := {}
	for context in Outcome.NAMES:
		var scenes: Array[Dictionary] = Epilogue.scenes(_state(context))
		_check(scenes.map(func(scene): return scene["kind"]) == KINDS,context+" tells the seven scenes in order")
		var all := ""
		for scene in scenes:
			_check(not scene["words"].is_empty() and scene["words"].all(func(text): return not text.strip_edges().is_empty()),context+" "+scene["kind"]+" has words")
			all += "%s %s %s " % [scene["over"],scene["title"]," ".join(scene["words"])]
		_check(scenes[1]["title"] == Outcome.NAMES[context].to_upper(),context+" names the peace of the player")
		_check(Peace.closing(_state(context)).ends_with(scenes[1]["words"][0]),context+" keeps the ending the mission had")
		_check(scenes[1]["words"][0].contains("Las luces de los pueblos"),context+" remembers the towns")
		_check(all.contains("Nudo Ocho") and all.contains("ocho firmas") and not all.to_lower().contains("novena"),context+" opens a door without a ninth army")
		_check(not all.contains("%"),context+" leaves nothing unfilled")
		heard[scenes[3]["words"][2]] = true
	_check(heard.size() == 3,"each peace hears the answer in its own way")
	# What the end reveals had been left along the way.
	var bridges: Dictionary = Catalog.mission(48).spec
	_check(bridges["events"]["link"].contains("octava señal") and bridges["closing"].contains("octava señal"),"chapter 48 hears the eighth signal")
	_check(Catalog.mission(50).spec["events"]["power"].contains("cola de mensajes"),"chapter 50 wakes the memory of Nudo Siete")
	_check(JSON.stringify(Catalog.mission(31).spec).contains("nueve minutos"),"chapter 31 counted the nine minutes")

func _open(context: String) -> Finale:
	var view := Finale.new(_state(context))
	root.add_child(view)
	await _settle(2)
	view.set_process(false)
	return view

func _reading() -> void:
	for extent in [Vector2i(1544,720),Vector2i(1280,720),Vector2i(1600,720),Vector2i(960,720)]:
		root.content_scale_size = extent
		root.size = extent
		for context in Outcome.NAMES:
			var view: Finale = await _open(context)
			var whole := Rect2(Vector2.ZERO,view.size)
			for index in range(KINDS.size()):
				view._open(index)
				var name := "%s %s %s" % [extent,context,view.kind]
				var letters := 0
				for words: String in view._scenes[index]["words"]:
					letters += words.length()
				if view.kind != "end":
					_check(view._length >= letters/17.0,"%s can be read: %d letters in %.1f s" % [name,letters,view._length])
				view._clock = maxf(view._length-0.4,view._marks.back()["done"]+4.0)
				view._animate()
				await _settle(1)
				_check(view._text.visible_characters >= letters,name+" is written to the end")
				_check(view._text.get_content_height() <= view._text.size.y+1.0,"%s fits: %d in %d" % [name,view._text.get_content_height(),view._text.size.y])
				_check(whole.encloses(view._text.get_rect()) and (not view._title.visible or whole.encloses(view._title.get_rect())),name+" stays on the screen")
				var told := Rect2(view._text.position,Vector2(view._text.size.x,view._text.get_content_height()))
				for heading: Label in [view._over,view._title]:
					var lines := Rect2(heading.position,Vector2(heading.size.x,heading.get_line_count()*heading.get_line_height()))
					_check(not heading.visible or not lines.intersects(told),name+" does not write over its title")
				var buttons: Array = [view.skip_button,view.again_button,view.close_button].filter(func(button): return button.visible)
				_check(buttons.size() == (2 if view.kind == "end" else 1),name+" has its buttons")
				for button: Button in buttons:
					_check(whole.encloses(button.get_rect()) and button.size.y >= 44.0 and button.size.x >= 100.0,name+" can be touched")
					var words := Rect2(view._text.position,Vector2(view._text.size.x,view._text.get_content_height()))
					_check(not words.intersects(button.get_rect()),name+" words are not under "+button.text)
			view.close()
			await _settle(2)

func _walk() -> void:
	var view: Finale = await _open("armistice")
	var ended := [0]
	view.finished.connect(func(): ended[0] += 1)
	var taps := 0
	var seen := [view.kind]
	while view.kind != "end" and taps < 200:
		view.advance()
		taps += 1
		if view.kind != seen.back():
			seen.append(view.kind)
	_check(seen == KINDS,"tapping goes through every scene: %s" % [seen])
	for extra in range(6):
		view.advance()
	_check(view.kind == "end" and ended[0] == 0,"tapping does not close the last card")
	view.again_button.pressed.emit()
	_check(view.kind == "light","it can be seen again")
	view.skip_button.pressed.emit()
	_check(view.kind == "end" and view.close_button.visible,"skipping goes to the last card")
	view.close_button.pressed.emit()
	view.close()
	await _settle(2)
	_check(ended[0] == 1 and not is_instance_valid(view),"it closes once")
	# By itself, without a touch.
	view = await _open("borders")
	var guard := 0
	var total := 0.0
	while view.kind != "end" and guard < 4000:
		view._process(0.1)
		total += 0.1
		guard += 1
	_check(view.kind == "end" and total > 45.0 and total < 120.0,"it plays by itself in %.0f seconds" % total)
	view.close()
	await _settle(2)

# The state one order before the end of the campaign.
func _almost() -> Dictionary:
	var records := {}
	for number in range(30,51):
		var rules: Variant = Catalog.mission(number)
		var state: Dictionary = rules.begin(records)
		var path: Array = Routes.ROUTES[number]
		for order in path.slice(0,path.size()-1) if number == 50 else path:
			state = rules.act(state,order)["state"]
		if number == 50:
			return state
		if number == 49:
			_check(Store.new(49).save(state) and Store.new(49).save(state,Store.new(49).archive_path()),"chapter 49 is archived")
		records[number] = rules.narrative_record(state)
	return {}

func _director(screen: Node) -> Node:
	for node in screen.find_children("*","Node",true,false):
		if node is Director:
			return node
	return null

func _mission() -> void:
	Maps.edition = Maps.FIRST # The routes are written for the first map.
	var last := _almost()
	Maps.edition = Maps.LATEST
	var storage := Store.new(50)
	_check(last["status"] == "active" and storage.save(last),"one order before the end")
	_check(change_scene_to_file(Catalog.entry(50)["scene"]) == OK,"the chapter opens")
	await _settle(6)
	var screen: Control = current_scene
	screen.begin.pressed.emit()
	await _settle(2)
	_check(screen.mission == last and not screen.finale_button.visible,"the end is not offered before winning")
	var before: int = Time.get_ticks_msec()
	screen._apply("end")
	_check(screen.mission["status"] == "won","the last order wins the campaign")
	_check(screen.shell.interlude == null and not screen._last_look.is_stopped(),"the last order is seen on the map first")
	var won: Dictionary = screen.mission.duplicate(true)
	var archive := FileAccess.get_file_as_bytes(storage.archive_path())
	var current := FileAccess.get_file_as_bytes(storage.current_path())
	while screen.shell.interlude == null and Time.get_ticks_msec()-before < 9000:
		await process_frame
	var view: Control = screen.shell.interlude
	_check(view is Finale and view.is_visible_in_tree(),"the end begins by itself")
	if not view is Finale:
		return
	var director: Node = _director(screen)
	var ready: bool = director != null and director._music_ready()
	print("music of the mission: ","ready" if ready else "not available here")
	view._open(KINDS.find("queue"))
	if ready:
		_check(director._hushed,"the music stops for the answer")
	view._open(KINDS.find("end"))
	if ready:
		_check(not director._hushed,"and comes back on the last card")
	view._open(KINDS.find("radar"))
	screen.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _settle(4)
	_check(not is_instance_valid(view) and current_scene == screen,"Back closes the end, not the mission")
	if ready:
		_check(not director._hushed,"leaving it gives the music back")
	_check(screen.mission == won and FileAccess.get_file_as_bytes(storage.archive_path()) == archive and FileAccess.get_file_as_bytes(storage.current_path()) == current,"nothing is written")
	_check(screen.finale_button.is_visible_in_tree() and not screen.next_chapter.visible,"it can be opened again from the mission")
	screen.finale_button.pressed.emit()
	await _settle(2)
	_check(screen.shell.interlude is Finale,"the button opens it")
	screen.shell.interlude.close()
	await _settle(2)
	# Won some other day: it waits to be asked for.
	_check(change_scene_to_file(Catalog.entry(50)["scene"]) == OK,"the chapter opens again")
	await _settle(6)
	screen = current_scene
	screen.begin.pressed.emit()
	await _settle(4)
	_check(screen.mission["status"] == "won" and screen._last_look.is_stopped() and screen.shell.interlude == null,"a campaign already won does not begin the end by itself")
	_check(screen.finale_button.visible,"but offers it")
	current_scene = null
	screen.free()
	await _settle(2)

func _menu() -> void:
	var menu := Menu.new()
	root.add_child(menu)
	menu.show()
	await _settle(2)
	var left := [0]
	menu.back_requested.connect(func(): left[0] += 1)
	var done := {}
	for number in range(41,51):
		done[number] = "completed"
	menu._select_chapter(49,done)
	_check(menu._prologue_button.text == "VER PRÓLOGO","the other chapters keep the prologue")
	var open := done.duplicate()
	open[50] = "available"
	menu._select_chapter(50,open)
	_check(menu._prologue_button.text == "VER PRÓLOGO","nobody is told the end before winning")
	menu._select_chapter(50,done)
	_check(menu._prologue_button.text == "VER EL FINAL","the campaign map keeps the end")
	menu._prologue_button.pressed.emit()
	await _settle(2)
	_check(menu.finale_is_open() and not menu._chapter_content.visible and not menu.prologue_is_open(),"it opens over the map")
	menu.request_system_back()
	await _settle(2)
	_check(not menu.finale_is_open() and menu._chapter_content.visible and left[0] == 0,"Back returns to the map")
	menu._prologue_button.pressed.emit()
	await _settle(2)
	menu.hide()
	await _settle(2)
	menu.show()
	await _settle(2)
	_check(not menu.finale_is_open() and menu._chapter_content.visible,"leaving the menu closes it")
	menu.request_system_back()
	_check(left[0] == 1,"and Back leaves the menu again")
	menu.free()

func _run() -> void:
	_check(Storage.begin("campaign_finale"),"isolated profile")
	_words()
	await _reading()
	root.content_scale_size = Vector2i(1280,720)
	root.size = Vector2i(1280,720)
	await _walk()
	await _mission()
	await _menu()
	var slots: Array = []
	for name in DirAccess.get_files_at("user://"):
		slots.append("user://"+name.trim_suffix(".bak").trim_suffix(".tmp"))
	_check(Storage.finish(slots),"profile restored")
	print("%s campaign finale: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures > 0 else 0)