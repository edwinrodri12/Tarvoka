extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Report = preload("res://scripts/ui/BattleReport.gd")
const Iso = preload("res://scripts/ui/IsoRenderer.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var scene: PackedScene = load("res://scenes/Main.tscn")
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    var board = screen.get("board")
    assert(board != null and board.require_order_confirmation)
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
    assert(board.last_enemy_turn_report.contains("1 ataques"))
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
    assert(red_summary.contains("ROJO: unidades 1") and red_summary.contains("HP 9"))
    assert(red_summary.contains("Contactos enemigos visibles: 0"))
    assert(not red_summary.contains("HP 3"))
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
    assert(screen.economy_status.text.contains("987 creditos"))
    assert(not screen.economy_status.text.contains("123 creditos"))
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
    # A finger still held when the next human takes over may not select
    # their units when it is finally released.
    var old_finger := InputEventScreenTouch.new()
    old_finger.index = 21
    old_finger.pressed = true
    old_finger.position = board.size*0.5
    board._gui_input(old_finger)
    assert(board._touch_points.has(21))
    board.finish_turn()
    assert(board.presentation_viewer() == 0)
    assert(board._touch_points.is_empty() and not board.touch_active)
    var new_turn: Dictionary = board.state.duplicate(true)
    old_finger.pressed = false
    board._gui_input(old_finger)
    assert(board.state == new_turn)
    assert(board.selected_id.is_empty() and board.pending_order.is_empty())
    assert(board.motion_effects.is_empty() and board.combat_effects.is_empty())
    assert(board.unit_headings.is_empty() and board.inspected_cell == Vector2i(-1,-1))
    assert(board.selected_id.is_empty() and board.inspected_enemy_id.is_empty())
    await process_frame
    await process_frame
    assert(int(Iso.last_frame_stats.get("units_drawn",-1)) == 1)
    screen._process(0.0)
    assert(screen.economy_status.text.contains("creditos"))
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

    var auto_path := "user://tarvoka_autosave_v1.json"
    for suffix in ["", ".bak", ".tmp"]:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(auto_path + suffix))
    screen.queue_free()
    print("PASS full battle outcomes: actual player victory, AI defeat, save/load and terminal lock")
    quit(0)
