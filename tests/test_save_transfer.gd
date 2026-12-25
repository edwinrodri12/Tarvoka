extends "res://tests/test_campaign_new_maps.gd"

# The progress that travels in a text: it arrives whole, nothing here is lost,
# what cannot be read is told, and everything can go back to how it was.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Main = preload("res://scenes/Main.tscn")
const Transfer = preload("res://scripts/core/SaveTransfer.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Help = preload("res://scripts/core/CampaignHelp.gd")
const Difficulty = preload("res://scripts/core/Difficulty.gd")
const Slots = preload("res://scripts/core/SaveSlots.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const MapLibrary = preload("res://scripts/community/PlayerMapLibrary.gd")
const PlayerMap = preload("res://scripts/community/PlayerMap.gd")

var missions := {}
var battles := {}

func _initialize() -> void:
	_all.call_deferred()

func _settle(frames: int = 3) -> void:
	for index in range(frames):
		await process_frame

# Every file of the player, by its name.
func _phone(place: String = "user://") -> Dictionary:
	var result := {}
	for name in DirAccess.get_files_at(place):
		result[place.path_join(name)] = FileAccess.get_file_as_string(place.path_join(name))
	if place == "user://" and DirAccess.dir_exists_absolute(MapLibrary.ROOT):
		result.merge(_phone(MapLibrary.ROOT))
	return result

func _wipe() -> void:
	for path in _phone():
		DirAccess.remove_absolute(path)
	Help.reload()
	Difficulty.reload()

func _put(files: Dictionary) -> void:
	_wipe()
	for path in files:
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_string(files[path])
		file.close()
	Help.reload()
	Difficulty.reload()

# What travels: not the copies of the day before, nor the last map on the table.
func _own(files: Dictionary) -> Dictionary:
	var result := {}
	for path in files:
		if not path.ends_with(".bak") and path not in [Transfer.UNDO,MapLibrary.ROOT.path_join(MapLibrary.LAST)]:
			result[path] = files[path]
	return result

func _tell(chapter: int, state: Dictionary, won: bool) -> void:
	_check(Transfer.EARLY[chapter-1].save(state,Transfer.story_path(chapter,won)),"C%02d is kept" % chapter)

func _battle(place: int, fog: bool = true) -> Dictionary:
	return Session.start(Roles.modern_armies(true),Scenarios.terrain(place),0,fog,false,true,true,true)

func _here() -> Dictionary:
	return Transfer.of_this_phone().finish()

func _read_code(text: String) -> Dictionary:
	var copy = Transfer.of_code(text)
	_check(copy.error == "","the code is read: "+copy.error)
	return copy.finish()

# Thirteen missions, three battles and two maps.
func _prepare() -> Dictionary:
	_early()
	Maps.edition = Maps.LATEST
	for chapter in range(1,7):
		missions[chapter] = early["C%02d edition %d " % [chapter,Maps.LATEST]][1]
	var routes := _routes()
	for chapter in range(7,14):
		var rules: Variant = Transfer.EARLY[chapter-1].Mission
		missions[chapter] = _play(rules,_open(rules,chapter,{}),REINFORCED.get(chapter,routes[chapter]),"C%02d" % chapter)
	for chapter in missions:
		_tell(chapter,missions[chapter],false)
		if chapter < 13:
			_tell(chapter,missions[chapter],true)
	# The seventh is being played again, and a later one has been left aside.
	_tell(7,Transfer.EARLY[6].Mission.start(),false)
	for index in range(2):
		Help.defeat(14)
	_check(Help.pass_over(14),"one mission left for later")
	Difficulty.prefer("veterano")
	for key in ["auto","manual","slot3"]:
		battles[key] = _battle(["auto","manual","slot3"].find(key),key != "manual")
		_check(Store.save(battles[key],Slots.PATHS[key]),"battle "+key)
	Slots.remember("slot3")
	var library := MapLibrary.new()
	for title in ["Bahía rota","Dos ríos"]:
		var map: Dictionary = PlayerMap.blank(Vector2i(16,12))
		map["title"] = title
		_check(not library.save(map).is_empty(),"map "+title)
	return _phone()

func _whole(old: Dictionary) -> String:
	var here := _here()
	var packed: Dictionary = Transfer.pack(here)
	var code: String = packed["code"]
	_check(here["unknown"] == 0 and packed["left"] == {"battles":[],"maps":[]},"everything is read and fits")
	_check(code.length() > 1000 and code.length() < 12000,"in a short message: %d" % code.length())
	for letter in ["_","*","~","`","\n"," "]:
		_check(not code.contains(letter),"no letter that a chat would take for something else: "+letter)
	var before := Access.progress_snapshot()
	_wipe()
	_check(Transfer.nothing(_here()),"an empty phone")
	var data := _read_code(code)
	var plan: Dictionary = Transfer.compare(data,_here())
	_check(["story","battles","maps"].all(func(part): return plan[part]["on"] and plan[part]["replaced"].is_empty()),"on an empty phone everything is wise")
	_check(Transfer.bring(data,plan,["story","battles","maps"]),"brought")
	_check(_own(_phone()) == _own(old),"every file is the same: %s" % str(_different(_own(_phone()),_own(old))))
	_check(Access.progress_snapshot() == before and before["completed"].size() == 13,"the same story")
	_check(Help.passed(14) and Help.defeats(14) == 2 and Difficulty.preferred() == "veterano","help and level")
	_check(Slots.current() == "slot3" and Store.load(Slots.PATHS["auto"]) == battles["auto"],"the battle goes on in its slot")
	_check(MapLibrary.new().list().map(func(map): return map["title"]).has("Bahía rota"),"the maps")
	# Already there: nothing to do.
	plan = Transfer.compare(data,_here())
	_check(["story","battles","maps"].all(func(part): return plan[part]["changes"].is_empty() and not plan[part]["on"]) and not Transfer.bring(data,plan,["story"]),"the second time there is nothing to bring")
	return code

func _different(a: Dictionary, b: Dictionary) -> Array:
	return (a.keys()+b.keys()).filter(func(path): return a.get(path) != b.get(path))

func _messages(code: String) -> void:
	var wrapped := ""
	for index in range(0,code.length(),76):
		wrapped += code.substr(index,76)+"\r\n"
	for text in [wrapped,"[25/12, 14:05] Yo: "+code+"\n\nEnviado desde mi teléfono"," "+code,"Mi progreso:\n"+code.left(900)+"\u200b"+code.substr(900),code.left(700)+"\n"+code]:
		var copy = Transfer.of_code(text)
		_check(copy.error == "" and copy.total == 25+3+2,"as it comes in a message: %s %d" % [copy.error,copy.total])
	var cases := [["","none"],["Hola, te paso las fotos","none"],["x".repeat(Transfer.MAX_TEXT+1),"none"],
		[PlayerMap.share_code(PlayerMap.blank(Vector2i(10,8))),"map"],[code.left(18),"cut"],[code.left(code.length()-1),"cut"],
		[code.replace("TARVOKACOPIA1","TARVOKACOPIA2"),"newer"],[code.left(200)+("A" if code[200] != "A" else "B")+code.substr(201),"changed"],
		["TARVOKACOPIA1.0.e3b0c442.","changed"],["TARVOKACOPIA1.-5.e3b0c442.AAAA","changed"],["TARVOKACOPIA1.4."+"AAAA".sha256_text().left(8)+".AAAA","changed"]]
	for case in cases:
		var copy = Transfer.of_code(case[0])
		_check(copy.error == case[1] and Transfer.nothing(copy.finish()),"%s: %s instead of %s" % [case[0].left(30),copy.error,case[1]])
	var cut = Transfer.of_code(code.left(3000))
	_check(cut.of > cut.came and cut.came > 2900,"it tells how much came: %d of %d" % [cut.came,cut.of])

# A phone with something in it: only the same files change, and all goes back.
func _there_and_back(code: String) -> void:
	_wipe()
	for chapter in range(1,4):
		_tell(chapter,missions[chapter],false)
		_tell(chapter,missions[chapter],true)
	for index in range(2):
		Help.defeat(9)
	var library := MapLibrary.new()
	var mine: Dictionary = PlayerMap.blank(Vector2i(10,8))
	mine["title"] = "Solo de aquí"
	var id: String = library.save(mine)
	for key in ["auto","manual","slot5"]:
		for turn in range(2): # The second save leaves a copy of the first.
			_check(Store.save(_battle(4-turn),Slots.PATHS[key]),"own battle "+key)
	Slots.remember("manual")
	var before := _phone()
	var data := _read_code(code)
	for key in data["battles"]:
		data["battles"][key]["at"] += 3600
	var plan: Dictionary = Transfer.compare(data,_here())
	_check(plan["battles"]["replaced"] == ["auto","manual"] and plan["battles"]["changes"].size() == 3,"which battles would be replaced")
	_check(plan["story"]["replaced"].is_empty() and plan["story"]["changes"].size() == 25-6,"the first three are the same")
	_check(Transfer.bring(data,plan,["story","battles","maps"]),"brought over it")
	var after := _phone()
	_check(after[Slots.PATHS["slot5"]] == before[Slots.PATHS["slot5"]] and library.read(id)["title"] == "Solo de aquí","what the code does not have stays")
	_check(library.ids().size() == 3 and library.last() == id,"its maps are added, and the one on the table is the same")
	_check(Help.defeats(9) == 2 and Help.passed(14),"the help of both")
	_check(Slots.current() == "slot3","the slot of the battle that came")
	# Something is played before going back.
	Store.save(_battle(1),Slots.PATHS["slot3"])
	Store.save(_battle(2),Slots.PATHS["slot3"])
	_check(Transfer.last_copy()["at"] > 0 and Transfer.undo(),"back")
	_check(_phone() == before,"exactly as it was: %s" % str(_different(_phone(),before)))
	_check(Transfer.last_copy().is_empty() and not Transfer.undo(),"only once")
	_check(Difficulty.preferred() == Difficulty.USUAL and not Help.passed(14),"the level and the help too")
	# One part alone.
	_check(Transfer.bring(data,plan,["maps"]) and _different(_phone(),before).all(func(path): return path.begins_with(MapLibrary.ROOT) or path == Transfer.UNDO),"only the maps")
	Transfer.undo()
	data["battles"].erase("auto")
	plan = Transfer.compare(data,_here())
	_check(Transfer.bring(data,plan,["battles"]) and Slots.current() == "","the battle that goes on must not be saved over the one that came")
	Transfer.undo()
	_check(_phone() == before,"and back again")

func _wise(code: String, old: Dictionary) -> void:
	# A code of long ago, on a phone that has gone further.
	_put(old)
	var data := _read_code(code)
	for key in data["story"].keys():
		if key.left(3) > "c04":
			data["story"].erase(key)
	var active: Dictionary = Transfer.EARLY[3].Mission.start()
	data["story"]["c04"] = {"raw":Transfer.EARLY[3].Mission.encode(active),"state":active,"at":0}
	data["battles"]["manual"]["raw"] = Codec.encode(battles["slot3"])
	for part in ["battles","maps"]:
		for key in data[part]:
			data[part][key]["at"] -= 86400
	var changed: String = data["maps"].keys()[0]
	data["maps"][changed]["raw"] = PlayerMap.encode(PlayerMap.blank(Vector2i(10,8)))
	var plan: Dictionary = Transfer.compare(data,_here())
	_check(plan["story"]["changes"] == ["c04"] and not plan["story"]["on"],"the story is not chosen when this phone is ahead")
	_check(plan["battles"]["changes"] == ["manual"] and not plan["battles"]["on"],"nor a battle older than the one here")
	_check(plan["maps"]["changes"].is_empty(),"nor a map changed here later")
	_check(Transfer.bring(data,plan,["story"]) and Access.progress_snapshot()["completed"].size() == 13,"and choosing it takes no victory away")
	data["maps"][changed]["at"] += 86400*2
	_check(Transfer.compare(data,_here())["maps"]["replaced"] == [changed],"a map changed later there does come")
	Transfer.undo()

func _strange() -> void:
	_wipe()
	var good: String = Transfer.EARLY[6].Mission.encode(missions[7])
	var active: String = Transfer.EARLY[6].Mission.encode(Transfer.EARLY[6].Mission.start())
	var forged := {"level":"imposible","slot":"slot2","help":{"defeats":{"3":2.0,"99":4.0},"passed":[3.0,5.0]},
		"story":{"c07":good,"c07w":active,"c08":good,"c51":good,"c7":good,"x07":good,"c09":7,"c10":"{"},
		"battles":{"auto":[1.0,"{}"],"slot9":[1.0,Codec.encode(battles["auto"])],"manual":Codec.encode(battles["auto"]),"slot4":[1.0,Codec.encode(battles["auto"])]},
		"maps":{"../../x":[1.0,PlayerMap.encode(PlayerMap.blank(Vector2i(10,8)))],"0123456789abcdef01234567":[1.0,"no"]}}
	var body := Marshalls.raw_to_base64(JSON.stringify(forged).to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))
	var data := _read_code("TARVOKACOPIA1.%d.%s.%s" % [body.length(),body.sha256_text().left(8),body])
	_check(data["story"].keys() == ["c07"] and data["battles"].keys() == ["slot4"] and data["maps"].is_empty(),"only what the rules can read: %s %s" % [data["story"].keys(),data["battles"].keys()])
	_check(data["unknown"] == 12,"and the rest is counted: %d" % data["unknown"])
	_check(data["level"] == Difficulty.USUAL and data["slot"] == "","nor an unknown level or slot")
	_check(Transfer.bring(data,Transfer.compare(data,_here()),["story","battles"]) and Help.passed(3) and not Help.passed(5) and Help.defeats(99) == 0,"the help with its own rules")
	for text in ["[]","7","{","{\"story\":[],\"battles\":7,\"maps\":null}"]:
		body = Marshalls.raw_to_base64(text.to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))
		_check(Transfer.nothing(Transfer.of_code("TARVOKACOPIA1.%d.%s.%s" % [body.length(),body.sha256_text().left(8),body]).finish()),"nothing in "+text)

