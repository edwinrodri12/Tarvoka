extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Report = preload("res://scripts/ui/BattleReport.gd")
const ResultsData = preload("res://scripts/ui/ResultsData.gd")
const ResultsPanel = preload("res://scripts/ui/ResultsPanel.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Iso = preload("res://scripts/ui/IsoRenderer.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # Main resumes its real autosave during _ready. Redirect user://
    # before even instantiating the scene, never delete a player's slot.
    var original_data_dir := OS.get_user_data_dir()
    ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
    ProjectSettings.set_setting("application/config/custom_user_dir_name",
        "tarvoka-test-terminal-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
    var test_data_dir := OS.get_user_data_dir()
    var auto_path := "user://tarvoka_autosave_v1.json"
    if test_data_dir == original_data_dir or ProjectSettings.globalize_path(auto_path).get_base_dir().simplify_path() != test_data_dir.simplify_path() or DirAccess.make_dir_absolute(test_data_dir) != OK:
        push_error("Terminal outcome QA requires a fresh, isolated user data directory")
        quit(1)
        return
    assert(not FileAccess.file_exists(auto_path))
    _check_terminal_report_facts()
    _check_terminal_banner_parity()
    var scene: PackedScene = load("res://scenes/Main.tscn")
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    var board = screen.get("board")
    assert(board != null and board.require_order_confirmation)
    assert(board.autosave_path == auto_path and board.autosave_enabled)
    var end_button: Button = screen.get("end_button")
    var banner: PanelContainer = screen.get("result_banner")
    var title: Label = screen.get("result_title")
    var terrain: Array = board.state["terrain"].duplicate(true)

    # Victory must come from an actual confirmed attack, not a manually set flag.
    var victory_units := [
        {"id":"A", "faction":0, "hp":10, "pos":Vector2i(1,2),
         "move_points":3, "attack":9, "defense":0, "cover":0, "acted":false},
        {"id":"X", "faction":1, "hp":1, "pos":Vector2i(2,2),
         "move_points":3, "attack":5, "defense":0, "cover":0, "acted":false}
    ]
    board.state = Session.start(victory_units, terrain)
    board.selected_id = "A"
    var before: Dictionary = board.state.duplicate(true)
    board._request_order(Vector2i(2,2), victory_units[1])
    assert(not board.pending_order.is_empty())
    assert(board.state == before)
    assert(board.confirm_pending_order())
    assert(int(board.state["winner"]) == 0)
    screen._process(0.0)
    assert(banner.visible and title.text == "VICTORIA")
    var result_style: StyleBoxFlat = banner.get_theme_stylebox("panel") as StyleBoxFlat
    assert(result_style != null and result_style.bg_color.g > result_style.bg_color.r)
    var detail: Label = screen.get("result_detail")
    assert(detail.text.contains("Aliadas: 1 activas, 0 bajas"))
    assert(detail.text.contains("Enemigas: 0 activas, 1 bajas"))
    assert(end_button.disabled)
    var terminal: Dictionary = board.state.duplicate(true)
    board.finish_turn()
    assert(board.state == terminal)

    # A fatal legal enemy attack must produce DEFEAT through the real AI turn.
    board.new_game()
    var defeat_units := [
        {"id":"A", "faction":0, "hp":2, "pos":Vector2i(1,2),
         "move_points":3, "attack":4, "defense":0, "cover":0, "acted":false},
        {"id":"X", "faction":1, "hp":10, "pos":Vector2i(2,2),
         "move_points":3, "attack":7, "defense":0, "cover":0, "acted":false}
    ]
    board.state = Session.start(defeat_units, terrain)
    board.finish_turn()
    assert(int(board.state["winner"]) == 1)
    assert(board.last_enemy_turn_report.contains("ataques 1."))
    screen._process(0.0)
    assert(banner.visible and title.text == "DERROTA")
    assert(result_style.bg_color.r > result_style.bg_color.g)
    assert(detail.text.contains("Aliadas: 0 activas, 1 bajas"))
    assert(detail.text.contains("Enemigas: 1 activas, 0 bajas"))
    assert(end_button.disabled)
    var ended: Dictionary = board.state.duplicate(true)

    # The ending survives serialization and can't be advanced after loading.
    var save_path := "user://tarvoka_terminal_flow_ci.json"
    assert(board.save_game(save_path))
    board.new_game()
    assert(board.load_game(save_path))
    assert(board.state == ended)
    board.finish_turn()
    assert(board.state == ended)
    screen._process(0.0)
    assert(banner.visible and title.text == "DERROTA")
    for suffix in ["", ".bak", ".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
    # Hotseat uses the active human side, not the fixed single-player side.
    board.ai_enabled = false
    board.autosave_enabled = false
    board.new_game()
    screen._process(0.0)
    var hidden_units := [
        {"id":"A","faction":0,"hp":3,"pos":Vector2i(1,2),
            "move_points":3,"attack":4,"defense":0,"cover":0,"acted":false,"vision":1},
        {"id":"X","faction":1,"hp":9,"pos":Vector2i(8,5),
            "move_points":3,"attack":7,"defense":0,"cover":0,"acted":false,"vision":1}
    ]
    board.state = Session.start(hidden_units,terrain,1,true)
    var red_snapshot: Dictionary = board.state.duplicate(true)
    screen._process(0.0)
    var red_summary: String = screen.battlefield_status.text
    assert(red_summary.contains("ROJO: unidades 1") and red_summary.contains("PV 9"))
    assert(red_summary.contains("Contactos enemigos visibles: 0"))
    assert(not red_summary.contains("PV 3"))
    assert(board.state == red_snapshot)
    var changed_hidden: Dictionary = red_snapshot.duplicate(true)
    changed_hidden["units"][0]["hp"] = 1
    assert(Report.field_summary(changed_hidden,1) == Report.field_summary(red_snapshot,1))
    assert(Report.field_summary(red_snapshot,0).contains("AZUL: unidades 1"))
    assert(Report.field_summary(red_snapshot,-1).is_empty())
    # Distinct army sizes make the renderer's perspective observable.
    var renderer_units: Array = hidden_units.duplicate(true)
    var second_red: Dictionary = renderer_units[1].duplicate(true)
    second_red["id"] = "Y"
    second_red["pos"] = Vector2i(8,6)
    renderer_units.append(second_red)
    board.state = Session.start(renderer_units,terrain,1,true,false,true)
    board.state["economy"]["credits"] = [123,987]
    board.set_isometric(false)
    board.reset_view_camera()
    var renderer_state: Dictionary = board.state.duplicate(true)
    screen._process(0.0)
    assert(board.presentation_viewer() == 1)
    assert(screen.economy_status.text.contains("987 créditos"))
    assert(not screen.economy_status.text.contains("123 créditos"))
    assert(board.frame_player_force())
    var red_pan: Vector2 = board.view_pan
    board.state["units"][0]["pos"] = Vector2i(2,3)
    assert(board.frame_player_force())
    assert(board.view_pan.is_equal_approx(red_pan))
    board.state = renderer_state.duplicate(true)
    board.reset_view_camera()
    var hidden_point: Vector2 = board._board_origin()+Vector2(1.5,2.5)*board._cell_size()
    var own_point: Vector2 = board._board_origin()+Vector2(8.5,5.5)*board._cell_size()
    board._tap(hidden_point)
    assert(board.inspected_enemy_id.is_empty() and board.selected_id.is_empty())
    board._tap(own_point)
    assert(board.selected_id == "X")
    assert(board.state == renderer_state)
    board.set_isometric(true)
    board.queue_redraw()
    await process_frame
    await process_frame
    assert(int(Iso.last_frame_stats.get("units_drawn",-1)) == 2)
    # Turn handoff discards the previous player's transient private effects.
    board.motion_effects.append({"id":"X","from":Vector2i(8,4),"to":Vector2i(8,5),"elapsed":0.0})
    board.combat_effects.append({"origin":Vector2i(8,5),"target":Vector2i(8,4),"elapsed":0.0})
    board.unit_headings["X"] = Vector2i(0,1)
    board.finish_turn()
    assert(board.presentation_viewer() == 0)
    assert(board.motion_effects.is_empty() and board.combat_effects.is_empty())
    assert(board.unit_headings.is_empty() and board.inspected_cell == Vector2i(-1,-1))
    assert(board.selected_id.is_empty() and board.inspected_enemy_id.is_empty())
    await process_frame
    await process_frame
    assert(int(Iso.last_frame_stats.get("units_drawn",-1)) == 1)
    screen._process(0.0)
    assert(screen.economy_status.text.contains("créditos"))
    # An observed blue unit is inspectable by red, unlike the hidden blue
    # unit above. Red's own unit must never be treated as enemy intel.
    var adjacent_units: Array = hidden_units.duplicate(true)
    adjacent_units[0]["pos"] = Vector2i(7,5)
    board.state = Session.start(adjacent_units,terrain,1,true)
    board.set_isometric(false)
    board.reset_view_camera()
    board._tap(board._board_origin()+Vector2(7.5,5.5)*board._cell_size())
    assert(board.inspected_enemy_id == "A")
    assert(board.enemy_inspection_hints().get("valid",false))
    assert(board.enemy_inspection_hints().get("id","") == "A")
    board._inspect_enemy(adjacent_units[1])
    assert(board.inspected_enemy_id == "A")
    board.set_isometric(true)
    board.queue_redraw()
    await process_frame
    await process_frame
    assert(int(Iso.last_frame_stats.get("units_drawn",-1)) == 2)
    assert(board.enemy_inspection_hints().get("valid",false))
    print("PASS hotseat render privacy: red selection, own economy, rendered armies and clean handoff")

    # Red wins with a real confirmed attack while it is the active side.
    var hotseat_units: Array = defeat_units.duplicate(true)
    board.state = Session.start(hotseat_units,terrain,1,false)
    board.selected_id = "X"
    board._request_order(Vector2i(1,2),hotseat_units[0])
    assert(not board.pending_order.is_empty())
    assert(board.confirm_pending_order())
    assert(int(board.state["winner"]) == 1)
    var red_terminal: Dictionary = board.state.duplicate(true)
    screen._process(0.0)
    assert(banner.visible and title.text == "VICTORIA")
    assert(result_style.bg_color.g > result_style.bg_color.r)
    assert(screen.results_panel.title_label.text.contains("VICTORIA"))
    assert(detail.text.contains("Aliadas: 1 activas, 0 bajas"))
    assert(detail.text.contains("Enemigas: 0 activas, 1 bajas"))
    assert(board.state == red_terminal)
    print("PASS hotseat perspective: own HP, hidden contact privacy and real red victory")

    screen.queue_free()
    await process_frame
    for suffix in ["", ".bak", ".tmp"]:
        if FileAccess.file_exists(auto_path + suffix):
            assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(auto_path + suffix)) == OK)
    assert(DirAccess.remove_absolute(test_data_dir) == OK)
    print("PASS terminal storage isolation: Main autosave restricted to fresh process directory")
    print("PASS full battle outcomes: actual player victory, AI defeat, save/load and terminal lock")
    quit(0)

# Unredacted result metrics need the same typed authority as terminal fog.
# A malformed optional ledger must not become a false zero or a win cause.
func _check_terminal_report_facts() -> void:
    var panel = ResultsPanel.new()
    root.add_child(panel)
    var phases: int = 0
    var armies: int = 0
    var ledgers: int = 0
    var relays: int = 0
    for winner in [0,1]:
        var base: Dictionary = Session.start([
            Roles.make_unit("A",0,Vector2i(1,1),"line"),
            Roles.make_unit("X",1,Vector2i(8,5),"line")
        ],Scenarios.terrain(0),winner,true,true,true)
        base["winner"] = winner
        base["control"]["scores"][winner] = base["control"]["target"]
        var canonical: Dictionary = ResultsData.report(base)
        assert(canonical["valid"] and canonical["relay_victory"] and canonical["has_economy"])
        assert(canonical["survivors"] == [1,1] and canonical["hp"] == [10,10])
        for index in range(9):
            var state: Dictionary = base.duplicate(true)
            if index == 8:
                state.erase("winner")
            else:
                state["winner"] = [null,"0",0.0,true,-1,2,{},[]][index]
            var frozen: Dictionary = state.duplicate(true)
            panel.open_for(base,winner)
            assert(panel.visible)
            panel.open_for(state,winner)
            assert(not panel.visible and ResultsData.report(state) == {"valid":false} and state == frozen)
            phases += 1
        for field in ["id","faction","hp"]:
            var values: Array = {"id":[null,"",5,true,{},[]],
                "faction":[null,str(winner),float(winner),bool(winner),-1,{}],
                "hp":[null,"10",10.0,true,-1,{}]}[field]
            for value in values:
                var state: Dictionary = base.duplicate(true)
                state["units"][0][field] = value
                var frozen: Dictionary = state.duplicate(true)
                assert(ResultsData.report(state) == {"valid":false} and state == frozen)
                armies += 1
        var duplicate: Dictionary = base.duplicate(true)
        duplicate["units"][1]["id"] = duplicate["units"][0]["id"]
        assert(ResultsData.report(duplicate) == {"valid":false})
        armies += 1
        for field in ["credits","owner","kind","modern"]:
            for index in range(4):
                var state: Dictionary = base.duplicate(true)
                match field:
                    "credits": state["economy"]["credits"][winner] = [null,"300",300.0,true][index]
                    "owner": state["economy"]["sites"][0]["owner"] = [null,"0",0.0,true][index]
                    "kind": state["economy"]["sites"][0]["kind"] = [null,"unknown",0,true][index]
                    "modern": state["economy"]["modern"] = [null,"true",1,{}][index]
                var frozen: Dictionary = state.duplicate(true)
                var report: Dictionary = ResultsData.report(state)
                assert(report["valid"] and not report["has_economy"] and report["has_relay"])
                assert(report["survivors"] == canonical["survivors"] and report["signal"] == canonical["signal"] and state == frozen)
                ledgers += 1
        for field in ["score","target","owner"]:
            for index in range(4):
                var state: Dictionary = base.duplicate(true)
                var value: Variant = [null,"5",5.0,true][index]
                match field:
                    "score": state["control"]["scores"][winner] = value
                    "target": state["control"]["target"] = value
                    "owner": state["control"]["nodes"][0]["owner"] = value
                var frozen: Dictionary = state.duplicate(true)
                var report: Dictionary = ResultsData.report(state)
                assert(report["valid"] and not report["has_relay"] and not report["relay_victory"] and report["has_economy"])
                assert(report["cause"] == "Victoria confirmada en una partida anterior" and state == frozen)
                relays += 1
        assert(ResultsData.report(base) == canonical)
        panel.open_for(base,winner)
        assert(panel.visible and panel.title_label.text.contains("VICTORIA"))
    assert(phases == 18 and armies == 38 and ledgers == 32 and relays == 24)
    panel.queue_free()
    print("PASS terminal report facts: 18 invalid phases, 38 invalid army records, 32 invalid economies, 24 invalid relay ledgers, exact recovery")

# Compact and detailed result surfaces must agree, without guessing a
# cause from malformed relay records or treating a lost match as victory.
func _check_terminal_banner_parity() -> void:
    var panel: Control = ResultsPanel.new()
    root.add_child(panel)
    var cases: int = 0
    for winner in [0,1]:
        var base: Dictionary = Session.start([
            Roles.make_unit("A",0,Vector2i(1,1),"line"),
            Roles.make_unit("X",1,Vector2i(8,5),"line")
        ],Scenarios.terrain(0),winner,false,true,true)
        base["winner"] = winner
        for mode in range(6):
            var state: Dictionary = base.duplicate(true)
            match mode:
                0:
                    state.erase("control")
                    state["units"][1-winner]["hp"] = 0
                1:
                    state["control"]["scores"][winner] = state["control"]["target"]
                2:
                    state.erase("control")
                3:
                    state["control"]["scores"][winner] = "999"
                4:
                    state["units"][0]["hp"] = "10"
                5:
                    state["winner"] = str(winner)
            var frozen: Dictionary = state.duplicate(true)
            for viewer in [0,1]:
                var compact: Dictionary = ResultsData.banner(state,viewer)
                var report: Dictionary = ResultsData.report(state)
                panel.open_for(state,viewer)
                assert(compact["valid"] == report["valid"] and panel.visible == report["valid"])
                if mode >= 4:
                    assert(compact["title"] == "RESULTADOS NO DISPONIBLES" and compact["summary"].is_empty())
                    assert(not compact["relay_victory"] and not compact["victory"])
                else:
                    assert(compact["victory"] == (winner == viewer))
                    assert(panel.title_label.text.contains(compact["title"]))
                    assert(compact["detail"].contains(compact["summary"]))
                    assert(compact["summary"].contains("PV restante: aliadas %d | enemigas %d." % [report["hp"][viewer],report["hp"][1-viewer]]))
                    assert(compact["relay_victory"] == (mode == 1))
                    assert(compact["summary"].contains("Señal final:") == (mode == 1))
                    if mode in [2,3]:
                        assert(compact["detail"].begins_with("Victoria confirmada en una partida anterior." if winner == viewer else "Derrota confirmada en una partida anterior."))
                    elif mode == 1:
                        assert(compact["detail"].begins_with("Control territorial asegurado." if winner == viewer else "El enemigo alcanzó la señal territorial."))
                    else:
                        assert(compact["detail"].begins_with("Objetivo cumplido." if winner == viewer else "Tu ejército fue derrotado."))
                assert(state == frozen)
                cases += 1
    assert(cases == 24)
    assert(not ResultsData.banner({"winner":0,"units":[]},-1)["valid"])
    panel.queue_free()
    print("PASS terminal banner parity: 24 viewer/outcome combinations, confirmed causes and scores, unavailable data denied")
