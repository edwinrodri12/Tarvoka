extends SceneTree

const Compare = preload("res://scripts/ui/DestinationComparison.gd")
const ComparisonPanel = preload("res://scripts/ui/DestinationComparisonPanel.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Threat = preload("res://scripts/ui/ThreatAwarenessData.gd")
const MoveRisk = preload("res://scripts/ui/MoveRiskComparison.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")

func _initialize() -> void:
    call_deferred("_run")

func _terrain() -> Array:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    terrain[3][4] = "forest"
    terrain[2][3] = "mountain"
    return terrain

func _run() -> void:
    _check_shared_route_quotes()
    var own: Dictionary = Roles.make_unit("A",0,Vector2i(3,3),"line")
    var enemy: Dictionary = Roles.make_unit("X",1,Vector2i(5,3),"tank")
    enemy["move_points"] = 0
    var hidden: Dictionary = Roles.make_unit("Y",1,Vector2i(9,7),"tank")
    hidden["move_points"] = 0
    var battle: Dictionary = Session.start([own,enemy,hidden],_terrain(),0,false,false,false,false)
    var original: Dictionary = battle.duplicate(true)
    var first: Vector2i = Vector2i(4,3)
    var second: Vector2i = Vector2i(3,2)
    var third: Vector2i = Vector2i(2,3)
    var rows: Array = [first,second,third]
    var comparison: Dictionary = Compare.compare(battle,"A",rows,0,false)
    assert(comparison["valid"] and comparison["count"] == 3)
    _check_panel_authority(comparison)
    _check_quote_arithmetic()
    assert(comparison["rows"].size() == 3)
    assert(comparison["rows"][0]["slot"] == 1)
    assert(comparison["rows"][0]["pos"] == first)
    assert(comparison["rows"][0]["cover"] == 1)
    assert(comparison["rows"][0]["threats"] == 1)
    assert(comparison["rows"][0]["visible_targets"] >= 1)
    assert(comparison["rows"][1]["cover"] == 2)
    assert(comparison["rows"][1]["cost"] > comparison["rows"][2]["cost"])
    assert(comparison["rows"][2]["cover"] == 0)
    assert(comparison["source"] == Vector2i(3,3))
    assert(battle == original)
    assert(not Compare.compare(battle,"A",[],0)["valid"])
    assert(not Compare.compare(battle,"A",[first,first],0)["valid"])
    assert(not Compare.compare(battle,"A",[first,second,third,Vector2i(1,3)],0)["valid"])
    assert(not Compare.compare(battle,"A",[first,Vector2i(9,7)],0)["valid"])
    assert(not Compare.compare(battle,"X",[first],0)["valid"])
    assert(not Compare.compare(battle,"A",[first],1)["valid"])
    assert(not Compare.compare({}, "A", [first],0)["valid"])
    var terminal: Dictionary = battle.duplicate(true)
    terminal["winner"] = 0
    assert(not Compare.compare(terminal,"A",[first],0)["valid"])
    var phase_denied:int=0
    for field in ["winner","faction"]:
        for bad_value in [null,false,"0",2]:
            var malformed:Dictionary=battle.duplicate(true)
            malformed[field]=bad_value
            var frozen:Dictionary=malformed.duplicate(true)
            assert(not Compare.compare(malformed,"A",[first],0)["valid"] and malformed==frozen)
            phase_denied+=1
    assert(phase_denied==8)
    print("PASS destination typed authority: eight invalid phases rejected, exact state preserved")

    var fog: Dictionary = Session.start([own,enemy,hidden],_terrain(),0,true,false,false,false)
    var visible: Dictionary = Visibility.visible_cells(fog,0)
    assert(visible.has(first) and not visible.has(Vector2i(9,7)))
    var fog_result: Dictionary = Compare.compare(fog,"A",[first,second],0,true)
    assert(fog_result["valid"] and fog_result["fog"])
    assert(fog_result["count"] == 2)
    var masked: Dictionary = fog.duplicate(true)
    for unit in masked["units"]:
        if str(unit["id"]) == "Y":
            unit["move_points"] = 10
            unit["attack_range"] = 8
            unit["hp"] = 1
        if str(unit["id"]) == "X":
            unit["ammo"] = 0
            unit["fuel"] = 0
            unit["acted"] = true
    assert(Compare.compare(masked,"A",[first,second],0,true) == fog_result)
    var foe_turn: Dictionary = battle.duplicate(true)
    foe_turn["faction"] = 1
    for unit in foe_turn["units"]:
        if str(unit["id"]) == "X":
            unit["move_points"] = 3
    assert(not Compare.compare(foe_turn,"A",[first],0,true)["valid"])
    assert(Compare.compare(foe_turn,"X",[Vector2i(5,2)],1,false)["valid"])

    # Actual Main and TouchBoard: tap inputs in compare mode never move or
    # attack, even if user taps a known enemy or a fourth legal endpoint.
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main.board.require_order_confirmation = true
    main.board.state = original.duplicate(true)
    main.board.selected_id = "A"
    main.board.pending_order.clear()
    main.board.threat_preview_enabled = false
    main._set_compact_hud(true)
    main._process(0.0)
    assert(main.compact_compare_button != null and main.sidebar_compare_button != null)
    assert(not main.compact_compare_button.disabled)
    assert(main.compact_compare_button.is_visible_in_tree())
    assert(not main.compact_compare_panel.visible)
    assert(main.board.state == original)
    main.compact_compare_button.emit_signal("pressed")
    assert(main.board.compare_mode)
    assert(main.compact_compare_panel.visible)
    assert(main.compact_compare_panel.title_label.text.contains("0/3"))
    assert(main.board.selected_id == "A")
    var before: Dictionary = main.board.state.duplicate(true)
    main.board.toggle_compared_cell(first)
    main.board.toggle_compared_cell(second)
    main.board.toggle_compared_cell(third)
    main._process(0.0)
    assert(main.board.comparison_cells().size() == 3)
    assert(main.compact_compare_panel.line_rows[2].visible)
    assert(main.compact_compare_panel.is_visible_in_tree())
    assert(main.compact_compare_panel.choose_buttons[1].is_visible_in_tree())
    assert(main.compact_compare_panel.get_parent()==main.immersive_battle_hud)
    assert(main.compact_compare_panel.rows_scroll!=null)
    await process_frame
    await process_frame
    main._layout_compact_comparison()
    await process_frame
    assert(main.immersive_battle_hud.get_global_rect().encloses(main.compact_compare_panel.get_global_rect()))
    assert(not main.compact_compare_panel.get_global_rect().intersects(main.compact_compare_button.get_global_rect()))
    assert(main.compact_compare_panel.choose_buttons[1].custom_minimum_size.y>=44)
    main.sidebar_compare_panel.choose_buttons[1].pressed.emit()
    assert(main.board.compare_mode and main.board.pending_order.is_empty())
    assert(main.compact_compare_panel.line_labels[0].text.contains("Cob +1"))
    assert(main.compact_compare_panel.line_labels[1].text.contains("Cob +2"))
    assert(main.compact_compare_panel.line_labels[0].text.contains("Tiro"))
    assert(not main.board.toggle_compared_cell(Vector2i(1,3)))
    assert(main.board.comparison_cells().size() == 3)
    assert(main.board.pending_order.is_empty())
    assert(main.board.state == before)
    main.board.toggle_compared_cell(third)
    assert(main.board.comparison_cells().size() == 2)
    main.board.toggle_compared_cell(third)
    assert(main.board.comparison_cells().size() == 3)

    # A tap on the ENEMY cannot stage an attack while comparison is active.
    main.board._tap(main.board._board_origin()+(Vector2(Vector2i(5,3))+Vector2(0.5,0.5))*main.board._cell_size())
    assert(main.board.compare_mode)
    assert(main.board.pending_order.is_empty())
    assert(main.board.state == before)

    # Choosing slot 2 only prepares the same ordinary pending move.
    main.compact_compare_panel.choose_buttons[1].emit_signal("pressed")
    assert(not main.board.compare_mode)
    assert(main.board.comparison_cells().is_empty())
    assert(main.board.pending_order.get("kind","") == "move")
    assert(main.board.pending_order.get("cell") == second)
    assert(main.board.state == before)
    main._process(0.0)
    assert(not main.compact_compare_panel.visible)
    assert(main.compact_move_risk_card.visible)
    assert(main.board.state == before)
    main._cancel_selection()
    assert(main.board.pending_order.is_empty())
    assert(main.board.state == before)
    main._process(0.0)
    assert(not main.compact_compare_panel.visible)

    # The same controller works for isometric and desktop HUD, and hotseat.
    main.board.selected_id = "A"
    main._set_compact_hud(false)
    main.board.set_isometric(true)
    main._process(0.0)
    main.sidebar_compare_button.emit_signal("pressed")
    main.board.toggle_compared_cell(first)
    main._process(0.0)
    assert(main.sidebar_compare_panel.visible)
    assert(main.sidebar_compare_panel.line_labels[0].text.contains("Riesgo 1"))
    main.sidebar_compare_panel.choose_buttons[0].emit_signal("pressed")
    assert(main.board.pending_order.get("cell") == first)
    assert(main.board.state == before)
    assert(main.board.confirm_pending_order())
    assert(main.board.state != before)
    assert(main.board.pending_order.is_empty())
    assert(not main.board.compare_mode)

    main.board.state = foe_turn.duplicate(true)
    main.board.ai_enabled = false
    main.board.selected_id = "X"
    main.board.pending_order.clear()
    main._process(0.0)
    assert(not main.sidebar_compare_button.disabled)
    main.sidebar_compare_button.emit_signal("pressed")
    assert(main.board.compare_mode)
    main.board.ai_enabled = true
    main._process(0.0)
    assert(not main.board.compare_mode)
    assert(main.board.comparison_cells().is_empty())
    assert(not main.sidebar_compare_panel.visible)
    _check_comparison_context(main,original,first)

    main.queue_free()
    print("PASS destination comparison: 3 legal positions, supply-safe visible fire, fog/hotseat, real two-stage choice, classic+iso, no mutations")
    quit(0)

# Comparison is a view-local quote. Reject stale identity and authority
# before a panel callback can stage a destination on another battle.
func _check_comparison_context(main:Control,fixture:Dictionary,cell:Vector2i)->void:
    var board:Control=main.board
    board.ai_enabled=false
    board.require_order_confirmation=true
    var denied:=0
    for mode in ["campaign","ai","terminal","equal_state","pending"]:
        board.state=fixture.duplicate(true)
        board.cancel_selection()
        board.selected_id="A"
        board.campaign_locked=false
        board._ai_running=false
        main._process(0.0)
        assert(board.can_compare_destinations())
        assert(board.toggle_destination_comparison())
        assert(board.toggle_compared_cell(cell))
        main._process(0.0)
        assert(main.sidebar_compare_panel.visible and board.comparison_cells()==[cell])
        var key:int=main._battle_summary_key()
        if mode=="campaign":
            board.campaign_locked=true
        elif mode=="ai":
            board._ai_running=true
        elif mode=="terminal":
            board.state["winner"]=0
        elif mode=="equal_state":
            var old:Dictionary=board.state
            board.state=old.duplicate(true)
            assert(board.state==old and not is_same(board.state,old))
            assert(board.comparison_state_replaced() and main._battle_summary_key()!=key)
        else:
            board.pending_order={"kind":"move","unit_id":"A","cell":cell,"target_id":""}
        var exact:Dictionary=board.state
        var snapshot:Dictionary=exact.duplicate(true)
        var pending_ref:Dictionary=board.pending_order
        var pending_snapshot:Dictionary=pending_ref.duplicate(true)
        # Force an old prepare callback before the next UI frame.
        main.sidebar_compare_panel.choose_buttons[0].pressed.emit()
        assert(not board.compare_mode and board.comparison_cells().is_empty())
        assert(is_same(board.state,exact) and board.state==snapshot)
        assert(is_same(board.pending_order,pending_ref) and board.pending_order==pending_snapshot)
        assert(board._compare_state_ref.is_empty())
        main._process(0.0)
        assert(not main.sidebar_compare_panel.visible and not main.compact_compare_panel.visible)
        if mode!="equal_state":
            assert(main.sidebar_compare_button.disabled and main.compact_compare_button.disabled and main.expanded_compare_button.disabled)
            assert(not board.toggle_destination_comparison())
        else:
            assert(not main.sidebar_compare_button.disabled)
        denied+=1
    board.state=fixture.duplicate(true)
    board.campaign_locked=false
    board._ai_running=false
    board.cancel_selection()
    board.selected_id="A"
    # Comparison remains two-stage even with ordinary tap confirmation off.
    board.require_order_confirmation=false
    main._process(0.0)
    assert(board.toggle_destination_comparison() and board.toggle_compared_cell(cell))
    var before:Dictionary=board.state.duplicate(true)
    assert(board.stage_compared_destination(cell))
    assert(board.state==before and not board.compare_mode and board._compare_state_ref.is_empty())
    assert(board.pending_order.get("cell")==cell)
    var expected:Dictionary=Session.move(before,"A",cell)
    assert(expected["valid"] and board.confirm_pending_order())
    assert(board.state==expected["state"] and denied==5)
    print("PASS comparison context identity: five stale selections denied, three controls locked and exact two-stage recovery")


func _check_panel_authority(valid:Dictionary)->void:
    var host:=Control.new()
    root.add_child(host)
    var panel=ComparisonPanel.new()
    panel.compact=true
    host.add_child(panel)
    var requests:Array=[]
    panel.destination_chosen.connect(func(cell:Vector2i): requests.append(cell))
    var frozen:Dictionary=valid.duplicate(true)
    var denied:int=0
    var recovered:int=0
    for mode in range(10):
        var bad:Dictionary=valid.duplicate(true)
        match mode:
            0: bad["valid"]="true"
            1: bad["count"]=2
            2: bad["rows"]=null
            3:
                # The actual presenter returns Array[Dictionary]. Model
                # a malformed external payload with an untyped array.
                var untyped: Array = []
                for entry in bad["rows"]:
                    untyped.append(entry)
                untyped[1]=false
                bad["rows"]=untyped
            4: bad["rows"][1]["pos"]=bad["rows"][0]["pos"]
            5: bad["rows"][1]["pos"]=Vector2i(-1,0)
            6: bad["rows"][1]["slot"]=1
            7: bad["rows"][1]["cost"]="2"
            8: bad["rows"][1]["threats"]=-1
            9: bad["rows"].append(bad["rows"][0])
        var snapshot:Dictionary=bad.duplicate(true)
        panel.bind_comparison(bad,true)
        assert(panel._cells.is_empty())
        for button in panel.choose_buttons:
            assert(button.disabled)
            button.disabled=false
            button.pressed.emit()
            denied+=1
        assert(requests.size()==recovered and bad==snapshot)
        panel.bind_comparison(valid,true)
        panel.choose_buttons[0].pressed.emit()
        recovered+=1
        assert(requests.size()==recovered and requests.back()==valid["rows"][0]["pos"])
    for hidden in [host,panel,panel.line_rows[0],panel.choose_buttons[0]]:
        hidden.hide()
        panel.choose_buttons[0].pressed.emit()
        assert(requests.size()==recovered)
        hidden.show()
        denied+=1
    panel.choose_buttons[0].disabled=true
    panel.choose_buttons[0].pressed.emit()
    assert(requests.size()==recovered)
    denied+=1
    panel.bind_comparison(valid,false)
    panel.choose_buttons[0].pressed.emit()
    assert(requests.size()==recovered)
    denied+=1
    panel.bind_comparison(valid,true)
    panel.choose_buttons[2].pressed.emit()
    assert(requests.back()==valid["rows"][2]["pos"])
    recovered+=1
    assert(requests.size()==recovered and valid==frozen and denied==36 and recovered==11)
    host.queue_free()
    print("PASS destination panel authority: 36 invalid callbacks blocked, 11 valid recoveries, exact immutable rows")

# Frozen original callers from 16142f22, before the shared route quote.
static func _legacy_move(state: Dictionary, pending: Dictionary,
        viewer: int = 0, vs_ai: bool = false) -> Dictionary:
    var invalid: Dictionary = {"valid":false}
    if not pending.get("kind") is String or pending["kind"] != "move" or not Threat.active_view(state,viewer,vs_ai):
        return invalid
    if not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return invalid
    if not pending.get("unit_id") is String:
        return invalid
    var unit_id: String = pending["unit_id"]
    var destination = pending.get("cell",null)
    if unit_id.is_empty() or not destination is Vector2i or not Rules.inside(destination,state["terrain"]):
        return invalid
    # Check actor identity and position before invoking the core hints.
    var source: Vector2i = Vector2i(-1,-1)
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id") is String and unit["id"] == unit_id and unit.get("faction") is int and unit["faction"] == viewer and unit.get("hp") is int and unit["hp"] > 0:
            if not unit.get("pos") is Vector2i:
                return invalid
            source = unit["pos"]
            break
    if not Rules.inside(source,state["terrain"]) or source == destination:
        return invalid
    # Confirmations can become stale after a restored save or another action.
    # Never describe an illegal destination as if it were reachable.
    var legal_moves: Dictionary = Hints.for_unit(state,unit_id).get("moves",{})
    if not legal_moves.has(destination):
        return invalid
    # This calculation intentionally works without enabling the optional
    # full-map "Riesgo" overlay. The panel is shown only for a pending move.
    var risk: Dictionary = Threat.preview(state,unit_id,viewer,vs_ai)
    var cells: Dictionary = risk.get("cells",{})
    if not bool(risk.get("valid",false)) or not cells.has(source) or not cells.has(destination):
        return invalid
    var current: Dictionary = cells[source]
    var target: Dictionary = cells[destination]
    var current_threats: int = int(current.get("threats",0))
    var next_threats: int = int(target.get("threats",0))
    var current_cover: int = int(current.get("cover",0))
    var next_cover: int = int(target.get("cover",0))
    var threat_delta: int = next_threats-current_threats
    var cover_delta: int = next_cover-current_cover
    var tier := "same"
    var headline := "EXPOSICIÓN CONOCIDA SIN CAMBIOS"
    if threat_delta > 0:
        tier = "higher"
        headline = "MAYOR EXPOSICIÓN A ENEMIGOS VISIBLES"
    elif threat_delta < 0:
        tier = "lower"
        headline = "MENOR EXPOSICIÓN CONOCIDA"
    elif cover_delta > 0:
        tier = "cover_up"
        headline = "COBERTURA DEFENSIVA MEJORADA"
    elif cover_delta < 0:
        tier = "cover_down"
        headline = "PIERDES COBERTURA DEFENSIVA"
    var caveat: String = ("Cálculo teórico: no se conoce la munición ni las órdenes del rival. "
        + ("La niebla puede ocultar otras amenazas." if bool(risk.get("fog",false))
            else "No garantiza que la casilla sea segura."))
    return {
        "valid":true,"unit_id":unit_id,"from":source,"to":destination,
        "move_cost":int(legal_moves[destination]),
        "threat_before":current_threats,"threat_after":next_threats,
        "threat_delta":threat_delta,"cover_before":current_cover,
        "cover_after":next_cover,"cover_delta":cover_delta,
        "tier":tier,"headline":headline,"caveat":caveat,
        "contacts":int(risk.get("contacts",0)),
        "fog":bool(risk.get("fog",false))
    }

static func _legacy_destination(state: Dictionary, unit_id: String, candidates: Array,
        viewer: int = 0, vs_ai: bool = false) -> Dictionary:
    var empty := {"valid":false,"unit_id":"","rows":[],"count":0,
        "source":Vector2i(-1,-1),"fog":false}
    if candidates.is_empty() or candidates.size() > Compare.MAX_CANDIDATES or unit_id.is_empty() or viewer not in [0,1]:
        return empty
    if not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return empty
    if not state.get("winner") is int or state["winner"] != -1 or not state.get("faction") is int or state["faction"] != viewer or (vs_ai and viewer != 0):
        return empty
    var friendly: Dictionary = {}
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id") is String and unit["id"] == unit_id and unit.get("hp") is int and unit["hp"] > 0 and unit.get("faction") is int and unit["faction"] == viewer:
            friendly = unit
            break
    if friendly.is_empty() or not Turns.can_act(friendly,viewer):
        return empty
    var source = friendly.get("pos",null)
    if not source is Vector2i or not Rules.inside(source,state["terrain"]):
        return empty
    var legal: Dictionary = Hints.for_unit(state,unit_id).get("moves",{})
    var risk: Dictionary = Threat.preview(state,unit_id,viewer,vs_ai)
    if not bool(risk.get("valid",false)):
        return empty
    var cells: Dictionary = risk.get("cells",{})
    if not cells.has(source):
        return empty
    var fog: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state,viewer) if fog else {}
    var observed: Array = []
    for enemy in state["units"]:
        if not enemy is Dictionary or int(enemy.get("hp",0)) <= 0 or int(enemy.get("faction",-1)) == viewer:
            continue
        var position = enemy.get("pos",null)
        if position is Vector2i and (not fog or visible.has(position)):
            observed.append(enemy)
    var original: Dictionary = cells[source]
    var rows: Array[Dictionary] = []
    var chosen: Dictionary = {}
    for i in range(candidates.size()):
        var cell = candidates[i]
        if not cell is Vector2i or chosen.has(cell) or not legal.has(cell) or not cells.has(cell):
            return empty
        chosen[cell] = true
        var point: Dictionary = cells[cell]
        var armed := int(friendly.get("attack",0)) > 0 and Logistics.can_fire(friendly)
        var fire_targets := 0
        if armed:
            # Legally reachable post-move position, but *currently visible*
            # targets only. Future sight after movement is unknown by design.
            var projected: Dictionary = friendly.duplicate()
            projected["pos"] = cell
            for enemy in observed:
                if Domains.can_attack(projected,enemy) and Turns.in_attack_range(projected,enemy):
                    fire_targets += 1
        rows.append({
            "slot":i+1,"pos":cell,
            "cost":int(legal[cell]),
            "threats":int(point.get("threats",0)),
            "threat_delta":int(point.get("threats",0))-int(original.get("threats",0)),
            "cover":int(point.get("cover",0)),
            "cover_delta":int(point.get("cover",0))-int(original.get("cover",0)),
            "visible_targets":fire_targets
        })
    return {
        "valid":true,"unit_id":unit_id,"rows":rows,"count":rows.size(),
        "source":source,"current_threats":int(original.get("threats",0)),
        "current_cover":int(original.get("cover",0)),"fog":fog,
        "note":("Riesgo teórico de enemigos visibles. La niebla oculta más amenazas posibles."
            if fog else "Riesgo teórico de enemigos visibles; no asegura casillas seguras.")
    }

