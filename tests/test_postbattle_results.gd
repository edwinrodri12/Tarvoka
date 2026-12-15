extends SceneTree

const ResultsData = preload("res://scripts/ui/ResultsData.gd")
const ResultsPanel = preload("res://scripts/ui/ResultsPanel.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var terrain: Array = Scenarios.terrain(0)
    var units: Array = [
        Roles.make_unit("A",0,Vector2i(1,2),"line"),
        Roles.make_unit("B",0,Vector2i(2,2),"scout"),
        Roles.make_unit("X",1,Vector2i(8,2),"tank"),
        Roles.make_unit("Y",1,Vector2i(8,4),"scout")
    ]
    units[1]["hp"] = 3
    units[2]["hp"] = 0
    units[3]["hp"] = 0
    var game: Dictionary = Session.start(units,terrain,0,false,false,true)
    var copy: Dictionary = game.duplicate(true)
    assert(int(game["winner"]) == 0)
    var report: Dictionary = ResultsData.report(game)
    assert(report["valid"] and report["winner"] == 0)
    assert(report["survivors"] == [2,0])
    assert(report["recorded_losses"] == [0,2])
    assert(report["hp"][0] == 13)
    assert(report["hp"][1] == 0)
    assert(report["cause"] == "Victoria por eliminación")
    assert(report["cities"] == [1,1])
    assert(report["income"] == [100,100])
    assert(report["has_economy"])
    assert(not report["has_relay"])
    assert(game == copy)
    assert(not ResultsData.report({"winner":-1,"units":units})["valid"])
    assert(not ResultsData.report({"winner":0,"units":"oops"})["valid"])

    var relay: Dictionary = Session.start(units,terrain,0,false,true,false)
    relay["control"]["scores"][0] = int(relay["control"]["target"])
    relay["winner"] = 0
    var by_relay: Dictionary = ResultsData.report(relay)
    assert(by_relay["relay_victory"])
    assert(by_relay["cause"] == "Victoria por control de relés")
    assert(by_relay["signal"][0] == by_relay["signal_target"])
    assert(not by_relay["has_economy"])

    var viewer_two: Dictionary = game.duplicate(true)
    viewer_two["winner"] = 1
    viewer_two["units"][0]["hp"] = 0
    viewer_two["units"][1]["hp"] = 0
    viewer_two["units"][2]["hp"] = 7
    var red_result: Dictionary = ResultsData.report(viewer_two)
    assert(red_result["valid"] and red_result["winner"] == 1)

    var panel: Control = ResultsPanel.new()
    root.add_child(panel)
    panel.open_for(game,0)
    assert(panel.visible)
    assert(panel.title_label.text.contains("VICTORIA"))
    assert(panel.stats_column.get_child_count() >= 6)
    assert(panel._side_labels[0].contains("Tú") and panel._side_labels[1].contains("Rival"))
    assert(panel.title_label.text.contains("GANA AZUL"))
    panel.open_for(viewer_two,1)
    assert(panel.title_label.text.contains("VICTORIA"))
    assert(panel.title_label.text.contains("GANA ROJO"))
    assert(panel._side_labels[1].contains("Tú") and panel._side_labels[0].contains("Rival"))
    panel.open_for(viewer_two,0)
    assert(panel.title_label.text.contains("DERROTA") and panel.title_label.text.contains("GANA ROJO"))
    assert(panel._side_labels[0].contains("Tú") and panel._side_labels[1].contains("Rival"))
    panel.open_for({},0)
    assert(not panel.visible)
    panel.queue_free()

    # Actual layout at Android dimensions, independent of project window
    # stretch settings. The fixed action row must fit without body scrolling.
    var result_viewport := SubViewport.new()
    result_viewport.size = Vector2i(1280,720)
    root.add_child(result_viewport)
    var layout_panel = ResultsPanel.new()
    result_viewport.add_child(layout_panel)
    for dims in [Vector2i(1280,720),Vector2i(882,411),Vector2i(780,360),
            Vector2i(640,300),Vector2i(560,280),Vector2i(1280,720),Vector2i(560,280)]:
        result_viewport.size = dims
        layout_panel.open_for(game,0)
        await process_frame
        await process_frame
        await process_frame
        var area := Rect2(Vector2.ZERO,Vector2(dims))
        assert(area.encloses(layout_panel.get_rect()),
            "Results panel outside %s: %s" % [dims,layout_panel.get_rect()])
        assert(layout_panel.stats_scroll.size.y >= 44.0,
            "Statistics scroll too short at %s: %s" % [dims,layout_panel.stats_scroll.size])
        assert(layout_panel.identity_scroll.size.y >= 44.0,
            "Commander scroll too short at %s: %s" % [dims,layout_panel.identity_scroll.size])
        for button in layout_panel.action_buttons.get_children():
            assert(button.size.y >= 49.0 and button.size.x >= 44.0)
            assert(area.encloses(button.get_global_rect()),
                "Terminal action outside %s: %s" % [dims,button.get_global_rect()])
        if dims.y < 450:
            assert(layout_panel.identity_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO)
            assert(layout_panel.stats_scroll.is_ancestor_of(layout_panel.hint_label))
            assert(layout_panel.stats_scroll.is_ancestor_of(layout_panel._statistics_heading))
            assert(layout_panel._panel_style.content_margin_top == 8)
            assert(layout_panel.stats_scroll.get_v_scroll_bar().max_value-layout_panel.stats_scroll.get_v_scroll_bar().page > 0.0)
        else:
            assert(layout_panel.identity_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
            assert(not layout_panel.stats_scroll.is_ancestor_of(layout_panel.hint_label))
            assert(layout_panel.hint_label.get_parent() == layout_panel._statistics_stack)
            assert(layout_panel._panel_style.content_margin_top == 18)
        assert(game == copy)
        print("PASS terminal action layout at ",dims,"; metrics=",layout_panel.stats_scroll.size.y,"; identity=",layout_panel.identity_scroll.size.y)
    result_viewport.queue_free()

    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main.board.new_game(0,false,false,false,true,true)
    var before: Dictionary = main.board.state.duplicate(true)
    assert(not main.results_panel.visible)
    assert(not main.results_scrim.visible)
    # A terminal state arising during home navigation must remain unseen
    # until the player returns to the battlefield, including startup.
    main._startup_navigation_pending = true
    main.board.state = game.duplicate(true)
    var terminal: Dictionary = main.board.state.duplicate(true)
    main._process(0.0)
    assert(not main.results_panel.visible and not main.results_scrim.visible)
    assert(main._results_seen_signature == -1)
    main._show_home_menu()
    main._process(0.0)
    assert(main.home_menu.visible and not main.results_panel.visible)
    main._open_settings_from_home()
    main._process(0.0)
    assert(main.home_settings_menu.visible and not main.results_panel.visible)
    main._close_settings_from_home()
    main._open_saved_matches_from_home()
    main._process(0.0)
    assert(main.saved_matches_menu.visible and not main.results_panel.visible)
    main._back_from_saved_matches()
    main._prepare_skirmish()
    main._process(0.0)
    assert(main.skirmish_setup.visible and not main.results_panel.visible)
    main._back_from_skirmish()
    assert(main._results_seen_signature == -1)
    assert(main.board.state == terminal)
    main._continue_from_home()
    main._process(0.0)
    assert(main.results_panel.visible)
    assert(main.results_scrim.visible)
    assert(main.result_banner.visible)
    assert(main.result_title.text == "VICTORIA")
    assert(main.compact_confirm.text == "Resultados")
    assert(not main.compact_confirm.disabled)
    assert(not main.confirm_button.disabled)
    assert(main.board.state == terminal)

    main.results_panel.map_requested.emit()
    assert(not main.results_panel.visible)
    assert(not main.results_scrim.visible)
    main._process(0.0)
    assert(not main.results_panel.visible) # Do not reopen every frame.
    # Stable terminal review never scans the army or reopens a dismissed
    # results modal every frame. Perspective and real HP changes still
    # invalidate the cached banner exactly once.
    var count: int = main.terminal_summary_refresh_count
    var original_detail: String = main.result_detail.text
    var signature: int = main._results_seen_signature
    for frame in range(180):
        main._process(0.0)
        assert(not main.results_panel.visible)
    assert(main.terminal_summary_refresh_count == count)
    assert(main.result_detail.text == original_detail and main.board.state == terminal)
    main.board.message = "Solo cambia el mensaje"
    main.board.view_pan += Vector2(3,0)
    main._process(0.0)
    assert(main.terminal_summary_refresh_count == count)
    main.board.state["faction"] = 1
    main._process(0.0)
    assert(main.terminal_summary_refresh_count == count+1)
    assert(main.result_title.text == "DERROTA")
    assert(main.result_detail.text.contains("HP restante: aliadas 0 | enemigas 13."))
    assert(main._results_seen_signature == signature and not main.results_panel.visible)
    main.board.state = terminal.duplicate(true)
    main._process(0.0)
    assert(main.terminal_summary_refresh_count == count+2)
    assert(main.result_title.text == "VICTORIA" and main.result_detail.text == original_detail)
    assert(not main.results_panel.visible and main.board.state == terminal)
    main.board.state["units"][0]["hp"] -= 1
    main._process(0.0)
    assert(main.terminal_summary_refresh_count == count+3)
    assert(main.result_detail.text.contains("HP restante: aliadas 12 | enemigas 0."))
    assert(main.results_panel.visible)
    main.results_panel.map_requested.emit()
    main.board.state = terminal.duplicate(true)
    main._process(0.0)
    assert(main.terminal_summary_refresh_count == count+4)
    assert(main.result_detail.text == original_detail and main.results_panel.visible)
    main.results_panel.map_requested.emit()
    assert(main.board.state == terminal)
    print("PASS terminal HUD cache: 180 idle frames, 4 exact invalidations, perspective and HP updates, dismissed modal retained")
    _check_modal_authority(main,terminal)
    # Real save/restore of the identical finished match starts a new
    # results lifecycle. Failed restores retain the dismissed presentation.
    var terminal_path := "user://tarvoka_results_reopen_ci.json"
    var missing_path := "user://tarvoka_results_missing_ci.json"
    for suffix in ["",".bak",".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(terminal_path+suffix))
        DirAccess.remove_absolute(ProjectSettings.globalize_path(missing_path+suffix))
    assert(main.board.save_game(terminal_path))
    var old_signature: int = main._results_seen_signature
    assert(not main._load_game(missing_path))
    main._process(0.0)
    assert(main._results_seen_signature == old_signature)
    assert(not main.results_panel.visible and main.board.state == terminal)
    assert(main._load_game(terminal_path))
    assert(main._results_seen_signature == -1)
    assert(main.board.state == terminal)
    main._process(0.0)
    assert(main.results_panel.visible and main.results_scrim.visible)
    main.results_panel.map_requested.emit()
    main._process(0.0)
    assert(not main.results_panel.visible)
    for suffix in ["",".bak",".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(terminal_path+suffix))
    main.compact_confirm.pressed.emit()
    assert(main.results_panel.visible)
    assert(main.board.state == terminal)
    main.results_panel.home_requested.emit()
    assert(main.home_menu.visible)
    assert(not main.results_panel.visible)
    assert(main.board.state == terminal)
    main.home_menu.hide()
    main._open_results_screen()
    main.results_panel.new_battle_requested.emit()
    assert(main.skirmish_setup.visible)
    assert(not main.results_panel.visible)
    assert(main.board.state == terminal) # Before confirmation nothing resets.
    main.skirmish_setup.hide()

    main._confirm_new_game()
    main._process(0.0)
    assert(int(main.board.state["winner"]) == -1)
    assert(not main.results_panel.visible)
    assert(not main.results_scrim.visible)
    assert(main._results_seen_signature == -1)
    assert(not main.compact_confirm.text == "Resultados")
    assert(before["winner"] == -1)

    main.queue_free()
    print("PASS postbattle results: truthful end metrics, both factions, radar-safe modal, preserve finished match, confirm new battle")
    quit(0)

# An open modal must never retain a previous result or perspective after
# the authoritative record changes. A dismissed modal remains dismissed.
func _check_modal_authority(main: Control, terminal: Dictionary) -> void:
    main._open_results_screen()
    assert(main.results_panel.visible and main.results_scrim.visible)
    assert(main.results_panel.report_viewer == 0)
    var signature: int = main._results_seen_signature
    main.board.state["faction"] = 1
    main._process(0.0)
    assert(main.results_panel.visible and main.results_panel.report_viewer == 1)
    assert(main.results_panel.title_label.text.contains("DERROTA") and main.result_title.text == "DERROTA")
    assert(main._results_seen_signature == signature)
    main.board.state = terminal.duplicate(true)
    main._process(0.0)
    assert(main.results_panel.visible and main.results_panel.report_viewer == 0)
    assert(main.results_panel.title_label.text.contains("VICTORIA"))
    main.board.state["units"][2]["hp"] = -1
    var frozen: Dictionary = main.board.state.duplicate(true)
    main._process(0.0)
    assert(not main.results_panel.visible and not main.results_scrim.visible)
    assert(main.results_panel.report_viewer == -1 and main.results_panel.stats_column.get_child_count() == 0)
    assert(main.results_panel.title_label.text.is_empty() and main.results_panel.cause_label.text.is_empty())
    assert(main.result_title.text == "RESULTADOS NO DISPONIBLES")
    assert(main._results_seen_signature == -1)
    for frame in range(24):
        main._process(0.0)
        assert(not main.results_panel.visible and not main.results_scrim.visible)
    assert(main.board.state == frozen)
    main.board.state = terminal.duplicate(true)
    main._process(0.0)
    assert(main.results_panel.visible and main.results_scrim.visible and main.results_panel.report_viewer == 0)
    assert(main.results_panel.stats_column.get_child_count() >= 6)
    # Direct stale requests with an unconfirmed hotseat side must clear
    # both the result controls and the scrim, without exposing old data.
    for value in [null,"0",0.0,true,-1,2,{}]:
        main.board.state = terminal.duplicate(true)
        main._open_results_screen()
        assert(main.results_panel.visible and main.results_scrim.visible)
        main.board.state["faction"] = value
        var invalid: Dictionary = main.board.state.duplicate(true)
        main._open_results_screen()
        assert(not main.results_panel.visible and not main.results_scrim.visible)
        assert(main.results_panel.stats_column.get_child_count() == 0 and main.results_panel.report_viewer == -1)
        assert(main.board.state == invalid)
    main.board.state = terminal.duplicate(true)
    main._open_results_screen()
    assert(main.results_panel.visible and main.results_panel.report_viewer == 0)
    main._process(0.0)
    main.results_panel.map_requested.emit()
    main._process(0.0)
    assert(not main.results_panel.visible and not main.results_scrim.visible and main.board.state == terminal)
    print("PASS terminal modal authority: two live perspectives, invalid record clears native metrics, 24 stable denials, seven invalid viewers and recovery")