# One file that cannot be written: nothing changes at all.
func _failure(code: String) -> void:
	_wipe()
	Store.save(battles["slot3"],Slots.PATHS["auto"])
	var before := _phone()
	DirAccess.make_dir_absolute(Slots.PATHS["slot3"]+".tmp")
	var data := _read_code(code)
	_check(not Transfer.bring(data,Transfer.compare(data,_here()),["story","battles","maps"]),"a file that cannot be written")
	DirAccess.remove_absolute(Slots.PATHS["slot3"]+".tmp")
	_check(_phone() == before,"leaves everything as it was: %s" % str(_different(_phone(),before)))
	# A record of the way back that has been tampered with touches nothing.
	for files in [{"user://tarvoka_audio_v2.cfg":"x"},{"user://../x.json":"x"},{Slots.PATHS["auto"]:7},{}]:
		var file := FileAccess.open(Transfer.UNDO,FileAccess.WRITE)
		file.store_string(JSON.stringify({"version":1,"at":5,"files":files}))
		file.close()
		_check(Transfer.last_copy().is_empty() and not Transfer.undo(),"strange record %s" % str(files))
	DirAccess.remove_absolute(Transfer.UNDO)
	# A damaged file here: its copy of the day before goes instead.
	Store.save(battles["auto"],Slots.PATHS["auto"])
	for path in [Slots.PATHS["auto"],Slots.PATHS["slot4"]]:
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_string("{ broken")
		file.close()
	var here := _here()
	_check(here["battles"].keys() == ["auto"] and here["battles"]["auto"]["state"] == battles["slot3"] and here["unknown"] == 1,"damaged files")

