extends SceneTree

# Several battles kept at once: one touch saves without ever replacing another
# battle, replacing is always asked, and the saved games show no more of the
# rival than the battle itself does.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Main = preload("res://scenes/Main.tscn")
const Slots = preload("res://scripts/core/SaveSlots.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

var checks := 0
var failures := 0
var battles := 0
var main: Control
var menu: Control
var command: Control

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

func _names() -> void:
	_check(Slots.keys() == ["auto","manual","slot2","slot3","slot4","slot5"],"one automatic and five by hand")
	_check(Slots.PATHS["manual"] == Store.DEFAULT_PATH,"the first is the file the game always had")
	var seen := {}
	for key in Slots.keys():
		seen[Slots.PATHS[key]] = true
		_check(Slots.key_of(Slots.PATHS[key]) == key,"path of "+key)
	_check(seen.size() == 6 and not seen.has(Slots.MEMO),"no two share a file")
	_check(Slots.key_of("user://tarvoka_campaign_c02_v1.json") == "","nothing else is a slot")
	_check(Slots.title("auto") == "AUTOMÁTICO" and Slots.title("manual") == "RANURA 1" and Slots.title("slot5") == "RANURA 5","titles")
	_check(Slots.called("slot3") == "la ranura 3" and Slots.called("auto") == "el guardado automático","in a sentence")

func _dates() -> void:
	var noon := int(Time.get_unix_time_from_datetime_string("2026-12-25T12:00:00"))
	_check(Slots.when(noon-3600*3-55*60,noon,0) == "Hoy · 8:05","today")
	_check(Slots.when(noon-3600*13,noon,0) == "Ayer · 23:00","yesterday, though less than a day ago")
	_check(Slots.when(noon-86400*2,noon,0) == "23 dic · 12:00","this year")
	_check(Slots.when(noon-86400*400,noon,0) == "20 nov 2025","another year")
	_check(Slots.when(0,noon,0) == "","no date")
	# At 01:00 in London it is still the evening before in Mexico.
	var night := int(Time.get_unix_time_from_datetime_string("2026-12-25T01:00:00"))
	_check(Slots.when(night,noon,-360) == "Ayer · 19:00","in the time of the device")
	_check(Slots.when(night,noon,0) == "Hoy · 1:00","and not in another")
	_check(Slots.when(int(Time.get_unix_time_from_datetime_string("2025-12-31T23:30:00")),int(Time.get_unix_time_from_datetime_string("2026-01-01T00:10:00")),0) == "Ayer · 23:30","across the year")

func _open_main() -> void:
	main = Main.instantiate()
	root.add_child(main)
	await _settle(6)
	menu = main.saved_matches_menu
	command = main.command_menu

# Each on another map, so that no two can be taken for the same.
func _new_battle() -> void:
	main.scenario_picker.select(battles)
	battles += 1
	main._confirm_new_game()
	await _settle()

func _open_command() -> void:
	command.open_for(main.board,"Batalla")
	main._reveal_screen(command)
	await _settle()

func _touch(text: String, from: Node) -> bool:
	for button in from.find_children("*","Button",true,false):
		if button.text.contains(text) and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			await _settle()
			return true
	return false

func _bytes(key: String) -> String:
	return FileAccess.get_file_as_string(Slots.PATHS[key]) if FileAccess.file_exists(Slots.PATHS[key]) else ""

func _all() -> Dictionary:
	var result := {}
	for key in Slots.HAND:
		result[key] = _bytes(key)
	return result

func _one_touch() -> void:
	await _new_battle()
	_check(Slots.current() == "" and Slots.first_free() == "manual","a battle that was never saved")
	await _open_command()
	command.command_buttons["save"].pressed.emit()
	await _settle()
	_check(Slots.current() == "manual" and not _bytes("manual").is_empty(),"the first free slot")
	_check(command.is_visible_in_tree() and command.info_label.text == "Partida guardada en la ranura 1.","it is told at once: "+command.info_label.text)
	_check(command.command_buttons["save"].text.contains("GUARDADA EN LA RANURA 1"),"on the button too")
	_check(Store.load(Slots.PATHS["manual"]) == main.board.state,"the whole battle")
	var before := _bytes("manual")
	main.board.finish_turn()
	for index in range(600):
		if not main.board._ai_running and main.board.state["faction"] == 0:
			break
		await process_frame
	_check(main.board.state["faction"] == 0,"the rival has replied")
	command.refresh()
	_check(not command.command_buttons["save"].text.contains("GUARDADA"),"a changed battle is not saved any more")
	command.command_buttons["save"].pressed.emit()
	await _settle()
	_check(_bytes("manual") != before and not Slots.used("slot2"),"the same battle keeps its slot")
	var first := _bytes("manual")
	await _new_battle()
	_check(Slots.current() == "","another battle has none")
	await _open_command()
	command.command_buttons["save"].pressed.emit()
	await _settle()
	_check(Slots.current() == "slot2" and _bytes("manual") == first and not _bytes("slot2").is_empty(),"and does not touch the first")

func _choose() -> void:
	var before := _all()
	_check(await _touch("MÁS OPERACIONES",command) and await _touch("GUARDAR EN OTRA RANURA",command),"the chooser is in the command centre")
	_check(menu.is_visible_in_tree() and menu.saving and menu.over_battle and not command.visible,"it opens over the battle")
	_check(menu.slot_buttons["auto"].disabled and menu.slot_buttons["auto"].text == "SE GUARDA SOLA","the automatic one is not to be chosen")
	_check(menu.slot_marks["slot2"].text == "ESTA BATALLA" and not menu.slot_marks["manual"].visible,"which one is this battle")
	menu.slot_buttons["slot4"].pressed.emit()
	await _settle()
	_check(not menu.visible and command.is_visible_in_tree() and command.info_label.text.contains("la ranura 4"),"a free one is used at once, and back")
	_check(Slots.current() == "slot4" and _bytes("slot4") == before["slot2"],"now it goes on there")
	for key in ["manual","slot2"]:
		_check(_bytes(key) == before[key],"the others are as they were: "+key)
	# Replacing.
	main._open_saved_matches_from_battle(true)
	await _settle()
	_check(menu.slot_buttons["manual"].text == "REEMPLAZAR","a taken one")
	menu.slot_buttons["manual"].pressed.emit()
	await _settle()
	_check(menu.confirmation_panel.is_visible_in_tree() and menu.confirmation_label.text.contains("la ranura 1") and _bytes("manual") == before["manual"],"is asked first")
	menu.cancel_load_button.pressed.emit()
	await _settle()
	_check(menu.visible and not menu.confirmation_panel.visible and _bytes("manual") == before["manual"] and Slots.current() == "slot4","cancelling changes nothing")
	menu.slot_buttons["manual"].pressed.emit()
	menu.confirm_load_button.pressed.emit()
	await _settle()
	_check(_bytes("manual") == before["slot2"] and Slots.current() == "manual" and command.is_visible_in_tree(),"confirming replaces")
	# Android's Back: first the question, then the screen.
	main._open_saved_matches_from_battle(true)
	await _settle()
	menu.slot_buttons["slot2"].pressed.emit()
	main._route_system_back()
	await _settle()
	_check(menu.visible and not menu.confirmation_panel.visible,"Back closes the question")
	main._route_system_back()
	await _settle()
	_check(not menu.visible and command.is_visible_in_tree() and _bytes("slot2") == before["slot2"],"then returns to the command centre")

func _full() -> void:
	for key in ["slot3","slot5"]:
		main._save_in_slot(key)
	_check(Slots.first_free() == "","the five are taken")
	await _new_battle()
	var before := _all()
	await _open_command()
	command.command_buttons["save"].pressed.emit()
	await _settle()
	_check(menu.is_visible_in_tree() and menu.saving and _all() == before,"with no room the player chooses")
	menu.back_button.pressed.emit()
	await _settle()
	_check(command.is_visible_in_tree() and _all() == before,"or nothing is saved")

func _load() -> void:
	var kept: Dictionary = Store.load(Slots.PATHS["slot4"])
	_check(main.board.state != kept,"another battle is on the board")
	await _open_command()
	_check(await _touch("MÁS OPERACIONES",command) and await _touch("CARGAR PARTIDA",command),"loading from the battle")
	_check(menu.is_visible_in_tree() and not menu.saving and menu.over_battle,"shows the saved games")
	var here: Dictionary = main.board.state.duplicate(true)
	menu.slot_buttons["slot4"].pressed.emit()
	await _settle()
	_check(menu.confirmation_label.text.contains("la ranura 4") and main.board.state == here,"and asks")
	menu.confirm_load_button.pressed.emit()
	await _settle()
	_check(main.board.state == kept and not menu.visible and Slots.current() == "slot4","then that battle goes on, in its slot")
	# Closing the game does not lose which slot it is.
	main.free()
	await _settle()
	await _open_main()
	_check(main.board.state == kept and Slots.current() == "slot4","also after closing the game")
	main._open_saved_matches_from_home()
	await _settle()
	_check(menu.is_visible_in_tree() and not menu.over_battle and not menu.slot_marks["slot4"].visible,"from the main menu")
	menu.back_button.pressed.emit()
	await _settle()
	_check(main.home_menu.is_visible_in_tree() and not command.visible,"back to the main menu")
	main._load_saved_match("user://tarvoka_campaign_c02_v1.json")
	_check(main.board.state == kept,"only the slots are loaded")

func _damaged() -> void:
	for suffix in ["",".bak"]:
		var file := FileAccess.open(Slots.PATHS["slot5"]+suffix,FileAccess.WRITE)
		file.store_string("{ not a battle")
		file.close()
	main._open_saved_matches_from_home()
	await _settle()
	_check(menu.slot_statuses["slot5"].text == "DAÑADA" and not menu.slot_buttons["slot5"].visible,"a broken file is told, not loaded")
	_check(Slots.used("slot5") and Slots.first_free() == "","and is not taken for free")
	main._open_saved_matches_from_battle(true)
	await _settle()
	menu.slot_buttons["slot5"].pressed.emit()
	await _settle()
	_check(menu.confirmation_panel.visible and _bytes("slot5") == "{ not a battle","replacing it is asked as well")
	menu.cancel_load_button.pressed.emit()
	menu.back_button.pressed.emit()
	await _settle()
	# A memo that means nothing.
	for words in ["{","[]","{\"slot\":7}","{\"slot\":\"auto\"}","{\"slot\":\"slot9\"}"]:
		var file := FileAccess.open(Slots.MEMO,FileAccess.WRITE)
		file.store_string(words)
		file.close()
		_check(Slots.current() == "","memo "+words)
	Slots.remember("slot3")
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(Slots.PATHS["slot3"]+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Slots.PATHS["slot3"]+suffix))
	_check(Slots.current() == "" and Slots.first_free() == "slot3","nor one of a slot that is gone")

