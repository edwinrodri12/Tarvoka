extends SceneTree

# The pauses for a video: nothing at all without the plugin, never while
# playing, once after each skirmish and every few missions, never behind the
# end of the story, and always with a way to go on.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const AdBreak = preload("res://scripts/ui/AdBreak.gd")
const Main = preload("res://scenes/Main.tscn")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Routes = preload("res://tests/campaign_operation_routes.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Maps = preload("res://scripts/core/CampaignMaps.gd")

class Videos extends RefCounted:
	signal video_closed
	var shown := 0
	var loaded := true
	func video_ready() -> bool:
		return loaded
	func show_video() -> void:
		shown += 1

var checks := 0
var failures := 0
var went_on := 0
var videos: Videos

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL "+what)
		print("FAIL "+what)

func _settle(frames: int = 4) -> void:
	for index in range(frames):
		await process_frame

func _initialize() -> void:
	call_deferred("_run")

func _go_on() -> void:
	went_on += 1

func _no_plugin(host: Control) -> void:
	AdBreak.battle_over()
	for index in range(5):
		AdBreak.mission_over(false)
	_check(AdBreak.source() == null and not AdBreak.due(),"without the plugin nothing is ever due")
	AdBreak.take(host,_go_on)
	_check(went_on == 1 and host.get_child_count() == 0 and AdBreak.shown == null,"and the game goes on at once")
	_check(not FileAccess.file_exists(AdBreak.path),"and nothing is written")

func _card(host: Control) -> void:
	went_on = 0
	AdBreak.battle_over()
	_check(AdBreak.due() and videos.shown == 0,"a skirmish that ends owes a video, but waits")
	AdBreak.take(host,_go_on)
	await _settle(2)
	var card: Control = AdBreak.shown
	_check(is_instance_valid(card) and card.get_parent() == host and videos.shown == 1,"the video begins on the card")
	_check(card.get_global_rect().is_equal_approx(host.get_global_rect()) and card.mouse_filter == Control.MOUSE_FILTER_STOP,"which covers what is behind")
	_check(went_on == 0 and card.button.disabled,"and the game waits")
	card.go_back()
	_check(went_on == 0,"Back does not skip it")
	AdBreak.battle_over()
	AdBreak.take(host,_go_on)
	_check(host.get_child_count() == 1 and videos.shown == 1 and went_on == 1,"never two at the same time")
	videos.video_closed.emit()
	await _settle(2)
	_check(went_on == 2 and AdBreak.shown == null and host.get_child_count() == 0,"it goes on by itself when the video closes")
	videos.video_closed.emit()
	AdBreak.take(host,_go_on)
	_check(went_on == 3 and videos.shown == 1 and not AdBreak.due(),"one video for each battle")
	# A plugin that never answers.
	AdBreak.battle_over()
	AdBreak.take(host,_go_on)
	await _settle(2)
	card = AdBreak.shown
	card._process(AdBreak.PATIENCE+0.1)
	_check(not card.button.disabled and card.button.modulate.a == 1.0,"after a few seconds one can go on")
	card.button.pressed.emit()
	card.button.pressed.emit()
	await _settle(2)
	_check(went_on == 4 and AdBreak.shown == null,"with the button, once")
	# No connection: no card and no debt that turns up later.
	videos.loaded = false
	AdBreak.battle_over()
	AdBreak.take(host,_go_on)
	_check(went_on == 5 and host.get_child_count() == 0,"without a video there is no card")
	videos.loaded = true
	AdBreak.take(host,_go_on)
	_check(went_on == 6 and host.get_child_count() == 0,"nor does it turn up later")
	# The screen that held it goes away.
	var passing := Control.new()
	host.add_child(passing)
	AdBreak.battle_over()
	AdBreak.take(passing,_go_on)
	passing.free()
	videos.video_closed.emit()
	_check(AdBreak.shown == null and went_on == 6,"a card that is gone leaves nothing hanging")

func _missions(host: Control) -> void:
	went_on = 0
	videos.shown = 0
	for index in range(AdBreak.MISSIONS):
		_check(not AdBreak.due(),"not before %d missions" % AdBreak.MISSIONS)
		AdBreak.mission_over(false)
	_check(AdBreak.due() and AdBreak.MISSIONS in [2,3],"every two or three missions")
	videos.loaded = false
	AdBreak.take(host,_go_on)
	_check(not AdBreak.due() and went_on == 1,"without a video the story goes on")
	videos.loaded = true
	AdBreak.take(host,_go_on)
	_check(host.get_child_count() == 0 and went_on == 2,"and nothing turns up later, nor on opening the game another day")
	AdBreak.mission_over(false)
	_check(AdBreak.due(),"the count waits for the next mission")
	AdBreak.take(host,_go_on)
	await _settle(2)
	videos.video_closed.emit()
	await _settle(2)
	_check(videos.shown == 1 and went_on == 3 and not AdBreak.due(),"and begins again after it")
	AdBreak.mission_over(false)
	_check(AdBreak._missions() == 1,"it is remembered in the phone")
	for broken in ["","{","[]","{\"missions\":\"3\"}","{\"missions\":-4}"]:
		var file := FileAccess.open(AdBreak.path,FileAccess.WRITE)
		file.store_string(broken)
		file.close()
		_check(AdBreak._missions() == 0 and not AdBreak.due(),"a damaged count starts again: "+broken)
	for index in range(AdBreak.MISSIONS-1):
		AdBreak.mission_over(false)
	AdBreak.mission_over(true)
	_check(not AdBreak.due(),"no video behind the end of the story")

func _finish_battle(main: Control) -> void:
	for unit in main.board.state["units"]:
		if unit["faction"] == 1:
			unit["hp"] = 0
	main.board.state["winner"] = 0
	main.board.queue_redraw()
	await _settle(12)

func _skirmish() -> void:
	videos.shown = 0
	var main: Control = Main.instantiate()
	root.add_child(main)
	await _settle(8)
	main.board.autosave_enabled = false
	main._show_home_menu()
	_check(AdBreak.shown == null,"none on opening the game")
	main._continue_from_home()
	main.board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(24,18))
	await _settle(6)
	main._show_home_menu()
	await _settle()
	_check(AdBreak.shown == null and videos.shown == 0,"none on leaving a battle half way")
	main._continue_from_home()
	await _settle()
	await _finish_battle(main)
	_check(main.results_panel.visible and AdBreak.due() and AdBreak.shown == null,"the results are read first")
	main.results_panel.home_requested.emit()
	await _settle()
	_check(main.home_menu.is_visible_in_tree() and is_instance_valid(AdBreak.shown) and videos.shown == 1,"the video comes at the menu")
	main._route_system_back()
	await _settle()
	_check(is_instance_valid(AdBreak.shown) and not main.home_menu.is_exit_confirmation_open(),"Back does not reach the menu behind")
	videos.video_closed.emit()
	await _settle()
	_check(AdBreak.shown == null and main.home_menu.is_visible_in_tree(),"and then the menu is there")
	main._show_home_menu()
	_check(AdBreak.shown == null and videos.shown == 1,"only once")
	# The other way out of the results, after looking at the map.
	main._continue_from_home()
	main.board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(24,18))
	await _settle(6)
	await _finish_battle(main)
	main.results_panel.map_requested.emit()
	await _settle()
	_check(AdBreak.shown == null,"none over the map of the battle")
	main._open_results_screen()
	main.results_panel.new_battle_requested.emit()
	await _settle()
	_check(main.skirmish_setup.is_visible_in_tree() and is_instance_valid(AdBreak.shown) and videos.shown == 2,"another battle: at its preparation, before it begins")
	videos.video_closed.emit()
	await _settle()
	# Looking again at a finished battle that was saved.
	var saved := "user://tarvoka_ad_break_battle.json"
	_check(main.board.save_game(saved),"a finished battle is kept")
	main.board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(24,18))
	main.skirmish_setup.hide()
	await _settle(6)
	_check(main._load_game(saved),"and opened again")
	await _settle(12)
	main._show_home_menu()
	await _settle()
	_check(AdBreak.shown == null and videos.shown == 2,"which owes no video")
	main.free()
	await _settle(2)