# More than fits in a message.
func _crowd() -> void:
	_wipe()
	_tell(1,missions[1],false)
	Store.save(battles["auto"],Slots.PATHS["auto"])
	var library := MapLibrary.new()
	var dice := RandomNumberGenerator.new()
	dice.seed = 25
	for index in range(MapLibrary.MAX_MAPS):
		var map: Dictionary = PlayerMap.blank(Vector2i(48,36))
		map["title"] = "Mapa %d" % index
		for row in map["terrain"]:
			for x in range(row.size()):
				row[x] = PlayerMap.KINDS[dice.randi_range(0,4)]
		_check(not library.save(map).is_empty(),"map %d" % index)
	var here := _here()
	var packed: Dictionary = Transfer.pack(here)
	var data := _read_code(packed["code"])
	_check(packed["code"].length() <= Transfer.MAX_LETTERS and packed["code"].length() > Transfer.MAX_LETTERS*9/10,"as much as fits: %d" % packed["code"].length())
	_check(data["story"].size() == 1 and data["battles"].size() == 1,"story and battles first")
	_check(data["maps"].size()+packed["left"]["maps"].size() == MapLibrary.MAX_MAPS and data["maps"].size() > 20,"and it tells what stays: %d" % packed["left"]["maps"].size())
	# No room for a new one here, but the same ones can change.
	var id := "0123456789abcdef01234567"
	data["maps"][id] = {"raw":PlayerMap.encode(PlayerMap.blank(Vector2i(10,8))),"state":PlayerMap.blank(Vector2i(10,8)),"at":0}
	var mine: String = here["maps"].keys()[0]
	data["maps"][mine] = {"raw":PlayerMap.encode(PlayerMap.blank(Vector2i(10,8))),"state":{},"at":here["maps"][mine]["at"]+5}
	_check(Transfer.compare(data,here)["maps"]["changes"] == [mine],"a full library takes no more")