func _refused() -> void:
	await _open_command()
	var before := _all()
	main.board._ai_running = true
	command.command_buttons["save"].pressed.emit()
	_check(_all() == before and command.info_label.text.contains("turno enemigo"),"not in the middle of the rival's turn")
	main._open_saved_matches_from_battle(true)
	_check(not menu.visible and command.info_label.text.contains("turno enemigo"),"nor choosing the slot")
	main.board._ai_running = false
	main.lan_match = Node.new()
	command.command_buttons["save"].pressed.emit()
	_check(_all() == before and command.info_label.text.contains("Wi-Fi"),"nor a match over Wi-Fi")
	for saving in [true,false]:
		main._open_saved_matches_from_battle(saving)
		_check(not menu.visible and command.visible,"which cannot be left by loading either")
	main.lan_match.free()
	main.lan_match = null

# What the thumbnail draws, against the sight of the player.
func _fog() -> void:
	main.fog_picker.select(1)
	await _new_battle()
	var state: Dictionary = main.board.state
	_check(Visibility.enabled(state),"a battle with fog")
	main._save_in_slot("slot3")
	main._open_saved_matches_from_battle(false)
	await _settle()
	var view: Dictionary = menu.slot_previews["slot3"].view
	var sight: Dictionary = Visibility.sight_snapshot(state,0)
	var unknown: int = view["tiles"].filter(func(tile): return tile["kind"] == "unknown").size()
	_check(unknown == view["tiles"].size()-sight["explored"].size() and unknown > 0,"unexplored ground stays dark: %d" % unknown)
	var rivals: int = state["units"].filter(func(unit): return unit["faction"] == 1 and Visibility.sees(state,0,sight["visible"],unit)).size()
	_check(view["units"].filter(func(unit): return not unit["own"]).size() == rivals and rivals < state["units"].filter(func(unit): return unit["faction"] == 1).size(),"and hidden rivals are not drawn")
	menu.back_button.pressed.emit()
	await _settle()

func _run() -> void:
	if not Storage.begin("save_slots"):
		push_error("Requires an isolated profile")
		quit(1)
		return
	root.size = Vector2i(1280,720)
	_names()
	_dates()
	await _open_main()
	main.economy_picker.select(1)
	main.roster_picker.select(2)
	await _one_touch()
	await _choose()
	await _full()
	await _load()
	await _damaged()
	await _refused()
	await _fog()
	main.free()
	print("%s save slots: %d checks, %d failures" % ["PASS" if failures == 0 and checks >= 70 else "FAILED",checks,failures])
	quit(1 if failures else 0)