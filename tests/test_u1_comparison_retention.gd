extends SceneTree

# U1 #1857: the A/B production comparison keeps the player's picks when
# credits or the turn change at the same factory; it resets only when the
# factory (or its kind) changes. Browsing never mutates the game state.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const CompareData = preload("res://scripts/ui/UnitComparisonData.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("U1 A/B RETENTION: " + label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# GLES creates its shader cache before this script starts.
	var isolated := Storage.begin("u1_comparison_retention") if DisplayServer.get_name()=="headless" else Profile.begin([Slots.AUTO_PATH,Slots.MANUAL_PATH])
	if not isolated:
		push_error("u1_comparison_retention requires an isolated QA profile")
		quit(1)
		return
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board: Control = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	board.new_game(0,false,false,false,true,true,true)
	var menu: Control = main.command_menu
	menu.simple_catalog = false # the A/B comparator stays available behind this flag
	# Use the factory of the side to move with the most candidates.
	var side: int = int(board.state["faction"])
	var best := Vector2i(-1,-1)
	var best_count := 0
	for site in board.state["economy"]["sites"]:
		if int(site["owner"]) != side:
			continue
		board.selected_factory_pos = site["pos"]
		menu.open_for(board,"Produccion")
		# A city produces nothing: the menu opens another installation instead.
		if board.selected_factory_pos != site["pos"]:
			continue
		if menu.production_purchase_buttons.size() > best_count:
			best_count = menu.production_purchase_buttons.size()
			best = site["pos"]
	check(best_count >= 3, "a factory offers at least three roles (%d)" % best_count)
	board.selected_factory_pos = best
	menu.open_for(board,"Produccion")
	var roles: Array = menu.production_purchase_buttons.keys()
	if roles.size() < 3:
		_finish()
		return
	# Deliberately not the defaults (first and second).
	var a: String = str(roles[roles.size()-1])
	var b: String = str(roles[1])
	menu._select_production_role(a)
	menu._compare_production_role(b)
	check(menu.selected_catalog_role == a and menu.comparison_catalog_role == b, "picks applied")
	var label_before: String = menu.production_selection_label.text

	# 1) Credits change: from broke to rich and back. Availability follows
	# the authoritative quote, the picks do not move.
	var credits: Array = board.state["economy"]["credits"]
	var original_credits: int = int(credits[side])
	for amount in [0, Economy.cost(a) - 1, Economy.MAX_CREDITS, original_credits]:
		board.state["economy"]["credits"][side] = amount
		var before: Dictionary = board.state.duplicate(true)
		menu.refresh()
		if not menu.production_purchase_buttons.has(a):
			check(false, "A row exists after refresh (%d)" % amount)
			continue
		check(menu.selected_catalog_role == a and menu.comparison_catalog_role == b, "picks kept with %d credits" % amount)
		check(menu.production_selection_label.text == label_before, "A/B label kept with %d credits" % amount)
		var expected: Dictionary = CompareData.candidate(board.state,best,a,side)
		check(menu.production_purchase_buttons[a].disabled == not bool(expected.get("available",false)), "A availability follows credits (%d)" % amount)
		check(board.state == before, "refresh does not mutate state (%d credits)" % amount)

	# 1b) A live credit change during play (the per-frame refresh path, not
	# an explicit reopen) keeps the reading position of the production list
	# and of the A/B comparison, and still keeps the picks.
	root.size = Vector2i(960,540)
	menu.open_for(board,"Produccion")
	await process_frame
	await process_frame
	var offsets: Dictionary = {}
	for key in ["list","comparison"]:
		var scroll: ScrollContainer = menu.production_list_scroll if key == "list" else menu.production_compare_scroll
		var bar: VScrollBar = scroll.get_v_scroll_bar()
		var offset: int = mini(90,int(bar.max_value-bar.page))
		if offset > 0:
			scroll.scroll_vertical = offset
			offsets[key] = offset
	check(offsets.has("comparison"), "A/B comparison scrolls at 960x540")
	for amount in [0, Economy.MAX_CREDITS, original_credits]:
		board.state["economy"]["credits"][side] = amount
		var live_before: Dictionary = board.state.duplicate(true)
		main._process(0.0)
		for i in range(3):
			await process_frame
		check(menu.selected_catalog_role == a and menu.comparison_catalog_role == b, "picks kept on live credit change (%d)" % amount)
		for key in offsets:
			var scroll: ScrollContainer = menu.production_list_scroll if key == "list" else menu.production_compare_scroll
			check(scroll.scroll_vertical == offsets[key], "%s scroll kept on live credit change (%d): %d" % [key, amount, scroll.scroll_vertical])
		check(board.state == live_before, "live refresh does not mutate state (%d)" % amount)

	# 2) Turn change at the same factory (economy turn advances; the side
	# to move is restored so the same player browses again).
	for step in range(2):
		board.state["economy"]["turn"] = int(board.state["economy"]["turn"]) + 1
		menu.refresh()
		check(menu.selected_catalog_role == a and menu.comparison_catalog_role == b, "picks kept after turn advance %d" % step)

	# 3) Closing and reopening the same factory keeps the picks.
	menu.open_for(board,"Produccion")
	check(menu.selected_catalog_role == a and menu.comparison_catalog_role == b, "picks kept on reopen")

	# 4) Another factory resets to its own defaults; returning starts fresh.
	var other_index := -1
	for index in range(menu.production_site_positions.size()):
		if menu.production_site_positions[index] != best:
			other_index = index
			break
	if other_index >= 0:
		menu._change_production_site(other_index)
		check(menu.selected_catalog_role != a or menu.comparison_catalog_role != b, "another factory does not inherit picks")
		var filtered: Array = menu.production_purchase_buttons.keys()
		check(filtered.is_empty() or menu.selected_catalog_role == str(filtered[0]), "another factory starts at its first role")
	_finish()

func _finish() -> void:
	if DisplayServer.get_name()!="headless" and not Profile.finish():
		push_error("Unexpected renderer profile")
		quit(1)
		return
	if failures == 0:
		print("PASS U1 A/B comparison retention: %d checks" % checks)
		quit(0)
	else:
		push_error("U1 A/B RETENTION: %d of %d checks failed" % [failures, checks])
		quit(1)