func _check_shared_route_quotes() -> void:
    var parity: int=0
    var denied: int=0
    var pairs: int=0
    for side in [0,1]:
        for fog in [false,true]:
            var actor: Dictionary=Roles.make_unit("A",side,Vector2i(3,3),"line")
            var foe: Dictionary=Roles.make_unit("X",1-side,Vector2i(5,3),"tank")
            foe["move_points"]=0
            var hidden: Dictionary=Roles.make_unit("Y",1-side,Vector2i(9,7),"tank")
            hidden["move_points"]=0
            var state: Dictionary=Session.start([actor,foe,hidden],_terrain(),side,fog,false,false,false)
            var frozen: Dictionary=state.duplicate(true)
            var cells: Array=[Vector2i(4,3),Vector2i(3,2),Vector2i(2,3)]
            var legal: Dictionary=Hints.for_unit(state,"A")["moves"]
            var quote: Dictionary={"stale":true}
            var risk: Dictionary=Threat.preview_with_routes(state,"A",side,false,cells,quote)
            assert(risk==Threat.preview(state,"A",side) and risk["valid"])
            assert(quote["source"]==Vector2i(3,3) and quote["moves"].size()==3 and not quote.has("stale"))
            assert(quote["visible"]==(Visibility.visible_cells(state,side) if fog else {}))
            for cell in cells:
                assert(quote["moves"][cell]==legal[cell] and risk["cells"].has(cell))
            quote["moves"].clear()
            quote["visible"].clear()
            assert(state==frozen and Hints.for_unit(state,"A")["moves"]==legal)
            for subset in [[cells[0]],[cells[0],cells[1]],cells,[cells[2],cells[1],cells[0]]]:
                assert(Compare.compare(state,"A",subset,side)==_legacy_destination(state,"A",subset,side))
                parity+=1
                for cell in subset:
                    var order: Dictionary={"kind":"move","unit_id":"A","cell":cell}
                    assert(MoveRisk.evaluate(state,order,side)==_legacy_move(state,order,side))
                    parity+=1
            for bad in [[Vector2i(-1,-1)],[cells[0],cells[0]],[Vector2i(3,3)],[Vector2i(9,7)],["4,3"],[cells[0],cells[1],cells[2],Vector2i(1,3)]]:
                quote={"stale":true}
                assert(not Threat.preview_with_routes(state,"A",side,false,bad,quote)["valid"] and quote.is_empty())
                assert(Compare.compare(state,"A",bad,side)==_legacy_destination(state,"A",bad,side))
                denied+=1
            var old_time:Array[float]=[]
            var new_time:Array[float]=[]
            for repeat in range(2):
                var before:int=0
                var after:int=0
                var prior:Array=[]
                var current:Array=[]
                for arm in ([0,1,1,0] if repeat==0 else [1,0,0,1]):
                    var started:int=Time.get_ticks_usec()
                    var result:Array=[]
                    for cell in cells:
                        var order: Dictionary={"kind":"move","unit_id":"A","cell":cell}
                        result.append(_legacy_move(state,order,side) if arm==0 else MoveRisk.evaluate(state,order,side))
                    result.append(_legacy_destination(state,"A",cells,side) if arm==0 else Compare.compare(state,"A",cells,side))
                    if arm==0:
                        before+=Time.get_ticks_usec()-started
                        prior=result
                    else:
                        after+=Time.get_ticks_usec()-started
                        current=result
                assert(prior==current)
                old_time.append(before/2.0)
                new_time.append(after/2.0)
                pairs+=1
            print("SHARED_RISK_AB "+JSON.stringify({"side":side,"fog":fog,"old_us":old_time,"new_us":new_time}))
            assert(state==frozen)
    assert(parity==52 and denied==24 and pairs==8)
    print("PASS shared tactical route quotes: 52 exact comparison projections, 24 invalid quotes cleared, 8 paired samples, immutable states")

