extends SceneTree

# Android, 21-dic: the first 3D opening froze the screen for seconds while it
# built every unit model. They are now prepared one per frame under a progress
# screen: read from their files (UnitArtShelf.gd) or, for a kind without one,
# built. Checks: the same battle opens, no single frame holds all the work,
# hidden enemies never influence it, leaving cancels it, and a second battle
# with the same units opens without the screen.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Shelf = preload("res://scripts/ui/UnitArtShelf.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
var failures := 0
var checks := 0
var main: Control

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("battle loading: " + label)

func _screen_visible() -> bool:
	return is_instance_valid(main._battle_loading) and main._battle_loading.visible

func _run() -> void:
	root.size = Vector2i(1280, 720)
	main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	board.ai_enabled = false
	main._default_high_quality_3d = true
	board.new_game(0, false, true, false, false, true, true, 0, 7, Vector2i(24, 18), {}, "clear", true, "temperate")
	board.state["fog_enabled"] = true
	# A hidden enemy of a role nobody else has.
	board.state["units"].append(Roles.make_unit("N890", 1, Vector2i(23, 17), "ew"))
	board.state = load("res://scripts/core/BattleSession.gd").Visibility.update_exploration(board.state)
	var before: Dictionary = board.state.duplicate(true)
	var pending: Array = Terrain.pending_models(board.state, 0, true)
	_check(pending.size() >= 3, "the opening army needs models: %d" % pending.size())
	for item in pending:
		_check(item["key"][0] != "ew", "a hidden enemy is never prepared")
	# The work list depends on nothing the viewer cannot see.
	var blind: Dictionary = board.state.duplicate(true)
	blind["units"] = blind["units"].filter(func(u): return u["faction"] == 0)
	_check(Terrain.pending_models(blind, 0, true).map(func(i): return i["key"]) == pending.map(func(i): return i["key"]), "same work with or without hidden enemies")
	_check(pending.any(func(i): return i["key"][0] == "tank"), "the tank is on the list")
	# Leaving before it ends cancels it.
	main._default_live_3d = true
	main._schedule_default_battle_3d()
	await process_frame
	await process_frame
	_check(_screen_visible(), "progress screen shown")
	_check(not is_instance_valid(main.battle_3d_view) or not main.battle_3d_view.visible, "battle waits for its models")
	# What the card tells: own army, both sides, advice. Never the enemy army.
	var card = main._battle_loading.card
	var told := func() -> Array:
		var words: Array = card.find_children("*", "Label", true, false).filter(func(l): return l != card.tip_text and l != card.tip_name).map(func(l): return l.text)
		words.append(card._tips.duplicate(true))
		return words
	_check(card.is_visible_in_tree() and card.army.get_child_count() > 0 and not card.mission.text.is_empty(), "the card presents the battle")
	_check(card.tip_count() > card.GENERAL_TIPS.size() and not card.tip_text.text.is_empty(), "advice about the own army")
	var full: Array = told.call()
	card.present(blind, 0, false)
	_check(told.call() == full, "the card does not depend on the rival army")
	var tip: String = card.tip_text.text
	main._battle_loading._tip_since = Time.get_ticks_msec() - main._battle_loading.TIP_MS
	main._battle_loading._narrate()
	_check(card.tip_text.text != tip, "advice rotates while waiting")
	card.present(board.state, -1, false)
	_check(card.army.get_child_count() == 0, "no army shown while no player holds the device")
	main._close_live_3d_for_navigation()
	await process_frame
	await process_frame
	_check(not _screen_visible(), "leaving closes the progress screen")
	_check(not is_instance_valid(main.battle_3d_view) or not main.battle_3d_view.visible, "leaving cancels the opening")
	# Full opening.
	main._schedule_default_battle_3d()
	var last := -1.0
	var frames := 0
	var most := 0
	var built := Cache.misses + Shelf.reads
	while frames < 200 and not (is_instance_valid(main.battle_3d_view) and main.battle_3d_view.visible):
		await process_frame
		frames += 1
		if _screen_visible() and not main._battle_loading.revealing():
			_check(main._battle_loading.bar.value >= last, "progress never goes back")
			last = main._battle_loading.bar.value
			most = maxi(most, Cache.misses + Shelf.reads - built)
		built = Cache.misses + Shelf.reads
	_check(is_instance_valid(main.battle_3d_view) and main.battle_3d_view.visible, "the battle opens")
	_check(_screen_visible() and main._battle_loading.revealing(), "the first drawing happens under the screen")
	var shown := frames
	# Bounded by the kinds of shader, not by the speed of the machine.
	_check(main._battle_loading._pieces.size() <= 120, "%d drawing steps" % main._battle_loading._pieces.size())
	print("drawing steps ", main._battle_loading._pieces.size(), ", meshes drawn together at the end ", main._battle_loading._rest.size())
	while frames < shown + 125 and _screen_visible():
		await process_frame
		frames += 1
		_check(main._battle_loading.bar.value >= last, "progress never goes back while drawing")
		last = main._battle_loading.bar.value
	_check(not _screen_visible(), "progress screen gone at the end")
	_check(most == 1, "one model per frame, got %d" % most)
	# Whatever its colours: nobody waits when the rival's comes out of the fog.
	var alone: Dictionary = board.state.duplicate(true)
	alone["fog_enabled"] = false
	alone["units"] = []
	Terrain.build(alone, "", 0, false, false, false, false, false, true).free()
	built = Cache.misses + Shelf.reads
	for faction in 2:
		alone["units"] = [Roles.make_unit("N891", faction, Vector2i(3, 3), "tank")]
		_check(Terrain.pending_models(alone, 0, true).is_empty(), "tank of side %d ready for first contact" % faction)
		var model: Node3D = Terrain.build(alone, "", 0, false, false, false, false, false, true)
		_check(model.get_node_or_null("Unidad3D_N891") != null, "and there it is")
		model.free()
	_check(Cache.misses + Shelf.reads == built, "without reading or building another one")
	_check(last > 0.9, "progress advanced: %.2f" % last)
	_check(board.state == before, "preparing never changes the battle")
	var opened: Dictionary = main.battle_3d_view._scene.get_meta("render_stats")["units"]
	var fresh: Node3D = Terrain.build(board.state, "", 0, false, false, false, false, false, true)
	var hidden := 0
	for child in fresh.get_children():
		var live: Node = main.battle_3d_view._scene.get_node_or_null(NodePath(str(child.name)))
		if child is Node3D and live is Node3D and child.visible and not live.visible:
			hidden += 1
	_check(hidden == 0, "%d parts of the scene left hidden" % hidden)
	var uncovered := 0
	for mesh in main.battle_3d_view._scene.find_children("*", "GeometryInstance3D", true, false):
		var twin: Node = fresh.get_node_or_null(main.battle_3d_view._scene.get_path_to(mesh))
		if mesh.layers == 0 and not (twin is GeometryInstance3D and twin.layers == 0):
			uncovered += 1
	_check(uncovered == 0, "%d meshes left without drawing" % uncovered)
	var direct: Dictionary = fresh.get_meta("render_stats")["units"]
	for key in ["visible", "detailed", "native_models", "hidden_enemies", "fallback_markers"]:
		_check(opened[key] == direct[key], "%s: %s instead of %s" % [key, opened[key], direct[key]])
	fresh.free()
	# Everything is ready now: no screen the second time.
	main.battle_3d_view.close_view()
	await process_frame
	main._schedule_default_battle_3d()
	await process_frame
	await process_frame
	_check(main.battle_3d_view.visible and not _screen_visible(), "second opening is direct")
	main.queue_free()
	await process_frame
	if failures == 0:
		print("PASS battle loading: %d checks" % checks)
	quit(mini(failures, 1))