extends SceneTree

# A chapter opens behind its curtain (scripts/ui/StoryCurtain.gd): the tap is
# answered at once, nothing of the chapter begins until its map has been drawn,
# and it leaves nothing hidden and nobody waiting. The Academy covers its map
# alone, and only when there is something that has never been drawn.
const Journey = preload("res://tests/campaign_journey.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const Curtain = preload("res://scripts/ui/StoryCurtain.gd")
const Warmup = preload("res://scripts/ui/BattleWarmup3D.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Practice = preload("res://scripts/ui/OrderPractice.gd")
const Main = preload("res://scenes/Main.tscn")
var failures := 0
var checks := 0

func _initialize() -> void:
	_go.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("story curtain: "+label)

func _settle(frames: int = 8) -> void:
	for frame in frames:
		await process_frame

func _slot(number: int) -> String:
	return "user://tarvoka_campaign_c%02d_v1.json" % number

func _words(node: Node) -> String:
	var out := ""
	for label: Label in node.find_children("*","Label",true,false):
		out += label.text+"\n"
	return out

func _photo(name: String) -> void:
	var folder := OS.get_environment("SHEET_OUT")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"/curtain_"+name+".png")

# From the order to open a chapter until it can be played. True when its
# passage is there from the first moment that the map can be seen.
func _passes(number: int, story: bool) -> void:
	var label := "chapter %d" % number
	var before := current_scene
	_check(Curtain.is_down(),label+": the tap is answered at once")
	if not Curtain.is_down():
		return
	var down: Curtain = Curtain._down
	_check(down.screen.is_visible_in_tree() and down.screen.get_global_rect().encloses(root.get_visible_rect()) and down.screen.mouse_filter == Control.MOUSE_FILTER_STOP,label+": all of it")
	var words := _words(down)
	_check(words.contains("CAPÍTULO %02d" % number) and words.contains(Menu.CHAPTERS[number-1]) and words.contains("Preparando la misión"),label+": says which one: "+words)
	_check(Curtain.open(self,number+1,"res://scenes/CampaignChapter%02d.tscn" % (number+1)) != OK and Curtain._down == down,label+": one at a time")
	var frames := 0
	while current_scene == before and frames < 60:
		frames += 1
		await process_frame
	_check(frames > 2,label+": on the screen before the long step (%d)" % frames)
	await _photo("%02d" % number)
	var waited := 0
	var hid := false
	while Curtain.is_down() and waited < 400:
		waited += 1
		if current_scene != null:
			_check(current_scene.get("shell") == null or current_scene.shell.interlude == null,label+": nothing begins behind it")
			hid = hid or not down.screen._rest.is_empty()
		await process_frame
	_check(not Curtain.is_down() and waited < 400,label+": it goes up (%d)" % waited)
	var shell: Control = current_scene.shell
	_check(shell.chapter == number and is_instance_valid(shell.interlude) == story,label+": and then the chapter begins")
	if story:
		_check(shell.interlude.is_inside_tree(),label+": its map is not seen before")
	_shown(shell.native,label)

# Nothing of the map stays hidden, and nothing that was put there to be drawn once.
func _shown(native: Control, label: String) -> void:
	_check(native.preview.find_children("MotasDePintura*","",true,false).is_empty(),label+": no speck is left")
	var hidden := []
	for piece in Warmup._besides_units(native.scene,[]):
		if piece.layers == 0:
			hidden.append(str(piece.name))
	_check(hidden.is_empty(),"%s: still hidden: %s" % [label,hidden.slice(0,5)])
	for unit in native.scene.get_children():
		if str(unit.name).begins_with("Unidad3D_"):
			_check(unit.find_children("*","GeometryInstance3D",true,false).any(func(piece): return piece.layers != 0 and piece.is_visible_in_tree()),label+": "+str(unit.name)+" is seen")

func _go() -> void:
	if not Profile.begin([_slot(1),_slot(2),_slot(3),_slot(8),_slot(9)]):
		push_error("Requires an isolated external QA profile")
		quit(1)
		return
	root.size = Vector2i(1280,720)
	Mode.play_as_player()
	_check(Curtain.open(self,1,"res://scenes/NoExiste.tscn") != OK and not Curtain.is_down(),"nothing comes down for what is not there")
	var ran := [0]
	Curtain.after(func(): ran[0] += 1)
	_check(ran[0] == 1,"with no curtain nobody waits")
	var main := Main.instantiate()
	root.add_child(main)
	current_scene = main
	await _settle()
	main._launch_story_chapter(1)
	await _passes(1,true)
	current_scene.shell.interlude.close()
	await _settle()
	_check(current_scene.mission["status"] == "active","chapter 1 running")
	# From a victory to the next one.
	var won: Dictionary = Journey.exercise()
	_check(FirstStore.save(won,FirstStore.DEFAULT_PATH) and Access.remember_c01(won),"victory kept")
	Curtain.open(self,1,"res://scenes/CampaignChapter01.tscn")
	_check(_words(Curtain._down).length() > Menu.CHAPTERS[0].length()+80,"with no passage to come it says what to do: "+_words(Curtain._down))
	await _passes(1,false)
	_check(current_scene.shell.next_button.visible,"next chapter offered")
	current_scene.shell.next_button.pressed.emit()
	await _passes(2,true)
	# Leaving while it is still down leaves nobody behind it.
	var edition: Variant = StoryMaps.edition
	StoryMaps.edition = StoryMaps.FIRST
	Journey.through_orders()
	StoryMaps.edition = edition
	Curtain.open(self,8,"res://scenes/CampaignChapter08.tscn")
	await _settle(6)
	_check(change_scene_to_file("res://scenes/CampaignChapter03.tscn") == OK,"away")
	for frame in 200:
		if not Curtain.is_down():
			break
		await process_frame
	await _settle()
	_check(not Curtain.is_down() and current_scene.shell.chapter == 3,"it goes up all the same")
	# The common field screen of the later chapters.
	Curtain.open(self,8,"res://scenes/CampaignChapter08.tscn")
	await _passes(8,false)
	current_scene.mission["status"] = "won"
	current_scene.shell.sync()
	current_scene.shell.next_button.pressed.emit()
	await _passes(9,true)
	# A map that is built again while the driver meets the first one.
	var native: Control = current_scene.shell.native
	native.hide_board()
	Warmup._met.clear()
	var screen: Control = current_scene
	screen.shell.interlude.close()
	await _settle(3)
	_check(is_instance_valid(native._cover) and native._cover.visible,"a map that opens with no curtain has a cover of its own")
	for frame in 200:
		if not native._cover.visible:
			break
		await process_frame
	_check(not native._cover.visible,"and it goes")
	_shown(native,"without curtain")
	# And back to the map of the campaign.
	for way in 2:
		screen.call("_back" if way == 0 else "_back_to_main")
		_check(Curtain.is_down() and _words(Curtain._down).contains("Volviendo al mapa de campaña"),"the way back is answered at once: "+_words(Curtain._down))
		screen.call("_back" if way == 0 else "_back_to_main")
		_check(root.get_children().filter(func(node): return node is Curtain).size() == 1,"however many times it is asked for")
		var from := Engine.get_process_frames()
		await process_frame
		await _photo("leaving")
		while current_scene == screen and Engine.get_process_frames() < from+60:
			await process_frame
		_check(Engine.get_process_frames() > from+2,"on the screen before the long step (%d)" % (Engine.get_process_frames()-from))
		await _settle(4)
		_check(not Curtain.is_down() and current_scene.get("story_chapter_menu") != null and current_scene.story_chapter_menu.visible,"the map of the campaign is there")
		if way == 0:
			current_scene._launch_story_chapter(1)
			await _passes(1,false)
			screen = current_scene
	current_scene.queue_free()
	await process_frame
	if failures == 0:
		print("PASS story curtain: %d checks" % checks)
	quit(mini(failures,1))
