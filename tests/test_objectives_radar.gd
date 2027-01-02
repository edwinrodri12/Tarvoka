extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Radar = preload("res://scripts/ui/ObjectivesRadarData.gd")
const RadarPanel = preload("res://scripts/ui/ObjectivesRadarPanel.gd")
const Sites = preload("res://scripts/ui/SiteOverlayData.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Alerts = preload("res://scripts/ui/TacticalAlertsData.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var terrain: Array = Scenarios.terrain(0)
    var tank: Dictionary = Roles.make_unit("T",0,Vector2i(1,2),"tank")
    Logistics.equip(tank)
    tank["ammo"] = 0
    tank["fuel"] = 0
    tank["hp"] = 2
    var own: Dictionary = Roles.make_unit("A",0,Vector2i(1,1),"line")
    var enemy: Dictionary = Roles.make_unit("X",1,Vector2i(8,5),"tank")
    Logistics.equip(enemy)
    enemy["ammo"] = 0
    enemy["fuel"] = 0
    enemy["hp"] = 2
    var battle: Dictionary = Session.start([own,tank,enemy],terrain,0,false,false,true,true)
    # Modern-mode setup equips units on spawn; simulate shortages AFTER spawn.
    for unit in battle["units"]:
        if str(unit.get("id","")) in ["T","X"]:
            unit["ammo"] = 0
            unit["fuel"] = 0
            unit["hp"] = 2
    var initial: Dictionary = battle.duplicate(true)
    var radar: Dictionary = Radar.build(battle)
    assert(radar["valid"])
    assert(radar["objective"] == "Neutralizar el ejército rival")
    assert(radar["relays"].is_empty())
    assert(radar["sites"].size() == battle["economy"]["sites"].size())
    assert(int(radar["income"]) == Economy.MODERN_CITY_INCOME)
    assert(int(radar["owned_cities"]) == 1)
    assert(int(radar["alert_count"]) == 1)
    assert(radar["alerts"][0]["id"] == "T")
    assert(str(radar["alerts"][0]["status"]).contains("MUNICIÓN AGOTADA"))
    assert(str(radar["alerts"][0]["status"]).contains("SIN COMBUSTIBLE"))
    assert(not str(radar).contains("X · "))
    assert(battle == initial)
    var rival_radar: Dictionary = Radar.build(battle,1)
    assert(rival_radar["alerts"].size() == 1)
    assert(rival_radar["alerts"][0]["id"] == "X")
    assert(not str(rival_radar["alerts"]).contains("T ·"))
    assert(int(rival_radar["owned_cities"]) == 1)
    assert(battle == initial)

    _check_public_radar_authority()
    _check_radar_sight_parity()
    _check_radar_army_identity()

    var relay_battle: Dictionary = Session.start([own,enemy],terrain,0,true,true,true,false)
    var relays: Dictionary = Radar.build(relay_battle)
    assert(relays["valid"])
    assert(str(relays["objective"]).contains("Señal táctica"))
    assert(relays["relays"].size() == relay_battle["control"]["nodes"].size())
    assert(relays.details.contains("al terminar tu turno"))
    var long_game:Dictionary = Session.start([own,enemy],terrain,1,true,true,true,true,true,"clear",false,true,20)
    long_game.control.scores = [11,13]
    var status:Dictionary = Radar.build(long_game,1)
    assert(status.objective.contains("13 / 20 · Rival 11"))
    assert(status.details.contains("unidad terrestre") and status.details.contains("al cerrar la ronda"))
    assert(Radar.build(long_game,0).objective.contains("11 / 20 · Rival 13"))
    long_game.control.scores[0] = -1
    assert(Radar.build(long_game,1).objective == "Control de relés")
    var fogged_unknown := 0
    for point in relays["relays"]:
        if point["owner"] == -2:
            fogged_unknown += 1
    assert(fogged_unknown > 0) # Relay positions are known; remote ownership is NOT.
    var hidden: Dictionary = Radar.build(relay_battle)
    assert(hidden["sites"].size() < relay_battle["economy"]["sites"].size())
    for item in hidden["sites"]:
        if item["owner"] == -2:
            assert(item["status"] == "Control sin confirmar")
    var far_city := Vector2i(7,1)
    relay_battle["explored"]["0"].append(far_city)
    var known: Dictionary = Radar.build(relay_battle)
    var found_unconfirmed := false
    for item in known["sites"]:
        if item["pos"] == far_city:
            found_unconfirmed = true
            assert(item["owner"] == -2)
            assert(item["status"] == "Control sin confirmar")
    assert(found_unconfirmed)
    var altered: Dictionary = relay_battle.duplicate(true)
    var site: Dictionary = Economy.site_at(altered["economy"],far_city)
    site["owner"] = -1
    assert(Radar.build(altered)["sites"] == known["sites"]) # No silent enemy ownership leak.

    var panel = RadarPanel.new()
    root.add_child(panel)
    panel.open_with_state(battle)
    assert(panel.visible)
    assert(panel.tabs.get_tab_count() == 3)
    assert(panel.overview_body.get_child_count() > 3)
    assert(panel.sites_body.get_child_count() > 3)
    assert(panel.alerts_body.get_child_count() > 1)
    panel.tabs.current_tab = 2
    panel.refresh_from_state(battle)
    assert(panel.tabs.current_tab == 2)
    var tapped_units: Array = []
    var tapped_sites: Array = []
    panel.locate_unit_requested.connect(func(uid: String): tapped_units.append(uid))
    panel.locate_site_requested.connect(func(cell: Vector2i,cat: String): tapped_sites.append([cell,cat]))
    panel.locate_unit_requested.emit("T")
    panel.locate_site_requested.emit(Vector2i(3,4),"site")
    assert(tapped_units == ["T"])
    assert(tapped_sites.size() == 1 and tapped_sites[0][1] == "site")
    panel.hide()
    panel.queue_free()

    var screen: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(screen)
    await process_frame
    var board = screen.board
    board.new_game(0,false,false,false,true,true)
    var save: Dictionary = board.state.duplicate(true)
    assert(screen.objectives_button != null and screen.compact_objectives_button != null)
    screen.compact_objectives_button.pressed.emit()
    assert(screen.objectives_panel.visible)
    assert(screen.objectives_scrim.visible)
    assert(screen.objectives_panel.tabs.get_tab_count() == 3)
    assert(board.state == save)
    screen.objectives_panel.tabs.current_tab = 2
    board.state["units"][0]["hp"] = 2
    var modified: Dictionary = board.state.duplicate(true)
    screen._process(0.0)
    assert(screen.objectives_panel.tabs.current_tab == 2)
    assert(screen.objectives_panel._data["alert_count"] >= 1)
    assert(board.state == modified)
    screen._locate_objective_unit("A")
    assert(board.selected_id == "A")
    assert(not screen.objectives_panel.visible and not screen.objectives_scrim.visible)
    assert(board.pending_order.is_empty())
    assert(board.state == modified)

    screen.objectives_button.pressed.emit()
    assert(screen.objectives_panel.visible)
    screen._locate_objective_site(Vector2i(3,4),"site")
    assert(board.inspected_cell == Vector2i(3,4))
    assert(board.selected_id == "")
    assert(not screen.objectives_panel.visible)
    assert(board.state == modified)

    screen._open_objectives_radar()
    board.pending_order = {"kind":"move","unit_id":"A"}
    screen._locate_objective_site(Vector2i(3,4),"site")
    assert(screen.objectives_panel.visible) # Refuse to discard existing order.
    assert(board.pending_order.has("kind"))
    screen._close_objectives_radar()
    board.pending_order.clear()
    screen._open_objectives_radar()
    screen._locate_objective_site(Vector2i(8,2),"site") # Unknown target is rejected.
    assert(screen.objectives_panel.visible)
    screen._close_objectives_radar()
    assert(board.state == modified)
    _check_navigation_locks(screen)
    board.ai_enabled = false
    board.state["faction"] = 1
    assert(screen._radar_viewer() == 1)
    screen._open_objectives_radar()
    var hotseat_data: Dictionary = Radar.build(board.state,1)
    assert(screen.objectives_panel._data["alert_count"] == hotseat_data["alert_count"])
    for candidate in screen.objectives_panel._data["alerts"]:
        var found_own := false
        for member in board.state["units"]:
            if str(member.get("id","")) == str(candidate.get("id","")):
                found_own = int(member.get("faction",-1)) == 1
        assert(found_own)
    screen._close_objectives_radar()
    screen.queue_free()
    for suffix in ["",".bak"]:
        var path: String = "user://tarvoka_autosave_v1.json" + suffix
        if FileAccess.file_exists(path):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
    print("PASS objectives radar: real win modes, no fog leaks, allied warnings, tabs, safe map navigation and no battle mutation")
    quit(0)

# Every number in the radar must come from a public, typed record.
func _check_public_radar_authority() -> void:
    var row_cases: int = 0
    var ledger_cases: int = 0
    var signal_cases: int = 0
    var owner_cases: int = 0
    var income_cases: int = 0
    for side in [0,1]:
        var own: Dictionary = Roles.make_unit("A",side,Vector2i(1,1),"line")
        own["hp"] = 2
        var base: Dictionary = Session.start([own,Roles.make_unit("X",1-side,Vector2i(8,5),"line")],Scenarios.terrain(0),side,false,true,true,false)
        var normal: Dictionary = Radar.build(base,side)
        assert(normal["valid"] and normal["summary"].begins_with("Unidades: 1 ·"))
        assert(normal["alert_count"] == 1 and normal["income"] == Economy.income_for(base["economy"],side))
        var rows_only: Dictionary = base.duplicate(true)
        rows_only.erase("economy")
        rows_only.erase("control")
        for field in ["id","faction","hp","pos"]:
            var invalid: Array = {"id":[null,"",3,false,{},[]],
                "faction":[null,str(side),float(side),bool(side),-1,{}],
                "hp":[null,"2",2.0,true,0,{}],
                "pos":[null,"1,1",Vector2(1,1),Vector2i(-1,1),Vector2i(99,1),{}]}[field]
            for value in invalid:
                var state: Dictionary = rows_only.duplicate(true)
                state["units"][0][field] = value
                var frozen: Dictionary = state.duplicate(true)
                var report: Dictionary = Radar.build(state,side)
                assert(report["valid"] and report["summary"].begins_with("Unidades: 0 ·"))
                assert(report["alerts"].is_empty() and report["alert_count"] == 0 and state == frozen)
                row_cases += 1
        for value in [null,"2500",2500.0,true,-1,{}]:
            var state: Dictionary = base.duplicate(true)
            state["economy"]["credits"][side] = value
            var frozen: Dictionary = state.duplicate(true)
            var report: Dictionary = Radar.build(state,side)
            assert(report["summary"].contains("Créditos: — ·") and report["income"] == normal["income"])
            assert(state == frozen)
            ledger_cases += 1
        for field in ["score","target"]:
            for value in [null,"10",10.0,true,-1,{}]:
                var state: Dictionary = base.duplicate(true)
                if field == "score":
                    state["control"]["scores"][side] = value
                else:
                    state["control"]["target"] = value
                var frozen: Dictionary = state.duplicate(true)
                assert(Radar.build(state,side)["objective"] == "Control de relés" and state == frozen)
                signal_cases += 1
        for value in [null,"0",0.0,true,-2,2]:
            var state: Dictionary = base.duplicate(true)
            state["control"]["nodes"][0]["owner"] = value
            var frozen: Dictionary = state.duplicate(true)
            var report: Dictionary = Radar.build(state,side)
            assert(report["relays"].size() == normal["relays"].size())
            assert(report["relays"][0]["owner"] == -2 and report["relays"][0]["status"] == "Control sin confirmar")
            assert(state == frozen)
            owner_cases += 1
        var city: Dictionary = base.duplicate(true)
        var removed: int = 0
        for site in city["economy"]["sites"]:
            if site["kind"] == "city" and site["owner"] == side:
                site["owner"] = str(side)
                removed += 1
                break
        assert(removed == 1)
        var frozen: Dictionary = city.duplicate(true)
        var report: Dictionary = Radar.build(city,side)
        assert(report["owned_cities"] == normal["owned_cities"]-1)
        assert(report["income"] == normal["income"]-Economy.CITY_INCOME and city == frozen)
        income_cases += 1
        assert(Radar.build(base,side) == normal)
    assert(row_cases == 48 and ledger_cases == 12 and signal_cases == 24 and owner_cases == 12 and income_cases == 2)
    print("PASS radar public authority: 48 malformed units, 12 invalid credit values, 24 invalid score fields, 12 unknown owners, 2 exact income corrections")

# Native radar and command signals, plus direct site actions, all share
# one authority boundary. A stale click must preserve comparison and focus.
func _check_navigation_locks(screen: Control) -> void:
    var board: Control = screen.board
    var original: Dictionary = board.state.duplicate(true)
    var original_ai: bool = board.ai_enabled
    var original_selected: String = board.selected_id
    var original_inspected: Vector2i = board.inspected_cell
    var city := Vector2i(3,4)
    var factory := Vector2i(0,3)
    var blocked: int = 0
    var recovered: int = 0
    for mode in ["compare","campaign","ai_running","pending","rival"]:
        board.state = original.duplicate(true)
        board.ai_enabled = true
        board.cancel_selection()
        board.selected_id = "A"
        board.inspected_cell = board.state["units"][0]["pos"]
        screen._open_objectives_radar()
        if mode == "compare":
            board.compare_mode = true
            board.compare_candidates.append(Vector2i(2,2))
        elif mode == "campaign":
            board.campaign_locked = true
        elif mode == "ai_running":
            board._ai_running = true
        elif mode == "pending":
            board.pending_order = {"kind":"move","unit_id":"A"}
        else:
            board.state["faction"] = 1
        var frozen: Dictionary = board.state.duplicate(true)
        var selection: String = board.selected_id
        var cell: Vector2i = board.inspected_cell
        var pan: Vector2 = board.view_pan
        var iso_pan: Vector2 = board.iso_pan
        var compare: Array = board.compare_candidates.duplicate()
        var pending: Dictionary = board.pending_order.duplicate(true)
        var message: String = board.message
        screen.objectives_panel.locate_site_requested.emit(city,"site")
        screen.objectives_panel.locate_unit_requested.emit("A")
        screen._locate_capture_unit("A",city)
        screen._open_site_production(factory)
        screen.command_menu.inspect_unit_requested.emit("A")
        assert(screen.objectives_panel.visible and screen.objectives_scrim.visible and not screen.command_menu.visible)
        assert(board.selected_id == selection and board.inspected_cell == cell and board.selected_factory_pos == Vector2i(-1,-1))
        assert(board.view_pan == pan and board.iso_pan == iso_pan and board.message == message)
        assert(board.compare_mode == (mode == "compare") and board.compare_candidates == compare)
        assert(board.pending_order == pending and board.state == frozen)
        blocked += 5
        board.campaign_locked = false
        board._ai_running = false
        board.cancel_selection()
        board.state = original.duplicate(true)
        screen.objectives_panel.locate_site_requested.emit(city,"site")
        assert(not screen.objectives_panel.visible and board.inspected_cell == city and board.state == original)
        screen._open_objectives_radar()
        screen.objectives_panel.locate_unit_requested.emit("A")
        assert(not screen.objectives_panel.visible and board.selected_id == "A" and board.state == original)
        recovered += 2
    # Reject an invented category or ambiguous unit identity before
    # changing camera or selection. Restore normal native routes afterward.
    screen._open_objectives_radar()
    var pan: Vector2 = board.view_pan
    screen.objectives_panel.locate_site_requested.emit(city,"invalid")
    assert(screen.objectives_panel.visible and board.selected_id == "A" and board.view_pan == pan)
    var duplicate: Dictionary = board.state.duplicate(true)
    duplicate["units"].append(duplicate["units"][0].duplicate(true))
    board.state = duplicate
    screen.command_menu.inspect_unit_requested.emit("A")
    assert(board.selected_id == "A" and board.view_pan == pan and screen.objectives_panel.visible)
    board.state = original.duplicate(true)
    screen._close_objectives_radar()
    screen._locate_capture_unit("A",city)
    assert(board.selected_id == "A" and board.state == original)
    screen._open_site_production(factory)
    assert(screen.command_menu.visible and board.selected_factory_pos == factory and board.state == original)
    screen.command_menu.inspect_unit_requested.emit("A")
    assert(not screen.command_menu.visible and board.selected_id == "A" and board.state == original)
    recovered += 3
    assert(blocked == 25 and recovered == 13)
    board.cancel_selection()
    board.ai_enabled = original_ai
    board.selected_id = original_selected
    board.inspected_cell = original_inspected
    assert(board.state == original)
    print("PASS HUD navigation authority: 25 locked signals, 2 invalid targets, 13 exact recoveries, unchanged selection and battle on denial")

# Independently compare each public marker and relay owner to the
# previously separate sight and site APIs, including terminal review.
func _check_radar_sight_parity() -> void:
    var checks: int = 0
    for side in [0,1]:
        for fog in [false,true]:
            for modern in [false,true]:
                var own: Dictionary = Roles.make_unit("A",side,Vector2i(1,1) if side==0 else Vector2i(8,5),"line")
                own["vision"] = 1
                var enemy: Dictionary = Roles.make_unit("X",1-side,Vector2i(8,5) if side==0 else Vector2i(1,1),"line")
                var base: Dictionary = Session.start([own,enemy],Scenarios.terrain(0),side,fog,true,true,modern)
                for mode in range(3):
                    var state: Dictionary = base.duplicate(true)
                    if mode == 1:
                        state["winner"] = side
                    elif mode == 2:
                        state["economy"]["modern"] = "invalid"
                    var frozen: Dictionary = state.duplicate(true)
                    var radar: Dictionary = Radar.build(state,side)
                    var markers: Array = Sites.snapshots(state,side) if mode!=2 else []
                    assert(radar["sites"].size() == markers.size())
                    for marker in markers:
                        var found: bool = false
                        for row in radar["sites"]:
                            if row["pos"] == marker["pos"]:
                                assert(row["kind"] == marker["kind"] and row["owner"] == marker["owner"] and row["income"] == marker["income"])
                                found = true
                        assert(found)
                    var visible: Dictionary = Visibility.visible_cells(state,side) if fog and mode!=1 else {}
                    assert(radar["relays"].size() == state["control"]["nodes"].size())
                    for i in range(radar["relays"].size()):
                        var node: Dictionary = state["control"]["nodes"][i]
                        var expected: int = node["owner"] if not fog or mode==1 or visible.has(node["pos"]) else -2
                        assert(radar["relays"][i]["pos"] == node["pos"] and radar["relays"][i]["owner"] == expected)
                    assert(state == frozen)
                    checks += 1
    assert(checks == 24)
    var invalid_modes: int = 0
    for side in [0,1]:
        var base: Dictionary = Session.start([
            Roles.make_unit("A",side,Vector2i(1,1),"line"),
            Roles.make_unit("X",1-side,Vector2i(8,5),"line")
        ],Scenarios.terrain(0),side,true,true,true,false)
        var canonical: Dictionary = Radar.build(base,side)
        for value in [null,"false",0,0.0,{},[]]:
            var state: Dictionary = base.duplicate(true)
            state["economy"]["modern"] = value
            var frozen: Dictionary = state.duplicate(true)
            var result: Dictionary = Radar.build(state,side)
            assert(result["sites"].is_empty() and result["income"] == 0)
            assert(Sites.snapshots(state,side).is_empty())
            assert(Sites.strategic_projection(state,side)["sites"].is_empty())
            for site in state["economy"]["sites"]:
                assert(Sites.snapshot_at(state,site["pos"],side).is_empty())
                assert(Sites.owned_factory_status(state,site["pos"],side) == "unknown")
            assert(result["relays"] == canonical["relays"] and state == frozen)
            invalid_modes += 1
        assert(Radar.build(base,side) == canonical)
    assert(invalid_modes == 12)
    print("PASS site economy mode authority: 12 malformed modes denied by four native projections, relay sight and recovery preserved")
    print("PASS radar shared sight: 24 exact site and relay projections across viewers, economy modes, active fog and terminal review")

# The overview count, warning drawer and quick navigation must agree
# on unit identity, even when the conflicting row is dead or hostile.
func _check_radar_army_identity() -> void:
    var cases: int = 0
    for side in [0,1]:
        for fog in [false,true]:
            var base: Dictionary = Session.start([
                Roles.make_unit("A",side,Vector2i(1,1),"line"),
                Roles.make_unit("B",side,Vector2i(1,2),"line"),
                Roles.make_unit("X",1-side,Vector2i(8,5),"line")
            ],Scenarios.terrain(0),side,fog)
            base["units"][0]["hp"] = 2
            base["units"][1]["hp"] = 3
            var normal: Dictionary = Radar.build(base,side)
            assert(normal["summary"].begins_with("Unidades: 2 ·"))
            assert(normal["alert_count"] == 2)
            for mode in range(4):
                var state: Dictionary = base.duplicate(true)
                match mode:
                    0: state["units"][2]["id"] = "A"
                    1:
                        state["units"][2]["id"] = "A"
                        state["units"][2]["hp"] = 0
                    2: state["units"].append(state["units"][0].duplicate(true))
                    3:
                        var invalid: Dictionary = state["units"][0].duplicate(true)
                        invalid["faction"] = str(side)
                        state["units"].append(invalid)
                var frozen: Dictionary = state.duplicate(true)
                var result: Dictionary = Radar.build(state,side)
                var alerts: Dictionary = Alerts.build(state,side)
                var nav: Dictionary = Navigation.queues(state,side)
                assert(result["summary"].begins_with("Unidades: 1 ·") and result["alert_count"] == 1)
                assert(result["alerts"][0]["id"] == "B")
                assert(alerts["urgent"] == 1 and alerts["markers"][0]["id"] == "B")
                assert(nav["attention"].size() == 1 and nav["attention"][0]["id"] == "B")
                assert(state == frozen)
                cases += 1
            assert(Radar.build(base,side) == normal)
    assert(cases == 16)
    print("PASS radar army identity: 16 ambiguous records denied, counts and warning parity across both viewers and fog, exact recovery")