# Real quotes from both factions/fog and both native layouts. Inconsistent
# deltas, origin and fog metadata must never leave an actionable row.
func _check_quote_arithmetic() -> void:
    var host:=Control.new()
    root.add_child(host)
    var denied:int=0
    var recovered:int=0
    for compact in [false,true]:
        var panel:Control=ComparisonPanel.new()
        panel.compact=compact
        host.add_child(panel)
        var requests:Array=[]
        panel.destination_chosen.connect(func(cell:Vector2i): requests.append(cell))
        for side in [0,1]:
            for fog in [false,true]:
                var own:Dictionary=Roles.make_unit("A",side,Vector2i(3,3),"line")
                var foe:Dictionary=Roles.make_unit("X",1-side,Vector2i(5,3),"tank")
                foe["move_points"]=0
                var state:Dictionary=Session.start([own,foe],_terrain(),side,fog,false,false,false)
                var frozen:Dictionary=state.duplicate(true)
                var exact:Dictionary=Compare.compare(state,"A",[Vector2i(4,3),Vector2i(3,2)],side)
                assert(exact["valid"])
                for mode in range(11):
                    var bad:Dictionary=exact.duplicate(true)
                    match mode:
                        0: bad["unit_id"]=7
                        1: bad["unit_id"]=""
                        2: bad["source"]="3,3"
                        3: bad["source"]=Vector2i(-1,0)
                        4: bad["fog"]={}
                        5: bad["current_threats"]=-1
                        6: bad["current_cover"]="0"
                        7: bad["rows"][0]["pos"]=bad["source"]
                        8: bad["rows"][0]["threat_delta"]+=1
                        9: bad["rows"][1]["cover_delta"]-=1
                        10: bad["current_cover"]+=1
                    var bad_frozen:Dictionary=bad.duplicate(true)
                    var previous:int=requests.size()
                    panel.bind_comparison(bad,true)
                    assert(panel._cells.is_empty() and panel.title_label.text.ends_with("0/3"))
                    for slot in range(3):
                        assert(panel.choose_buttons[slot].disabled and not panel.line_rows[slot].visible and panel.line_labels[slot].text.is_empty())
                        panel.choose_buttons[slot].pressed.emit()
                        denied+=1
                    assert(requests.size()==previous and bad==bad_frozen)
                    panel.bind_comparison(exact,true)
                    assert(panel._cells.size()==2 and not panel.choose_buttons[0].disabled)
                    panel.choose_buttons[0].pressed.emit()
                    assert(requests.size()==previous+1 and requests.back()==exact["rows"][0]["pos"])
                    recovered+=1
                panel.bind_comparison(exact,false)
                assert(not panel.visible and panel.title_label.text.is_empty() and panel.note_label.text.is_empty() and panel.tooltip_text.is_empty())
                assert(state==frozen)
    assert(denied==264 and recovered==88)
    host.queue_free()
    print("PASS destination quote arithmetic: 88 malformed quotes, 264 stale callbacks denied, 88 legal recoveries, both layouts and viewers")