func _story() -> void:
	videos.shown = 0
	for number in [2,7,12]:
		for outcome in ["won" if number > 6 else "completed","lost" if number > 6 else "failed"]:
			var file := FileAccess.open(AdBreak.path,FileAccess.WRITE)
			file.store_string("{}")
			file.close()
			var chapter: Control = load("res://scenes/CampaignChapter%02d.tscn" % number).instantiate()
			root.add_child(chapter)
			await _settle(3)
			chapter.shell._playing = true
			var held: Variant = chapter.mission
			chapter.shell._mission = func() -> Dictionary: return {"status":outcome}
			chapter.shell.sync()
			chapter.shell.sync()
			_check(AdBreak._missions() == 1,"chapter %02d %s counts once" % [number,outcome])
			chapter.mission = held
			chapter.queue_free()
			await _settle(2)
	# From one chapter to the next: results, video, introduction, mission.
	Maps.edition = Maps.FIRST # The routes are written for the first map.
	AdBreak._keep(AdBreak.MISSIONS-1)
	var records := {}
	var rules := Catalog.mission(30)
	var state: Dictionary = rules.begin(records)
	var orders: Array = Routes.ROUTES[30]
	for order in orders.slice(0,-1):
		state = rules.act(state,order)["state"]
	_check(Store.new(30).save(state),"chapter 30, one order from the end")
	_check(change_scene_to_file(Catalog.entry(30).scene) == OK,"opens")
	await _settle(6)
	var screen := current_scene
	screen.begin.pressed.emit()
	await _settle()
	_check(screen.mission.get("status") == "active" and not AdBreak.due(),"still being played")
	screen._apply(orders[-1])
	await _settle()
	Maps.edition = Maps.LATEST
	_check(screen.mission.get("status") == "won" and AdBreak.due() and AdBreak.shown == null,"won: its closing is read first")
	screen.next_chapter.pressed.emit()
	await _settle(8)
	screen = current_scene
	_check(screen.chapter == 31 and is_instance_valid(AdBreak.shown) and videos.shown == 1 and not is_instance_valid(screen.shell.interlude),"the video comes between two chapters")
	_check(screen.shell.go_back() and is_instance_valid(AdBreak.shown) and current_scene == screen,"Back does not leave the chapter")
	_check(screen.mission.is_empty(),"and nothing has begun")
	videos.video_closed.emit()
	await _settle(4)
	_check(AdBreak.shown == null and is_instance_valid(screen.shell.interlude),"then the story goes on")
	screen.shell.interlude.close()
	await _settle(4)
	_check(screen.mission.get("status") == "active" and not AdBreak.due(),"and the mission begins")

func _run() -> void:
	if not Storage.begin("ad_breaks"):
		push_error("Requires an isolated profile")
		quit(1)
		return
	root.size = Vector2i(1280,720)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	await _settle(2)
	_no_plugin(host)
	videos = Videos.new()
	AdBreak.provider = videos
	await _card(host)
	await _missions(host)
	host.free()
	await _skirmish()
	await _story()
	AdBreak.provider = null
	print("%s ad breaks: %d checks, %d failures" % ["PASS" if failures == 0 and checks >= 58 else "FAILED",checks,failures])
	quit(1 if failures else 0)