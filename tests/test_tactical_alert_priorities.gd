extends SceneTree

const Alerts = preload("res://scripts/ui/TacticalAlertsData.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Sites = preload("res://scripts/ui/SiteOverlayData.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Radar = preload("res://scripts/ui/ObjectivesRadarData.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var ally: Dictionary = Roles.make_unit("A",0,Vector2i(1,1),"line")
    var tank: Dictionary = Roles.make_unit("T",0,Vector2i(1,2),"tank")
    var enemy: Dictionary = Roles.make_unit("X",1,Vector2i(8,5),"tank")
    var battle: Dictionary = Session.start([ally,tank,enemy],Scenarios.terrain(0),
        0,true,false,true,true)
    for unit in battle["units"]:
        if str(unit.get("id","")) == "T":
            unit["hp"] = 2
            unit["ammo"] = 0
            unit["fuel"] = 0
    battle = Visibility.update_exploration(battle)
    var before: Dictionary = battle.duplicate(true)

    var alerts: Dictionary = Alerts.build(battle,0,true)
    assert(alerts["valid"] and alerts["active"])
    assert(int(alerts["urgent"]) == 1)
    assert(int(alerts["supplies"]) == 1)
    assert(int(alerts["ready_units"]) == 2)
    assert(int(alerts["ready_bases"]) >= 1)
    assert(int(alerts["total"]) == alerts["rows"].size())
    assert(alerts["rows"][0]["kind"] == "unit")
    assert(alerts["rows"][0]["id"] == "T")
    assert(alerts["rows"][0]["status"].contains("SIN COMBUSTIBLE"))
    assert(alerts["rows"][0]["status"].contains("MUNICION AGOTADA"))
    assert(alerts["rows"][0]["status"].contains("VIDA CRÍTICA"))
    assert(not str(alerts).contains("X · "))
    assert(not str(alerts).contains("unidades rivales"))
    var factory_seen := false
    for item in alerts["rows"]:
        if str(item["kind"]) == "site" and item["pos"] == Vector2i(0,3):
            assert(str(item["status"]).contains("Producción disponible"))
            factory_seen = true
    assert(factory_seen)
    assert(battle == before)

    # No false "low fuel" warning on infantry: foot soldiers have no tank.
    var infantry: Dictionary = Roles.make_unit("F",0,Vector2i(1,5),"line")
    infantry["ammo"] = 0
    var foot: Dictionary = Session.start([infantry,enemy],Scenarios.terrain(0),0,false)
    foot["units"][0]["ammo"] = 0
    var foot_alerts: Dictionary = Alerts.build(foot,0)
    assert(str(foot_alerts).contains("MUNICION AGOTADA"))
    assert(not str(foot_alerts).contains("SIN COMBUSTIBLE"))

    # Already completed turns must not claim available units or production.
    var waiting: Dictionary = before.duplicate(true)
    waiting["faction"] = 1
    var solo_wait: Dictionary = Alerts.build(waiting,0,true)
    assert(solo_wait["valid"] and not solo_wait["active"])
    assert(solo_wait["total"] == 0 and solo_wait["rows"].is_empty())
    var rival_hotseat: Dictionary = Alerts.build(waiting,1,false)
    assert(rival_hotseat["active"] and rival_hotseat["ready_units"] == 1)
    assert(not str(rival_hotseat).contains("T · "))
    var finished: Dictionary = before.duplicate(true)
    finished["winner"] = 0
    assert(Alerts.build(finished,0,true)["rows"].is_empty())

    _check_typed_alert_authority()
    _check_shared_strategic_sight()
    _check_alert_identity_parity()
    _check_combined_drawer_parity()

    # A 40x30 game caps display rows but preserves the truthful total.
    var plain: Array = []
    for y in range(30):
        var row: Array = []
        for x in range(40):
            row.append("plain")
        plain.append(row)
    var crowd: Array = []
    for i in range(60):
        crowd.append(Roles.make_unit("U%d" % i,0,Vector2i(i%30,i/30),"line"))
    crowd.append(Roles.make_unit("Z",1,Vector2i(38,28),"line"))
    var big: Dictionary = {"units":crowd,"terrain":plain,"faction":0,"winner":-1}
    var big_alerts: Dictionary = Alerts.build(big,0)
    assert(big_alerts["ready_units"] == 60)
    assert(big_alerts["total"] == 60)
    assert(big_alerts["rows"].size() == Alerts.MAX_ROWS)
    assert(big_alerts["overflow"] == 60-Alerts.MAX_ROWS)
    assert(big == {"units":crowd,"terrain":plain,"faction":0,"winner":-1})

    # Live battle UI: badges open the EXISTING objectives drawer at Alertas.
    # Navigation must not commit a move, production order or autosave.
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main.board.state = before.duplicate(true)
    main.board.selected_id = ""
    main.board.pending_order.clear()
    main._process(0.0)
    assert(main.compact_alerts_button != null and main.expanded_alerts_button != null)
    assert(main.sidebar_alerts_button != null)
    assert(main.compact_alerts_button.text.contains("Alertas"))
    assert(main.compact_alerts_button.text.contains(str(alerts["total"])))
    assert(main._tactical_alerts_snapshot["urgent"] == 1)
    main._set_compact_hud(true)
    main.compact_alerts_button.emit_signal("pressed")
    assert(main.objectives_panel.visible)
    assert(main.objectives_panel.tabs.current_tab == 2)
    assert(main.objectives_panel._data == Radar.build(main.board.state,0))
    assert(main.objectives_panel._priorities == Alerts.build(main.board.state,0,false))
    assert(main.objectives_panel.alerts_body.get_child_count() > 3)
    var unchanged: Dictionary = main.board.state.duplicate(true)
    main._locate_objective_unit("T")
    assert(main.board.selected_id == "T")
    assert(not main.objectives_panel.visible)
    assert(main.board.state == unchanged)
    main._open_tactical_alerts()
    main._locate_objective_site(Vector2i(0,3),"site")
    assert(main.board.inspected_cell == Vector2i(0,3))
    assert(main.board.state == unchanged)
    # Pending commands cannot be bypassed by tapping a radar shortcut.
    main._open_tactical_alerts()
    main.board.pending_order = {"kind":"move","unit_id":"T","cell":Vector2i(2,2)}
    var selected_before: String = main.board.selected_id
    var inspect_before: Vector2i = main.board.inspected_cell
    main._locate_objective_unit("A")
    assert(main.board.selected_id == selected_before)
    assert(main.board.inspected_cell == inspect_before)
    assert(main.objectives_panel.visible)
    assert(main.board.state == unchanged)
    main.board.pending_order.clear()
    main._close_objectives_radar()

    main.board.state = waiting.duplicate(true)
    main.board.ai_enabled = true
    main._process(0.0)
    assert(main._tactical_alerts_snapshot["total"] == 0)
    assert(main.compact_alerts_button.text.contains("0"))
    main.queue_free()
    print("PASS tactical priorities: HP/fuel/ammo, ready units/bases, 40x30 cap, no fog leaks, Android shortcuts and no order mutations")
    quit(0)

# Both alert consumers (drawer and map markers) share this exact projection.
# Invalid data must neither impersonate a friendly unit nor invent readiness.
func _check_typed_alert_authority() -> void:
    var phases: int = 0
    var rows: int = 0
    var flags: int = 0
    var relay_cases: int = 0
    var legacy: int = 0
    for side in [0,1]:
        var own: Dictionary = Roles.make_unit("A",side,Vector2i(1,1),"line")
        own["hp"] = 2
        var base: Dictionary = {"units":[own,Roles.make_unit("X",1-side,Vector2i(8,5),"line")],"terrain":Scenarios.terrain(0),"faction":side,"winner":-1}
        var canonical: Dictionary = Alerts.build(base,side,false)
        assert(canonical["valid"] and canonical["active"] and canonical["ready_units"] == 1 and canonical["urgent"] == 1)
        assert(canonical["marker_count"] == 1 and canonical["markers"][0]["id"] == "A")
        for field in ["faction","winner"]:
            for index in range(9):
                var state: Dictionary = base.duplicate(true)
                if index == 8:
                    state.erase(field)
                else:
                    state[field] = [null,"0",0.0,true,-3,3,{},[]][index]
                var frozen: Dictionary = state.duplicate(true)
                var rejected: Dictionary = Alerts.build(state,side,false)
                assert(not rejected["valid"] and not rejected["active"] and rejected["total"] == 0)
                assert(rejected["rows"].is_empty() and rejected["markers"].is_empty() and state == frozen)
                phases += 1
        var bad_values: Dictionary = {
            "id":[null,"",2,false,{},[]],
            "faction":[null,str(side),float(side),bool(side),-1,{}],
            "hp":[null,"2",2.0,true,0,{}],
            "pos":[null,"1,1",Vector2(1,1),Vector2i(-1,1),Vector2i(99,1),{}]
        }
        for field in bad_values:
            for value in bad_values[field]:
                var state: Dictionary = base.duplicate(true)
                state["units"][0][field] = value
                var frozen: Dictionary = state.duplicate(true)
                var rejected: Dictionary = Alerts.build(state,side,false)
                assert(rejected["valid"] and rejected["active"] and rejected["total"] == 0)
                assert(rejected["rows"].is_empty() and rejected["markers"].is_empty() and state == frozen)
                rows += 1
        for field in ["moved","acted"]:
            for index in range(7):
                var state: Dictionary = base.duplicate(true)
                if index == 6:
                    state["units"][0].erase(field)
                else:
                    state["units"][0][field] = [null,"false",0,0.0,{},[]][index]
                var frozen: Dictionary = state.duplicate(true)
                var alert: Dictionary = Alerts.build(state,side,false)
                if index == 6 and field == "moved":
                    assert(alert == canonical)
                    legacy += 1
                else:
                    assert(alert["ready_units"] == 0 and alert["total"] == 1 and alert["urgent"] == 1)
                    assert(alert["marker_count"] == 1 and alert["markers"][0]["tone"] == "critical")
                    flags += 1
                assert(state == frozen)
        # Legitimate movement already used still permits an attack reminder.
        var moved: Dictionary = base.duplicate(true)
        moved["units"][0]["moved"] = true
        assert(Alerts.build(moved,side,false)["ready_units"] == 1)
        var acted: Dictionary = base.duplicate(true)
        acted["units"][0]["acted"] = true
        assert(Alerts.build(acted,side,false)["ready_units"] == 0)
        var forbidden_solo: Dictionary = Alerts.build(base,1,true)
        assert(not forbidden_solo["valid"] and forbidden_solo["rows"].is_empty() and forbidden_solo["markers"].is_empty())
        # Unknown or forged relay ownership must never become an objective.
        var invalid_relays: Array = [null,{},{"pos":Vector2i(3,4),"owner":null},
            {"pos":Vector2i(3,4),"owner":"-1"},{"pos":Vector2i(3,4),"owner":-2},
            {"pos":Vector2i(3,4),"owner":2},{"pos":Vector2i(-1,4),"owner":-1},
            {"pos":Vector2i(99,4),"owner":-1}]
        for node in invalid_relays:
            var state: Dictionary = base.duplicate(true)
            state["control"] = {"nodes":[node]}
            var frozen: Dictionary = state.duplicate(true)
            assert(Alerts.build(state,side,false) == canonical and state == frozen)
            relay_cases += 1
        var real_relay: Dictionary = base.duplicate(true)
        real_relay["control"] = {"nodes":[{"pos":Vector2i(3,4),"owner":-1}]}
        assert(Alerts.build(real_relay,side,false)["objectives"] == 1)
        assert(Alerts.build(base,side,false) == canonical)
    assert(phases == 36 and rows == 48 and flags == 26 and relay_cases == 16 and legacy == 2)
    print("PASS tactical alert authority: 36 invalid phases, 48 malformed unit rows, 26 invalid action flags, 16 invalid relays, 2 legacy omissions, exact recoveries")

# Reference projections are computed independently. Exercise remembered
# territory as well as current sight, on both supported map scales.
func _check_shared_strategic_sight() -> void:
    var cases: int = 0
    var relay_cases: int = 0
    for dims in [Vector2i(10,8),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            for x in range(dims.x):
                row.append("plain")
            terrain.append(row)
        for side in [0,1]:
            var own: Dictionary = Roles.make_unit("A",side,Vector2i(1,1),"line")
            own["vision"] = 1
            var remote := Vector2i(dims.x-2,dims.y-2)
            var state: Dictionary = Session.start([own,Roles.make_unit("X",1-side,remote,"line")],terrain,side,false,false,false)
            state["economy"] = {"sites":[
                {"pos":Vector2i(1,2),"kind":"city","owner":1-side},
                {"pos":remote,"kind":"city","owner":1-side}
            ],"credits":[100,100],"turn":0,"next_unit":3}
            state["control"] = {"nodes":[
                {"pos":Vector2i(2,1),"owner":-1},
                {"pos":remote,"owner":1-side}
            ]}
            for mode in range(4):
                var sample: Dictionary = state.duplicate(true)
                if mode > 0:
                    sample["fog_enabled"] = true
                    sample["explored"] = {str(side):[remote]}
                if mode == 2:
                    sample["units"][0]["pos"] = remote-Vector2i(1,0)
                if mode == 3:
                    sample["winner"] = side
                var frozen: Dictionary = sample.duplicate(true)
                var direct_sites: Array = Sites.snapshots(sample,side)
                var expected_visible: Dictionary = Visibility.visible_cells(sample,side) if mode in [1,2] else {}
                var shared: Dictionary = Sites.strategic_projection(sample,side)
                assert(shared["sites"] == direct_sites and shared["visible"] == expected_visible)
                var alerts: Dictionary = Alerts.build(sample,side)
                if mode == 3:
                    assert(alerts["rows"].is_empty() and not alerts["active"])
                else:
                    var expected_relay_positions: Array = []
                    for node in sample["control"]["nodes"]:
                        if mode == 0 or expected_visible.has(node["pos"]):
                            expected_relay_positions.append(node["pos"])
                    var actual_relay_positions: Array = []
                    for item in alerts["rows"]:
                        if item["kind"] == "relay":
                            actual_relay_positions.append(item["pos"])
                    assert(actual_relay_positions == expected_relay_positions)
                    var without_relays: Dictionary = sample.duplicate(true)
                    without_relays.erase("control")
                    var reference: Dictionary = Alerts.build(without_relays,side)
                    var non_relay_rows: Array = []
                    for item in alerts["rows"]:
                        if item["kind"] != "relay":
                            non_relay_rows.append(item)
                    assert(non_relay_rows == reference["rows"])
                    assert(alerts["objectives"] == reference["objectives"]+expected_relay_positions.size())
                    assert(alerts["markers"] == reference["markers"])
                    relay_cases += 1
                assert(sample == frozen)
                cases += 1
    assert(cases == 16 and relay_cases == 12)
    assert(Sites.strategic_projection({},0) == {"sites":[],"visible":{}})
    print("PASS alert shared sight: 16 exact site and sight projections, 12 relay comparisons, both viewers and map scales, terminal privacy")

# Alerts and map markers must never advertise an ambiguous unit that the
# certified navigation queue cannot select. Preserve unrelated warnings.
func _check_alert_identity_parity() -> void:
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
            var normal: Dictionary = Alerts.build(base,side)
            assert(normal["ready_units"] == 2 and normal["urgent"] == 2 and normal["marker_count"] == 2)
            for mode in range(4):
                var state: Dictionary = base.duplicate(true)
                match mode:
                    0:
                        state["units"][2]["id"] = "A"
                    1:
                        state["units"][2]["id"] = "A"
                        state["units"][2]["hp"] = 0
                    2:
                        state["units"].append(state["units"][0].duplicate(true))
                    3:
                        var invalid: Dictionary = state["units"][0].duplicate(true)
                        invalid["faction"] = str(side)
                        state["units"].append(invalid)
                var frozen: Dictionary = state.duplicate(true)
                var alerts: Dictionary = Alerts.build(state,side)
                var nav: Dictionary = Navigation.queues(state,side)
                assert(alerts["ready_units"] == 1 and alerts["urgent"] == 1 and alerts["marker_count"] == 1)
                assert(nav["ready"].size() == 1 and nav["ready"][0]["id"] == "B")
                assert(nav["attention"].size() == 1 and nav["attention"][0]["id"] == "B")
                for item in alerts["rows"]:
                    assert(item["kind"] == "unit" and item["id"] == "B")
                assert(alerts["markers"][0]["id"] == "B" and alerts["markers"][0]["tone"] == "critical")
                assert(state == frozen)
                cases += 1
            assert(Alerts.build(base,side) == normal)
    assert(cases == 16)
    print("PASS alert identity parity: 16 ambiguous records denied, ready and critical marker parity, both viewers and fog, exact recovery")

# Combined UI composition is an optimization, not a new visibility source.
# Compare exact independent outputs for legal, terminal and denied contexts.
func _check_combined_drawer_parity() -> void:
    var cases: int = 0
    for side in [0,1]:
        for fog in [false,true]:
            var base: Dictionary = Session.start([
                Roles.make_unit("A",side,Vector2i(1,1),"line"),
                Roles.make_unit("B",side,Vector2i(1,2),"tank"),
                Roles.make_unit("X",1-side,Vector2i(8,5),"line")
            ],Scenarios.terrain(0),side,fog,true,true,true)
            base["units"][1]["hp"] = 2
            for vs_ai in [false,true]:
                for mode in range(6):
                    var state: Dictionary = base.duplicate(true)
                    match mode:
                        1: state["faction"] = 1-side
                        2: state["winner"] = side
                        3: state["winner"] = "0"
                        4: state["economy"]["modern"] = "invalid"
                        5: state["units"][2]["id"] = "A"
                    var frozen: Dictionary = state.duplicate(true)
                    var expected: Dictionary = {"overview":Radar.build(state,side),
                        "priorities":Alerts.build(state,side,vs_ai)}
                    assert(Alerts.build_drawer(state,side,vs_ai) == expected)
                    assert(state == frozen)
                    cases += 1
    for state in [{},{"terrain":[],"units":[],"faction":0,"winner":-1},{"terrain":Scenarios.terrain(0),"units":null,"faction":0,"winner":-1}]:
        for viewer in [-1,0,1,2]:
            assert(Alerts.build_drawer(state,viewer,false) == {"overview":Radar.build(state,viewer),
                "priorities":Alerts.build(state,viewer,false)})
            cases += 1
    assert(cases == 60)
    print("PASS combined radar drawer: 60 exact independent projection comparisons, active/terminal privacy, both viewers and immutable state")
