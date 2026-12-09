extends SceneTree

const Report = preload("res://scripts/ui/BattleReport.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const Results = preload("res://scripts/ui/ResultsData.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _check_confirmed_facts()
    var plain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        plain.append(row)
    var ally_a: Dictionary = Roles.make_unit("A",0,Vector2i(1,1),"line")
    var ally_b: Dictionary = Roles.make_unit("B",0,Vector2i(1,2),"line")
    ally_b["moved"] = true
    ally_b["acted"] = false
    var contact: Dictionary = Roles.make_unit("X",1,Vector2i(3,1),"tank")
    var concealed: Dictionary = Roles.make_unit("Y",1,Vector2i(9,7),"line")
    var state: Dictionary = {
        "units":[ally_a,ally_b,contact,concealed],
        "terrain":plain,
        "fog_enabled":true,
        "faction":0,
        "winner":-1
    }
    var original: Dictionary = state.duplicate(true)
    assert(Visibility.enabled(state))
    var own: Dictionary = Report.operational_snapshot(state,0)
    assert(own["fog"])
    assert(own["allies"] == 2)
    assert(own["move_ready"] == 1)
    assert(own["attack_ready"] == 2)
    assert(own["hp"] == int(ally_a["hp"])+int(ally_b["hp"]))
    assert(own["contacts"] == 1)
    assert(Report.operational_snapshot(state,9)["contacts"] == 0)
    assert(state == original)
    var unconfirmed: Dictionary = state.duplicate(true)
    unconfirmed.erase("winner")
    var unconfirmed_facts: Dictionary = Report.operational_snapshot(unconfirmed,0)
    assert(unconfirmed_facts["move_ready"] == 0 and unconfirmed_facts["attack_ready"] == 0)
    assert(unconfirmed_facts["allies"] == own["allies"] and unconfirmed_facts["contacts"] == own["contacts"])

    # Far-away enemy's stats must NEVER appear in the briefing under fog.
    state["units"][3]["hp"] = 1
    assert(Report.operational_snapshot(state,0) == own)
    state["fog_enabled"] = false
    assert(Report.operational_snapshot(state,0)["contacts"] == 2)

    # A local second player sees their OWN side, not a hard-coded blue team.
    var second: Dictionary = Report.operational_snapshot(state,1)
    assert(second["allies"] == 2)
    assert(second["contacts"] == 2)

    # The actual menu uses the same values without changing combat state.
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    var baseline: Dictionary = main.board.state.duplicate(true)
    main._show_home_menu()
    main._open_command_menu()
    var menu: Control = main.command_menu
    var expected: Dictionary = Report.operational_snapshot(main.board.state,int(main.board.state.get("faction",0)))
    assert(menu.operational_values.size() == 4)
    assert(menu.operational_values["allies"].text == str(expected["allies"]))
    assert(menu.operational_values["move"].text == str(expected["move_ready"]))
    assert(menu.operational_values["attack"].text == str(expected["attack_ready"]))
    assert(menu.operational_values["contacts"].text == str(expected["contacts"]))
    assert(menu.battle_columns.get_child_count() == 2)
    # Navigation fades only the newly selected tab; all buttons remain live.
    menu.tabs.current_tab = 3
    assert(menu.tabs.get_current_tab_control().modulate.a < 1.0)
    # The animation is skipped in battery saver, preserving responsiveness
    # on low-end devices without changing a turn or spending resources.
    main.board.battery_saver = true
    menu.tabs.current_tab = 0
    assert(menu.tabs.get_current_tab_control().modulate.a == 1.0)
    main.board.battery_saver = false
    assert(main.board.state == baseline)
    main.queue_free()
    print("PASS tactical briefing: 4 viewer-specific counters, strict fog privacy, correct second player and read-only command UI")
    quit(0)

# The operational counts, identity shortcuts and terminal wrapper use the
# same confirmed records. No legacy terminal call may disclose active fog.
func _check_confirmed_facts() -> void:
    var cases: int = 0
    var phases: int = 0
    for side in [0,1]:
        for fog in [false,true]:
            var first: Dictionary = Roles.make_unit("A",side,Vector2i(1,1),"line")
            var second: Dictionary = Roles.make_unit("B",side,Vector2i(1,2),"line")
            first["vision"] = 1
            second["vision"] = 1
            var base: Dictionary = Session.start([first,second,Roles.make_unit("X",1-side,Vector2i(8,5),"line")],Scenarios.terrain(0),side,fog)
            base["units"][0]["hp"] = 2
            var canonical: Dictionary = Report.operational_snapshot(base,side)
            assert(canonical["allies"] == 2 and canonical["move_ready"] == 2 and canonical["attack_ready"] == 2)
            assert(canonical["contacts"] == (0 if fog else 1))
            assert(Report.terminal_summary(base,side).is_empty())
            for mode in range(6):
                var state: Dictionary = base.duplicate(true)
                match mode:
                    0: state["units"].append(state["units"][0].duplicate(true))
                    1: state["units"][2]["id"] = "A"
                    2:
                        state["units"][2]["id"] = "A"
                        state["units"][2]["hp"] = 0
                    3: state["units"][0]["pos"] = Vector2i(-1,1)
                    4: state["units"][0]["hp"] = "2"
                    5: state["units"][0]["faction"] = str(side)
                var frozen: Dictionary = state.duplicate(true)
                var facts: Dictionary = Report.operational_snapshot(state,side)
                assert(facts["allies"] == 1 and facts["hp"] == base["units"][1]["hp"])
                assert(facts["move_ready"] == 1 and facts["attack_ready"] == 1)
                assert(facts["contacts"] == (0 if fog or mode in [1,2] else 1))
                assert(Navigation.queues(state,side)["ready"][0]["id"] == "B")
                assert(Report.terminal_summary(state,side).is_empty() and state == frozen)
                cases += 1
            for value in [null,"0",0.0,true,-1,2]:
                var state: Dictionary = base.duplicate(true)
                state["winner"] = value
                assert(Report.terminal_summary(state,side).is_empty())
                phases += 1
            var terminal: Dictionary = base.duplicate(true)
            terminal["winner"] = side
            assert(Report.terminal_summary(terminal,side) == Results.banner(terminal,side)["summary"])
            assert(Report.terminal_summary(terminal,side).contains("HP restante:"))
            terminal["units"][0]["hp"] = "2"
            assert(Report.terminal_summary(terminal,side).is_empty())
            assert(Report.operational_snapshot(base,side) == canonical)
    assert(cases == 24 and phases == 24)
    print("PASS briefing confirmed identities: 24 ambiguous or invalid records, 24 denied terminal phases, exact valid summary recovery")
