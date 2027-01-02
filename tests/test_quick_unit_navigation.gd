extends SceneTree

const Storage = preload("res://tests/qa_isolated_user_data.gd")

const Navigation = preload("res://scripts/ui/QuickUnitNavigation.gd")
const ShortcutChecks = preload("res://tests/helpers/ImmersiveShortcutChecks.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Alerts = preload("res://scripts/ui/TacticalAlertsData.gd")
const Radar = preload("res://scripts/ui/ObjectivesRadarData.gd")

func _initialize() -> void:
    call_deferred("_run")

# Some drones leave the workshop with two or three points: new, they are well.
# Only a wounded unit asks for help, in the queue and in both panels alike.
func _light_drones() -> void:
    var light := 0
    for role in Roles.catalog(true):
        var unit: Dictionary = Roles.make_unit("D",0,Vector2i(1,1),str(role))
        var full: int = unit["hp"]
        light += int(full <= 3)
        assert(Navigation.wounds(unit) == 2 and not Navigation.critical(unit,""),str(role))
        if full > 1:
            unit["hp"] = 1
            assert(Navigation.wounds(unit) == 0,str(role))
        if full > 5:
            unit["hp"] = 5
            assert(Navigation.wounds(unit) == 1,str(role))
    assert(light > 0)
    var drone: Dictionary = Roles.make_unit("D",0,Vector2i(1,1),"fpv")
    var foe: Dictionary = Roles.make_unit("X",1,Vector2i(8,5),"tank")
    var state: Dictionary = Session.start([drone,foe],Scenarios.terrain(0),0,false,false,true,true)
    for unit in state["units"]:
        if unit["id"] == "X":
            unit["hp"] = 1
    assert(Navigation.in_need(state,0) == 0 and Navigation.in_need(state,1) == 1)
    assert(Navigation.queues(state,0)["attention"].is_empty())
    assert(Alerts.build(state,0)["urgent"] == 0 and Radar.build(state,0)["alerts"].is_empty())
    for unit in state["units"]:
        unit["hp"] = 1
    assert(Navigation.in_need(state,0) == 1 and Navigation.queues(state,0)["attention"].size() == 1)
    assert(Alerts.build(state,0)["urgent"] == 1 and Radar.build(state,0)["alerts"].size() == 1)
    print("PASS light drones: whole they are well, wounded they ask for help")

func _run() -> void:
    if not Storage.begin("quick_unit_navigation"):
        push_error("quick_unit_navigation QA requires an isolated profile")
        quit(1)
        return
    _light_drones()
    var infantry: Dictionary = Roles.make_unit("A",0,Vector2i(1,1),"line")
    var tank: Dictionary = Roles.make_unit("T",0,Vector2i(1,2),"tank")
    var enemy: Dictionary = Roles.make_unit("X",1,Vector2i(8,5),"tank")
    var match_state: Dictionary = Session.start([infantry,tank,enemy],
        Scenarios.terrain(0),0,true,false,true,true)
    for unit in match_state["units"]:
        if str(unit.get("id","")) == "T":
            unit["hp"] = 2
            unit["ammo"] = 0
            unit["fuel"] = 0
        elif str(unit.get("id","")) == "X":
            unit["hp"] = 1
            unit["ammo"] = 0
            unit["fuel"] = 0
    var original: Dictionary = match_state.duplicate(true)
    _check_navigation_authority(original)
    var queues: Dictionary = Navigation.queues(match_state,0,true)
    assert(queues["valid"])
    assert(queues["ready"].size() == 2)
    assert(queues["attention"].size() == 1)
    assert(Navigation.next_unit(queues,"ready")["id"] == "A")
    assert(Navigation.next_unit(queues,"ready","A")["id"] == "T")
    assert(Navigation.next_unit(queues,"ready","T")["id"] == "A")
    assert(Navigation.next_unit(queues,"attention")["id"] == "T")
    assert(Navigation.next_unit(queues,"attention","T")["index"] == 1)
    assert(Navigation.next_unit(queues,"invalid").is_empty())
    assert(match_state == original)
    assert(not str(queues).contains("X"))

    # Units that have acted are still inspectable for HP or shortages, but
    # must not appear as ready-to-issue-orders.
    match_state["units"][1]["acted"] = true
    var acted: Dictionary = Navigation.queues(match_state,0,true)
    assert(acted["ready"].size() == 1)
    assert(acted["attention"].size() == 1)
    assert(acted["attention"][0]["id"] == "T")
    match_state = original.duplicate(true)

    var foe_turn: Dictionary = match_state.duplicate(true)
    foe_turn["faction"] = 1
    assert(not Navigation.queues(foe_turn,0,true)["valid"])
    assert(Navigation.queues(foe_turn,0,true)["ready"].is_empty())
    var hotseat: Dictionary = Navigation.queues(foe_turn,1,false)
    assert(hotseat["valid"])
    assert(hotseat["ready"].size() == 1)
    assert(hotseat["attention"].size() == 1)
    assert(hotseat["ready"][0]["id"] == "X")
    assert(not str(hotseat).contains("T"))
    var terminal: Dictionary = match_state.duplicate(true)
    terminal["winner"] = 0
    assert(not Navigation.queues(terminal,0,true)["valid"])
    assert(not Navigation.queues({},0)["valid"])

    # Full 40x30 armys are NOT truncated to the radar's 24 visible rows.
    var large_grid: Array = []
    for y in range(30):
        var line: Array = []
        for x in range(40):
            line.append("plain")
        large_grid.append(line)
    var army: Array = []
    for i in range(70):
        var ally: Dictionary = Roles.make_unit("U%d" % i,0,Vector2i(i%40,int(i/40)),"line")
        ally["hp"] = 2
        army.append(ally)
    army.append(Roles.make_unit("Z",1,Vector2i(38,28),"line"))
    var huge: Dictionary = {"terrain":large_grid,"units":army,"faction":0,"winner":-1}
    var massive: Dictionary = Navigation.queues(huge,0)
    assert(massive["ready"].size() == 70)
    assert(massive["attention"].size() == 70)
    var last: Dictionary = massive["ready"][69]
    assert(Navigation.next_unit(massive,"ready",str(last["id"]))["id"] == massive["ready"][0]["id"])
    assert(huge["units"].size() == 71)

    # Real Main.tscn: navigate by touch button in both HUD layouts.
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main.board.state = original.duplicate(true)
    main.board.selected_id = ""
    main.board.pending_order.clear()
    main._set_compact_hud(true)
    main._process(0.0)
    await ShortcutChecks.run(main,original)
    assert(main.compact_next_unit.is_visible_in_tree())
    assert(main.compact_attention_unit.is_visible_in_tree())
    assert(main.compact_next_unit.text.contains("2"))
    assert(main.compact_attention_unit.text.contains("1"))
    assert(not main.compact_next_unit.disabled)
    assert(not main.sidebar_next_unit.disabled)
    var initial: Dictionary = main.board.state.duplicate(true)
    main.compact_next_unit.emit_signal("pressed")
    assert(main.board.selected_id == "A")
    assert(main.board.inspected_cell == Vector2i(1,1))
    assert(main.board.state == initial)
    main.compact_next_unit.emit_signal("pressed")
    assert(main.board.selected_id == "T")
    assert(main.board.inspected_cell == Vector2i(1,2))
    main.compact_next_unit.emit_signal("pressed")
    assert(main.board.selected_id == "A")
    main.compact_attention_unit.emit_signal("pressed")
    assert(main.board.selected_id == "T")
    assert(main.board.message.contains("atención"))
    assert(main.board.state == initial)
    main._process(0.0)
    assert(not main.compact_info_panel.mouse_filter == Control.MOUSE_FILTER_STOP)

    # Pending orders take precedence over navigation even when invoked
    # directly, never wiping a staged attack or move.
    main.board.pending_order = {"kind":"move","unit_id":"T","cell":Vector2i(2,2)}
    main._process(0.0)
    assert(main.compact_next_unit.disabled)
    assert(main.compact_attention_unit.disabled)
    var pending: Dictionary = main.board.pending_order.duplicate(true)
    var old_selection: String = main.board.selected_id
    var old_position: Vector2i = main.board.inspected_cell
    var old_pan: Vector2 = main.board.view_pan
    main._next_ready_unit()
    main._next_attention_unit()
    assert(main.board.pending_order == pending)
    assert(main.board.selected_id == old_selection)
    assert(main.board.inspected_cell == old_position)
    assert(main.board.view_pan == old_pan)
    main.board.pending_order.clear()

    main._set_compact_hud(false)
    main._process(0.0)
    assert(main.sidebar_next_unit.visible)
    assert(not main.compact_tactical_shortcuts.is_visible_in_tree())
    main.sidebar_next_unit.emit_signal("pressed")
    assert(main.board.selected_id == "A")
    main.sidebar_attention_unit.emit_signal("pressed")
    assert(main.board.selected_id == "T")
    assert(main.board.state == initial)
    main.board.set_isometric(true)
    var iso_pan_before: Vector2 = main.board.iso_pan
    main.sidebar_next_unit.emit_signal("pressed")
    assert(main.board.selected_id == "A")
    assert(main.board.iso_pan != iso_pan_before)
    assert(main.board.state == initial)

    main.board.state = foe_turn.duplicate(true)
    main.board.ai_enabled = true
    main._process(0.0)
    assert(main.compact_next_unit.disabled)
    assert(main.compact_attention_unit.disabled)
    main._next_ready_unit()
    assert(main.board.state == foe_turn)
    main.board.ai_enabled = false
    main._process(0.0)
    assert(not main.compact_next_unit.disabled)
    main.sidebar_next_unit.emit_signal("pressed")
    assert(main.board.selected_id == "X")
    assert(main.board.state == foe_turn)

    main.board.state = terminal
    main._process(0.0)
    assert(main.compact_next_unit.disabled)
    assert(main.sidebar_attention_unit.disabled)
    main.queue_free()
    await process_frame
    if not Storage.finish(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg"]):
        push_error("quick_unit_navigation QA could not clean its isolated profile")
        quit(1)
        return
    print("PASS quick_unit_navigation profile isolation: Main uses temporary player data")
    print("PASS quick unit navigation: wraparound, 40x30, attention, hotseat, pending orders, Android/iso focus and unchanged state")
    quit(0)


func _check_navigation_authority(fixture:Dictionary)->void:
    var phases:int=0
    var projections:int=0
    for side in [0,1]:
        var base:Dictionary=fixture.duplicate(true)
        base["faction"]=side
        var valid:Dictionary=Navigation.queues(base,side,false)
        assert(valid["valid"] and not valid["ready"].is_empty())
        for field in ["winner","faction"]:
            for value in [null,false,"0",2,-2]:
                var state:Dictionary=base.duplicate(true)
                state[field]=value
                var frozen:Dictionary=state.duplicate(true)
                var result:Dictionary=Navigation.queues(state,side,false)
                assert(not result["valid"] and result["ready"].is_empty() and result["attention"].is_empty())
                assert(state==frozen)
                phases+=1
        for mode in ["ready","attention"]:
            var original:Dictionary=valid.duplicate(true)
            assert(not valid[mode].is_empty())
            for invalid in range(9):
                var bad:Dictionary=valid.duplicate(true)
                match invalid:
                    0: bad["valid"]="true"
                    1: bad[mode]=null
                    2:
                        # Production returns Array[Dictionary]. Construct an
                        # untyped external projection, rather than violating
                        # the native array's type contract during setup.
                        var untyped: Array = []
                        for entry in bad[mode]:
                            untyped.append(entry)
                        untyped[0]=false
                        bad[mode]=untyped
                    3: bad[mode][0]["id"]=5
                    4: bad[mode][0]["id"]=""
                    5: bad[mode][0]["pos"]="1,2"
                    6: bad[mode][0]["pos"]=Vector2i(-1,2)
                    7: bad[mode][0]["priority"]="1"
                    8: bad[mode].append(bad[mode][0].duplicate(true))
                var frozen:Dictionary=bad.duplicate(true)
                assert(Navigation.next_unit(bad,mode).is_empty() and bad==frozen)
                projections+=1
            var first:Dictionary=Navigation.next_unit(valid,mode)
            assert(first["id"]==valid[mode][0]["id"] and first["index"]==1 and valid==original)
        var malformed:Dictionary=base.duplicate(true)
        for unit in malformed["units"]:
            if unit["faction"]==side:
                unit["faction"]=str(side)
        var frozen:Dictionary=malformed.duplicate(true)
        var filtered:Dictionary=Navigation.queues(malformed,side,false)
        assert(filtered["valid"] and filtered["ready"].is_empty() and filtered["attention"].is_empty())
        assert(malformed==frozen)
    assert(phases==20 and projections==36)
    print("PASS navigation authority: 20 invalid phases, 36 invalid queue projections, 4 legal recoveries, no mutation")