func _wait(panel: Control) -> void:
	while panel.busy():
		await process_frame

func _screen(code: String) -> void:
	_wipe()
	var main: Control = Main.instantiate()
	root.add_child(main)
	await _settle(8)
	_check(not FileAccess.file_exists(Slots.PATHS["auto"]),"a new phone has no battle of its own")
	var fresh: Dictionary = main.board.state.duplicate(true)
	main._open_saved_matches_from_home()
	await _settle()
	var menu: Control = main.saved_matches_menu
	_check(menu.transfer_button.is_visible_in_tree(),"it is opened from the saved games")
	menu.transfer_button.pressed.emit()
	await _settle()
	var panel: Control = menu.transfer
	await _wait(panel)
	_check(panel.is_visible_in_tree() and not menu.page.visible and panel.copy_button.disabled and panel.here_words.text.contains("nada que llevar"),"nothing to send yet")
	panel.receive("Hola")
	_check(panel.paste_status.text.contains("no es un código") and not panel.bring_button.visible,"something else was copied")
	panel.receive(code.left(3000))
	_check(panel.paste_status.text.contains("incompleto") and panel.paste_status.text.contains(" letras de "),"a cut message")
	panel.receive(code)
	await _wait(panel)
	_check(panel.paste_status.text == "El código trae 13 misiones ganadas, 3 batallas y 2 mapas propios.","what it brings: "+panel.paste_status.text)
	_check(panel.chosen() == ["story","battles","maps"] and panel.details["battles"].text == "Trae la automática y las ranuras 1 y 3.","chosen, and said: "+panel.details["battles"].text)
	for part in panel.choices:
		panel.choices[part].button_pressed = false
	_check(panel.bring_button.disabled,"nothing chosen, nothing to do")
	for part in ["story","battles"]:
		panel.choices[part].button_pressed = true
	_check(not FileAccess.file_exists(Slots.PATHS["auto"]) and main.board.state == fresh,"until now nothing has changed")
	panel.bring_button.pressed.emit()
	await _wait(panel)
	_check(main.board.state == battles["auto"] and Slots.current() == "slot3","the battle that goes on is the one that came")
	_check(panel.here_words.text.contains("13 misiones ganadas y 3 batallas") and not panel.copy_button.disabled,"now it is here: "+panel.here_words.text)
	_check(MapLibrary.new().ids().is_empty(),"the maps were not chosen")
	main.board._write_autosave()
	_check(Store.load(Slots.PATHS["auto"]) == battles["auto"],"and the old one is not written over it")
	_check(panel.undo_row.visible and not panel.keep_button.visible,"there is a way back")
	panel.undo_button.pressed.emit()
	_check(panel.keep_button.visible and panel.undo_words.text.contains("se pierde") and main.board.state == battles["auto"],"which is asked first")
	main._route_system_back()
	await _settle()
	_check(is_instance_valid(panel) and not panel.keep_button.visible and not Transfer.last_copy().is_empty(),"Back closes the question")
	panel.undo_button.pressed.emit()
	panel.undo_button.pressed.emit()
	await _wait(panel)
	_check(main.board.state["units"] == fresh["units"] and not FileAccess.file_exists(Slots.PATHS["auto"]) and not panel.undo_row.visible,"as on the first day")
	_check(Access.progress_snapshot()["completed"].is_empty() and panel.copy_button.disabled,"the story too")
	main._route_system_back()
	await _settle()
	_check(menu.transfer == null and menu.page.visible and menu.is_visible_in_tree(),"Back again: the saved games")
	# Leaving while it is still reading.
	menu.open_transfer()
	menu.transfer.receive(code)
	main._route_system_back()
	main._route_system_back()
	await _settle(4)
	_check(main.home_menu.is_visible_in_tree() and menu.transfer == null,"and the main menu")
	main._open_saved_matches_from_battle(false)
	await _settle()
	_check(not menu.transfer_button.visible,"not in the middle of a battle")
	main.free()

func _all() -> void:
	if not Storage.begin("save_transfer"):
		push_error("Requires an isolated profile")
		quit(1)
		return
	root.size = Vector2i(1280,720)
	var old := _prepare()
	var first := checks
	var code := _whole(old)
	_messages(code)
	_there_and_back(code)
	_wise(code,old)
	_strange()
	_failure(code)
	_crowd()
	await _screen(code)
	print("%s save transfer: %d checks, %d failures" % ["PASS" if failures == 0 and checks-first >= 170 else "FAILED",checks-first,failures])
	quit(1 if failures else 0)