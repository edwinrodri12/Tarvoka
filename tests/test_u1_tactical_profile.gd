extends SceneTree

# U1 #1857: the shared tactical profile must equal the engine's own rules for
# all 32 roles, never mutate the catalogues and never expose private state.
const Profile = preload("res://scripts/core/UnitTacticalProfile.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Actions = preload("res://scripts/core/BattleActions.gd")
const Doctrine = preload("res://scripts/core/CombatDoctrine.gd")
const Weather = preload("res://scripts/core/Weather.gd")

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("U1 PROFILE: " + label)

func _snapshot() -> String:
	return var_to_str([Arsenal.PROFILES, Roles.PROFILES, Roles.BONUSES, Doctrine.PROFILES, Logistics.CAPACITIES, Economy.COSTS, Actions.ONE_WAY_ROLES])

# Purchase comparison, dossier data and dossier card show the same text.
func _check_consumers() -> void:
	var CompareData = load("res://scripts/ui/UnitComparisonData.gd")
	var DossierData = load("res://scripts/ui/UnitDossierData.gd")
	var DossierView = load("res://scripts/ui/UnitDossierView.gd")
	var Session = load("res://scripts/core/BattleSession.gd")
	var Scenarios = load("res://scripts/core/Scenarios.gd")
	var state: Dictionary = Session.start([
		Roles.make_unit("OWN", 0, Vector2i(1, 2), "line"),
		Roles.make_unit("FOE", 1, Vector2i(3, 2), "attack_heli")
	], Scenarios.terrain(0), 0, false, false, true, true)
	check(not state.is_empty(), "modern economy state")
	if state.is_empty():
		return
	var frozen: Dictionary = state.duplicate(true)
	var checked := 0
	var expected_roles := 0
	var producers: Array = state["economy"]["sites"].filter(func(s): return int(s.get("owner", -1)) == 0).map(func(s): return s["kind"])
	for role in Arsenal.ORDER:
		if Economy.producer_for(role, true) in producers:
			expected_roles += 1
	for site in state["economy"]["sites"]:
		if int(site.get("owner", -1)) != 0 or site["kind"] == "city":
			continue
		for role in Arsenal.ORDER:
			if Economy.producer_for(role, true) != site["kind"]:
				continue
			var record: Dictionary = CompareData.candidate(state, site["pos"], role, 0)
			var p: Dictionary = Profile.for_role(role, true)
			check(not record.is_empty(), "purchase candidate %s" % role)
			if record.is_empty():
				continue
			for key in ["attack_text", "range_text", "moves_text", "armed", "one_way"]:
				check(record[key] == p[key], "purchase %s %s equals profile" % [role, key])
			check(record["tactical_lines"] == p["summary_lines"], "purchase %s lines" % role)
			checked += 1
	# Scenario 0 has no shipyard: the 8 naval roles are verified by the
	# per-role rule checks above, not quoted here.
	check(checked == expected_roles and checked >= 19, "every role of the map's producers quoted (%d of %d)" % [checked, expected_roles])
	var invalid := Vector2i(-1, -1)
	var own: Dictionary = DossierData.inspect(state, "OWN", "", invalid, invalid, 0)
	var foe: Dictionary = DossierData.inspect(state, "", "FOE", invalid, invalid, 0)
	var heli: Dictionary = Profile.for_role("attack_heli", true)
	check(own.get("tactics", []) == [Profile.for_role("line", true)["attack_text"], Profile.for_role("line", true)["range_text"], Profile.for_role("line", true)["moves_text"]], "own dossier tactics from profile")
	check(foe.get("tactics", []) == [heli["attack_text"], heli["range_text"], heli["moves_text"]], "visible enemy dossier tactics from role profile")
	for compact in [false, true]:
		var card = DossierView.new()
		card.compact = compact
		root.add_child(card)
		await process_frame
		card.bind_dossier(foe)
		var expected: String = "\n".join(PackedStringArray(foe["tactics"].slice(0, 2 if compact else 3)))
		check(card._tactics.visible and card._tactics.text == expected, "dossier card shows tactics compact=%s" % str(compact))
		check(not card._details.text.contains("Munición") and not card._details.text.contains("Combustible"), "enemy card hides supplies compact=%s" % str(compact))
		card.bind_dossier({})
		check(not card._tactics.visible and card._tactics.text.is_empty(), "cleared card hides tactics")
		card.free()
	check(state == frozen, "consumers never mutate the battle")

func _initialize() -> void:
	var before := _snapshot()
	var roles: Array = Profile.all_roles()
	check(roles.size() == 32, "32 playable roles (got %d)" % roles.size())
	var defenders: Array = []
	for role in roles:
		defenders.append(Roles.make_unit("D", 1, Vector2i(1, 1), role))
	for modern in [true, false]:
		for role in roles:
			var p: Dictionary = Profile.for_role(role, modern)
			var unit: Dictionary = Roles.make_unit("U", 0, Vector2i.ZERO, role)
			var tag := "%s modern=%s" % [role, str(modern)]
			check(not p.is_empty(), "profile exists " + tag)
			if p.is_empty():
				continue
			for pair in [["hp","hp"],["attack","attack"],["defense","defense"],["move","move_points"],["vision","vision"],["range_min","attack_min_range"],["range_max","attack_range"]]:
				check(int(p[pair[0]]) == int(unit.get(pair[1], -99)), "%s %s equals make_unit" % [tag, pair[0]])
			check(p["domain"] == Domains.domain(unit), "domain " + tag)
			var armed: bool = int(unit["attack"]) > 0 and not Domains.targets(unit).is_empty()
			check(p["armed"] == armed, "armed " + tag)
			for defender in defenders:
				var expected: bool = armed and Domains.can_attack(unit, defender)
				var shown := false
				for entry in p["targets"]:
					if entry["domain"] == Domains.domain(defender):
						shown = entry["allowed"]
				check(shown == expected, "%s vs %s target permission equals Domains.can_attack" % [tag, defender["role"]])
			for kind in Rules.TERRAIN_COST:
				check(int(p["passable"][kind]) == Rules.movement_cost_for(kind, Domains.domain(unit)), "%s cost on %s" % [tag, kind])
			check(p["traction"] == Weather.traction(unit), "traction " + tag)
			check(p["road_fast"] == (modern and Logistics.road_fast(unit)), "road speed " + tag)
			check(p["one_way"] == (role in Actions.ONE_WAY_ROLES), "one-way " + tag)
			check(p["area_damage"] == false, "no area damage without a rule " + tag)
			check(p["can_capture"] == Economy.can_capture(unit), "capture " + tag)
			check(int(p["price"]) == Economy.cost(role), "price " + tag)
			check(p["producer"] == Economy.producer_for(role, modern), "producer " + tag)
			check(int(p["ammo_capacity"]) == (Logistics.ammo_capacity(role) if modern else 0), "ammo capacity " + tag)
			check(int(p["fuel_capacity"]) == (Logistics.fuel_capacity(role) if modern else 0), "fuel capacity " + tag)
			check(int(p["blind_zone"]) == (maxi(0, int(unit["attack_min_range"]) - 1) if armed else 0), "blind zone " + tag)
			if not armed:
				check(str(p["attack_text"]).begins_with("Sin armas"), "unarmed says Sin armas " + tag)
				check(int(p["reaction_pct"]) == 0, "unarmed never responds " + tag)
			if role in Actions.ONE_WAY_ROLES:
				check(int(p["reaction_pct"]) == 0, "one-way never responds " + tag)
				check(str(p["range_text"]).contains("se consume"), "one-way text " + tag)
			for threat in p["threatened_by"]:
				var attacker: Dictionary = Roles.make_unit("T", 1, Vector2i.ZERO, threat)
				check(Domains.can_attack(attacker, unit) and int(attacker["attack"]) > 0, "%s threat %s is real" % [tag, threat])
			for other in (Arsenal.ORDER if modern else Roles.ORDER):
				var attacker: Dictionary = Roles.make_unit("T", 1, Vector2i.ZERO, other)
				if int(attacker["attack"]) > 0 and Domains.can_attack(attacker, unit):
					check(other in p["threatened_by"], "%s lists threat %s" % [tag, other])
			for bonus in p["bonuses"]:
				var target: Dictionary = Roles.make_unit("B", 1, Vector2i.ZERO, bonus["role"])
				check(Roles.role_bonus(unit, target) == int(bonus["amount"]), "%s bonus vs %s" % [tag, bonus["role"]])
			check(Profile.for_role(role, modern) == p, "deterministic " + tag)
			for line in p["summary_lines"]:
				check(line is String and not str(line).is_empty(), "summary line text " + tag)
	# Worked examples from docs/RELEVO_ANDROID.md (U1).
	var a07: Dictionary = Profile.for_role("fighter", true)
	check(a07["code"] == "A07" and a07["price"] == 1000 and a07["move"] == 8 and a07["vision"] == 5, "A07 cost 1000, move 8, vision 5")
	check(a07["range_min"] == 1 and a07["range_max"] == 2, "A07 range 1-2")
	check(str(a07["attack_text"]) == "Puede atacar: Tierra, Aire · No puede atacar: Mar", "A07 attacks air and ground, not naval")
	check(str(a07["moves_text"]).begins_with("Se mueve por: aire"), "A07 moves by air")
	var a01: Dictionary = Profile.for_role("uav_recon", true)
	check(not a01["armed"] and str(a01["attack_text"]).begins_with("Sin armas") and a01["range_text"] == "Alcance: —", "A01 recon without weapons")
	var a02: Dictionary = Profile.for_role("fpv", true)
	check(a02["one_way"] and str(a02["attack_text"]) == "Puede atacar: Tierra · No puede atacar: Aire, Mar", "A02 one-way ground strike")
	var tank: Dictionary = Profile.for_role("tank", true)
	check(str(tank["moves_text"]).contains("carretera ½") and str(tank["moves_text"]).contains("no entra en agua"), "tank road speed and no water")
	var mlrs: Dictionary = Profile.for_role("mlrs", true)
	check(str(mlrs["range_text"]).contains("no dispara a 2 o menos"), "MLRS blind zone stated")
	var ship: Dictionary = Profile.for_role("destroyer", true)
	check(str(ship["moves_text"]).contains("solo casillas de agua"), "destroyer moves only on water")
	# A visible enemy exposes only its role-based public profile.
	var enemy: Dictionary = Roles.make_unit("E", 1, Vector2i(2, 2), "attack_heli")
	enemy["ammo"] = 1
	enemy["fuel"] = 3
	enemy["acted"] = true
	var public: Dictionary = Profile.for_unit(enemy, true)
	check(public == Profile.for_role("attack_heli", true), "enemy profile depends on role only")
	for key in ["ammo", "fuel", "acted", "moved", "pos", "id"]:
		check(not public.has(key), "enemy profile omits private %s" % key)
	check(Profile.for_unit(Roles.make_unit("F", 0, Vector2i.ZERO, "tank"), true) == Profile.for_unit(Roles.make_unit("G", 1, Vector2i(3, 3), "tank"), true), "profile independent of faction and position")
	# Edits to a returned profile never leak into the catalogues or later calls.
	var edited: Dictionary = Profile.for_role("sam", true)
	edited["targets"][0]["allowed"] = true
	edited["passable"]["water"] = 1
	check(Profile.for_role("sam", true) != edited, "returned profile is a private copy")
	check(Profile.for_role("not_a_role", true).is_empty(), "unknown role gives empty profile")
	await _check_consumers()
	check(_snapshot() == before, "catalogues unchanged after every query")
	if failures == 0:
		print("PASS U1 tactical profile: %d checks" % checks)
		quit(0)
	else:
		push_error("U1 PROFILE: %d of %d checks failed" % [failures, checks])
		quit(1)
