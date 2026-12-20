extends SceneTree

# U1 #1857: the compact battle card says what the unit can hit and from how
# far without growing beyond its two-line footprint.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")
const Hud = preload("res://scripts/ui/ImmersiveBattleHud.gd")

const SIZES := [Vector2(960,540), Vector2(1280,720), Vector2(1600,720), Vector2(640,300)]

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("U1 HUD CARD: " + label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not Storage.begin("u1_hud_compact_card"):
		push_error("u1_hud_compact_card requires an isolated QA profile")
		quit(1)
		return
	_check_compact_texts()
	await _check_live_card()
	if failures == 0:
		print("PASS U1 HUD compact card: %d checks" % checks)
		quit(0)
	else:
		push_error("U1 HUD CARD: %d of %d checks failed" % [failures, checks])
		quit(1)

func _check_compact_texts() -> void:
	for role in Tactics.all_roles():
		var profile: Dictionary = Tactics.for_role(role)
		var text: String = str(profile.get("compact_text",""))
		check(text == Tactics.compact_text(profile), "%s cached compact text" % role)
		check(text.length() <= 44, "%s compact text is short (%d)" % [role, text.length()])
		if bool(profile["armed"]):
			check(text.begins_with("Ataca ") and text.contains("alc. %d" % int(profile["range_min"])), "%s names targets and range" % role)
			check(text.ends_with(" · un uso") == bool(profile["one_way"]), "%s one-way marker" % role)
			for entry in profile["targets"]:
				check(text.contains(str(entry["label"])) == bool(entry["allowed"]), "%s target %s" % [role, entry["label"]])
		else:
			check(text == "Sin armas · no ataca", "%s unarmed" % role)

func _check_live_card() -> void:
	var board := Board.new()
	board.ai_enabled = false
	board.size = Vector2(900,580)
	root.add_child(board)
	board.new_game(Scenarios.RANDOM_SCENARIO_ID,true,true,true,true,true,true,0,12345,Vector2i(24,18))
	var hud = Hud.new()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	hud.attach_board(board)
	hud.show()
	var economy: Dictionary = board.state.get("economy",{}) if board.state.get("economy") is Dictionary else {}
	var modern: bool = bool(economy.get("modern",false))
	var actor: Dictionary = {}
	for unit in board.state["units"]:
		if int(unit["faction"]) == int(board.state["faction"]) and int(unit["hp"]) > 0:
			actor = unit
			break
	check(not actor.is_empty(), "live scenario has an own unit")
	if actor.is_empty():
		return
	board.selected_id = str(actor["id"])
	board.inspected_cell = Vector2i(-1,-1)
	# Baseline: the same card with a two-line service forecast, which the
	# camp service already shows today.
	hud.refresh_from_board()
	hud.unit_stats.text = "PV 10  ·  ATQ 5  ·  DEF 2\nFin de turno: +2 PV · 40 cr."
	var baseline := {}
	for dims in SIZES:
		hud.size = dims
		hud.reflow_for_size(dims)
		await process_frame
		await process_frame
		baseline[dims] = hud.unit_panel.get_global_rect()
	var original_role: String = str(actor["role"])
	for role in Tactics.all_roles():
		actor["role"] = role
		var before: Dictionary = board.state.duplicate(true)
		hud.refresh_from_board()
		check(board.state == before, "%s refresh does not mutate state" % role)
		var profile: Dictionary = Tactics.for_unit(actor, modern)
		var lines: PackedStringArray = hud.unit_stats.text.split("\n")
		var has_extra: bool = not str(Report_service(board, actor)).is_empty()
		if not has_extra:
			check(lines.size() == 2 and lines[1] == str(profile["compact_text"]), "%s second line is the compact profile (%s)" % [role, hud.unit_stats.text])
		for key in ["attack_text","range_text","moves_text"]:
			check(hud.unit_panel.tooltip_text.contains(str(profile[key])), "%s tooltip has %s" % [role, key])
		for dims in SIZES:
			hud.size = dims
			hud.reflow_for_size(dims)
			await process_frame
			var rect: Rect2 = hud.unit_panel.get_global_rect()
			check(rect.size.y <= baseline[dims].size.y + 0.5 and rect.position.y >= baseline[dims].position.y - 0.5,
				"%s card keeps its footprint at %s (%s vs %s)" % [role, dims, rect, baseline[dims]])
			check(hud.unit_stats.get_line_count() <= 2, "%s stats wrap to <= 2 lines at %s (%d)" % [role, dims, hud.unit_stats.get_line_count()])
	actor["role"] = original_role
	hud.queue_free()
	board.queue_free()
	await process_frame

func Report_service(board: Control, actor: Dictionary) -> String:
	var hints = preload("res://scripts/core/TacticalHints.gd")
	var report = preload("res://scripts/ui/BattleReport.gd")
	var viewer: int = int(board.state["faction"])
	var text: String = hints.camp_service_summary(board.state, str(actor["id"]), viewer)
	if text.is_empty():
		var camp: Dictionary = report.camp_inspection(board.state, viewer, actor["pos"])
		if not camp.is_empty():
			text = "camp"
	return text
