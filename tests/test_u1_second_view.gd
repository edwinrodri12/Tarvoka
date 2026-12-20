extends SceneTree

# U1 #1857 second view: rule-derived strengths/weaknesses and an exact
# range diagram in the full unit card. Nothing invented (no area damage),
# no state mutation, readable at 560x280.
const Storage = preload("res://tests/qa_isolated_user_data.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Detail = preload("res://scripts/ui/UnitDetailData.gd")
const DetailPanel = preload("res://scripts/ui/UnitDetailPanel.gd")
const Diagram = preload("res://scripts/ui/UnitRangeDiagram.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("U1 SECOND VIEW: " + label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not Storage.begin("u1_second_view"):
		push_error("u1_second_view requires an isolated QA profile")
		quit(1)
		return
	for modern in [true, false]:
		for role in Tactics.all_roles():
			var profile: Dictionary = Tactics.for_role(role, modern)
			if profile.is_empty():
				continue
			_check_assessment(role, profile)
			_check_diagram(role, profile)
	await _check_panel()
	if failures == 0:
		print("PASS U1 second view: %d checks" % checks)
		quit(0)
	else:
		push_error("U1 SECOND VIEW: %d of %d checks failed" % [failures, checks])
		quit(1)

func _has(lines: Array, fragment: String) -> bool:
	for line in lines:
		if str(line).contains(fragment):
			return true
	return false

func _check_assessment(role: String, p: Dictionary) -> void:
	var s: Array = p["strengths"]
	var w: Array = p["weaknesses"]
	check(not s.is_empty() and not w.is_empty() or not s.is_empty(), "%s has an assessment" % role)
	for line in s + w:
		check(not str(line).to_lower().contains("área") and not str(line).to_lower().contains("area"), "%s never claims area damage" % role)
	for bonus in p["bonuses"]:
		check(_has(s, "+%d ATQ contra %s" % [int(bonus["amount"]), str(bonus["label"])]), "%s bonus line %s" % [role, bonus["label"]])
	check(_has(w, "Sin armas") == (not bool(p["armed"])), "%s unarmed line" % role)
	check(_has(w, "un solo uso") == (bool(p["armed"]) and bool(p["one_way"])), "%s one-way line" % role)
	var blind: bool = bool(p["armed"]) and int(p["range_min"]) > 1
	check(_has(w, "vulnerable de cerca") == blind, "%s blind-zone line" % role)
	var silent: bool = bool(p["armed"]) and not bool(p["one_way"]) and int(p["reaction_pct"]) <= 0
	check(_has(w, "No responde cuando le atacan") == silent, "%s no-reaction line" % role)
	check(_has(s, "Captura instalaciones") == bool(p["can_capture"]), "%s capture line" % role)
	check(_has(s, "Visión %d" % int(p["vision"])) == (int(p["vision"]) > Tactics.BASE_VISION), "%s vision line" % role)
	for counter in p["countered_by"]:
		check(int(Roles.BONUSES[counter["role"]][role]) == int(counter["amount"]), "%s counter %s is a real bonus" % [role, counter["role"]])
		check(_has(w, "%s tiene +%d ATQ" % [str(counter["label"]), int(counter["amount"])]), "%s counter line %s" % [role, counter["role"]])
	var expected_counters := 0
	for attacker in Roles.BONUSES:
		if Roles.BONUSES[attacker].has(role):
			expected_counters += 1
	check(p["countered_by"].size() == expected_counters, "%s counters complete" % role)
	check(_has(w, "La pueden atacar") == (not p["threatened_by"].is_empty()), "%s threat line" % role)

func _ring_total(low: int, high: int) -> int:
	var total := 0
	for d in range(low, high + 1):
		total += 4 * d
	return total

func _check_diagram(role: String, p: Dictionary) -> void:
	var view = Diagram.new()
	view.configure(int(p["move"]), int(p["range_min"]), int(p["range_max"]), bool(p["armed"]), bool(p["one_way"]))
	var r: int = view.radius()
	var armed: bool = bool(p["armed"])
	var low: int = int(p["range_min"])
	var high: int = int(p["range_max"])
	var move: int = int(p["move"])
	if r >= high and armed:
		check(view.count_kind("attack") == _ring_total(low, high), "%s attack cells exact" % role)
		check(view.count_kind("blind") == _ring_total(1, low - 1), "%s blind cells exact" % role)
	if r >= move:
		check(view.count_kind("move") == _ring_total(1, move), "%s move cells exact" % role)
	check(view.count_kind("unit") == 1, "%s single unit cell" % role)
	if not armed:
		check(view.count_kind("attack") == 0 and view.count_kind("blind") == 0, "%s unarmed draws no attack" % role)
	else:
		# Same geometry as the engine's attack authority, cell by cell.
		var attacker: Dictionary = Roles.make_unit("A", 0, Vector2i(8, 8), role)
		var target_domain: String = ""
		for entry in p["targets"]:
			if bool(entry["allowed"]):
				target_domain = str(entry["domain"])
				break
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var defender := {"pos":Vector2i(8 + x, 8 + y), "domain":target_domain}
				var engine: bool = Turns.in_attack_range(attacker, defender)
				check(("attack" in view.cell_kinds(Vector2i(x, y))) == engine, "%s cell (%d,%d) matches Turns.in_attack_range" % [role, x, y])
	var legend: String = "\n".join(view.legend())
	check(legend.contains("un solo objetivo, sin daño en área") == armed, "%s legend single target" % role)
	check(legend.contains("Zona sin disparo") == (armed and low > 1), "%s legend blind zone" % role)
	check(legend.contains("Sin armas") == (not armed), "%s legend unarmed" % role)
	view.free()

func _terrain() -> Array:
	var rows: Array = []
	for y in range(8):
		var row: Array = []
		for x in range(10):
			row.append("water" if x < 2 else "road" if y == 3 else "plain")
		rows.append(row)
	return rows

func _check_panel() -> void:
	var panel = DetailPanel.new()
	root.add_child(panel)
	await process_frame
	panel.size = Vector2(560, 280)
	var shown := 0
	for role in Tactics.all_roles():
		var unit: Dictionary = Roles.make_unit("U", 0, Vector2i(5, 5), role)
		if unit.is_empty():
			continue
		if Domains.domain(unit) == Domains.NAVAL:
			unit["pos"] = Vector2i(0, 5)
		var state: Dictionary = Session.start([unit, Roles.make_unit("E", 1, Vector2i(9, 0), "line")], _terrain(), 0, false)
		if state.is_empty():
			continue
		var before: Dictionary = state.duplicate(true)
		var data: Dictionary = Detail.inspect(state, "U", 0)
		check(state == before, "%s inspect does not mutate" % role)
		if data.is_empty():
			continue
		var live: Dictionary = {}
		for item in state["units"]:
			if item["id"] == "U":
				live = item
		var profile: Dictionary = Tactics.for_role(role, false)
		check(data["strengths"] == profile["strengths"] and data["weaknesses"] == profile["weaknesses"], "%s card uses the shared assessment" % role)
		var diagram: Dictionary = data["range_diagram"]
		check(diagram["move"] == int(live.get("move_points", 0)) and diagram["min"] == int(live.get("attack_min_range", 1)) and diagram["max"] == int(live.get("attack_range", 1)), "%s diagram uses live unit values" % role)
		panel.bind_dossier(data)
		await process_frame
		check(panel.visible and panel.range_section.visible, "%s second view visible" % role)
		check(panel.range_legend.text == "\n".join(panel.range_diagram.legend()), "%s legend bound" % role)
		check(panel.strengths_label.text.split("\n").size() == data["strengths"].size(), "%s strengths bound" % role)
		check(panel.close_button.is_visible_in_tree() and panel.close_button.get_global_rect().size.y >= 44.0, "%s close reachable at 560x280" % role)
		check(state == before, "%s binding does not mutate" % role)
		shown += 1
	check(shown >= 16, "panel exercised for many roles (%d)" % shown)
	panel.bind_dossier({})
	check(not panel.visible and not panel.range_section.visible and panel.strengths_label.text.is_empty(), "invalid projection clears second view")
	panel.queue_free()
	await process_frame
