extends SceneTree

const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const CompareData = preload("res://scripts/ui/UnitComparisonData.gd")
const CompareView = preload("res://scripts/ui/UnitComparisonView.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _check_comparison_authority()
    var scene: PackedScene = load("res://scenes/Main.tscn")
    assert(scene != null)
    var main: Control = scene.instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    var original: Dictionary = main.board.state.duplicate(true)
    var menu: Control = main.command_menu
    menu.open_for(main.board,"Ejercito")
    assert(menu.tabs.current_tab == 1)
    assert(menu.army_columns != null and menu.army_columns.get_child_count() == 2)
    assert(not menu.army_columns.vertical)
    assert(menu.army_list_scroll != null)
    assert(menu.army_list_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED)
    assert(menu.army_list_body != null and menu.army_details_body != null)

    var friendly: Array[Dictionary] = []
    for unit in main.board.state.get("units",[]):
        if unit is Dictionary and int(unit.get("faction",-1)) == 0 and int(unit.get("hp",0)) > 0:
            friendly.append(unit)
    assert(friendly.size() > 0)
    assert(menu.army_list_body.get_child_count() == friendly.size() + 1) # Empty-filter notice
    var initial_id: String = menu.army_selected_id
    assert(not initial_id.is_empty())
    assert(menu.army_details_body.find_child("EstadisticasUnidades",true,false) != null)
    menu._select_army_unit("ENEMY_DO_NOT_SHOW")
    assert(menu.army_selected_id == initial_id)
    assert(main.board.state == original)
    assert(menu.army_list_body.get_child(0).get_child(0).get_child_count() == 3)

    _check_army_navigation_gates(main,menu)
    _check_public_roster(main,menu)

    # More than thirty owned units must remain accessible in a scroll list;
    # the old implementation silently hid the remaining units.
    var many: Dictionary = original.duplicate(true)
    var seed: Dictionary = friendly[0]
    for i in range(35):
        var clone: Dictionary = seed.duplicate(true)
        clone["id"] = "CATALOG%d" % i
        many["units"].append(clone)
    main.board.state = many
    menu.open_for(main.board,"Ejercito")
    var expected: int = 0
    for unit in many.get("units",[]):
        if unit is Dictionary and int(unit.get("faction",-1)) == 0 and int(unit.get("hp",0)) > 0:
            expected += 1
    assert(menu.army_list_body.get_child_count() == expected + 1) # Empty-filter notice
    assert(expected > 30)
    assert(main.board.state == many)
    await _check_live_scroll(main,menu)
    main.board.state = original

    # Use the actual factory location and the authoritative economy engine.
    main.board.new_game(0,false,false,false,true,true,true)
    main.board.selected_factory_pos = Vector2i(0,3)
    var before_production: Dictionary = main.board.state.duplicate(true)
    menu.open_for(main.board,"Produccion")
    assert(menu.tabs.current_tab == 2)
    assert(menu.production_columns != null and menu.production_columns.get_child_count() == 2)
    assert(not menu.production_columns.vertical)
    assert(menu.production_list_body != null and menu.production_list_scroll != null)
    assert(menu.comparison_preview != null)
    assert(menu.production_site_picker != null)
    assert(menu.production_site_positions.size() >= 2)
    assert(menu.production_site_picker.item_count == menu.production_site_positions.size())
    assert(menu.production_header_crest.texture is AtlasTexture)
    assert(menu.production_filter_picker.item_count == 3)
    assert(menu.production_list_rows.size() == menu.production_purchase_buttons.size())
    assert(menu.production_candidates.size() == menu.production_purchase_buttons.size())
    assert(menu.production_funds_label.text.contains("CRÉDITOS"))
    assert(not menu.production_status_label.text.is_empty())
    assert(menu.production_confirm_dialog != null)
    var rows: VBoxContainer = menu.comparison_preview.find_child("TablaComparativa",true,false)
    assert(rows != null and rows.get_child_count() >= 8)
    await _check_comparator_retention(main,menu)
    await _check_comparator_projection(main,menu)
    for line in rows.get_children():
        assert(line is HBoxContainer)
        assert(line.get_child(0).custom_minimum_size.x >= 148)
    assert(not menu.production_purchase_buttons.is_empty())
    for role in menu.production_purchase_buttons:
        var candidate: Dictionary = CompareData.candidate(
            main.board.state,main.board.selected_factory_pos,str(role),0)
        assert(not candidate.is_empty())
        var buy: Button = menu.production_purchase_buttons[role]
        assert(buy.disabled == not bool(candidate["available"]))
        assert(buy.tooltip_text == str(candidate["reason"]))
        assert(candidate["price"] == Economy.cost(str(role)))
        assert(buy.custom_minimum_size.y >= 48)
    menu._filter_production(1)
    assert(menu.production_filter_index == 1)
    for role in menu.production_list_rows:
        assert(menu.production_list_rows[role].visible ==
            bool(menu.production_candidates[role].get("available",false)))
    menu._filter_production(2)
    for role in menu.production_list_rows:
        assert(menu.production_list_rows[role].visible ==
            not bool(menu.production_candidates[role].get("available",false)))
    menu._filter_production(0)
    for role in menu.production_list_rows:
        assert(menu.production_list_rows[role].visible)
    menu.reflow_for_size(Vector2(915,412))
    assert(menu.production_site_picker.custom_minimum_size.y >= 44)
    assert(menu.production_filter_picker.custom_minimum_size.y >= 44)
    assert(menu.production_compare_scroll.custom_minimum_size.y <= 210)
    menu.reflow_for_size(Vector2(780,360))
    assert(menu.production_list_scroll.custom_minimum_size.y <= 180)
    menu.reflow_for_size(Vector2(1600,900))
    assert(not menu.command_compact)

    var roles: Array = menu.production_purchase_buttons.keys()
    menu._select_production_role(str(roles[0]))
    assert(menu.selected_catalog_role == str(roles[0]))
    if roles.size() > 1:
        menu._compare_production_role(str(roles[1]))
        assert(menu.comparison_catalog_role == str(roles[1]))
    assert(main.board.state == before_production)
    # Browsing a different owned factory can only update the UI selection,
    # never spend money or produce units.
    var old_pos: Vector2i = main.board.selected_factory_pos
    var other_index: int = 1 if menu.production_site_positions[0] == old_pos else 0
    var other_pos: Vector2i = menu.production_site_positions[other_index]
    menu._change_production_site(other_index)
    assert(main.board.selected_factory_pos == other_pos)
    assert(main.board.state == before_production)
    main.board.selected_factory_pos = old_pos
    menu.open_for(main.board,"Produccion")
    assert(main.board.selected_factory_pos == old_pos)
    # Tapping PRODUCIR opens a modal, and does not instantly purchase.
    var has_ready := false
    for role in menu.production_candidates:
        if bool(menu.production_candidates[role].get("available",false)):
            menu._request_production(str(role))
            assert(menu.production_confirm_dialog.visible)
            assert(menu.pending_production_role == str(role))
            assert(main.board.state == before_production)
            has_ready = true
            menu.production_confirm_dialog.hide()
            break
    if not has_ready:
        assert(menu.production_available_count == 0)
    assert(main.board.state == before_production)

    # Low funds must disable all unaffordable purchases. Never emit a
    # purchase signal or create a unit during this UI-only check.
    var poor: Dictionary = before_production.duplicate(true)
    poor["economy"]["credits"][0] = 0
    main.board.state = poor
    menu.open_for(main.board,"Produccion")
    for role in menu.production_purchase_buttons:
        assert(menu.production_purchase_buttons[role].disabled)
    assert(main.board.state == poor)
    assert(menu.production_available_count==0 and menu.production_funds_label.text.contains("SIN MODELOS DISPONIBLES"))
    # The installation headline must reflect the same authoritative count
    # as the catalog. Exercise truly available and temporarily locked cases.
    var board:Control=main.board
    board.state=before_production.duplicate(true)
    board.selected_factory_pos=old_pos
    menu.open_for(board,"Produccion")
    assert(menu.production_available_count>0 and menu.production_funds_label.text.contains("LISTA PARA PRODUCIR"))
    var legal_state:Dictionary=board.state.duplicate(true)
    var checked:=0
    for mode in ["campaign","ai","pending","terminal","used"]:
        board.state=legal_state.duplicate(true)
        board.selected_factory_pos=old_pos
        board.campaign_locked=mode=="campaign"
        board._ai_running=mode=="ai"
        board.pending_order={"kind":"unknown"} if mode=="pending" else {}
        if mode=="terminal":
            board.state["winner"]=0
        elif mode=="used":
            for site in board.state["economy"]["sites"]:
                if site["pos"]==old_pos:
                    site["produced_turn"]=board.state["economy"]["turn"]
        var expected_status:String={"campaign":"PASO DE CAMPAÑA PENDIENTE","ai":"TURNO RIVAL","pending":"ORDEN PENDIENTE","terminal":"BATALLA FINALIZADA","used":"YA PRODUJO ESTE TURNO"}[mode]
        var snapshot:Dictionary=board.state.duplicate(true)
        menu.refresh()
        assert(menu.production_available_count==0 and menu.production_funds_label.text.contains(expected_status))
        assert(not menu.production_funds_label.text.contains("LISTA PARA PRODUCIR"))
        for role in menu.production_purchase_buttons:
            assert(menu.production_purchase_buttons[role].disabled)
        assert(board.state==snapshot)
        checked+=1
    board.campaign_locked=false
    board._ai_running=false
    board.pending_order={}
    board.state=legal_state
    menu.refresh()
    assert(checked==5 and menu.production_available_count>0 and menu.production_funds_label.text.contains("LISTA PARA PRODUCIR"))
    print("PASS production availability headline: six blocked states and legal recovery match the catalog")
    # Leave the actual center open and advance its live context via Main.
    # A stable frame must reuse its rows; an equal state replacement must
    # retire the quote even when the content hash remains identical.
    menu._filter_production(1)
    menu._set_army_filter(1)
    menu._toggle_more_commands()
    var row_id:int=menu.production_purchase_buttons["line"].get_instance_id()
    main._process(0.0)
    assert(menu.production_purchase_buttons["line"].get_instance_id()==row_id)
    # Explicit refresh sees B while Main has cached A; restoring A before
    # the next frame must still refresh the catalog, despite equal keys.
    var main_key:int=main._battle_summary_key()
    var funds:int=board.state["economy"]["credits"][0]
    board.state["economy"]["credits"][0]=0
    menu.refresh()
    assert(menu.production_available_count==0)
    board.state["economy"]["credits"][0]=funds
    assert(main._battle_summary_key()==main_key)
    main._process(0.0)
    assert(menu.production_available_count>0 and not menu.production_purchase_buttons["line"].disabled)
    menu._filter_production(1)
    menu._set_army_filter(1)
    if not menu._show_extra_commands:
        menu._toggle_more_commands()
    row_id=menu.production_purchase_buttons["line"].get_instance_id()
    menu._request_production("line")
    assert(menu.production_confirm_dialog.visible)
    var equal_ref:Dictionary=board.state
    board.state=equal_ref.duplicate(true)
    assert(board.state==equal_ref and not is_same(board.state,equal_ref))
    main._process(0.0)
    assert(menu._production_quote.is_empty() and not menu.production_confirm_dialog.visible)
    assert(menu.production_purchase_buttons["line"].get_instance_id()!=row_id)
    assert(menu.tabs.current_tab==2 and menu.production_filter_index==1 and menu.army_filter_index==1 and menu._show_extra_commands)
    board._ai_running=true
    main._process(0.0)
    assert(menu.production_available_count==0 and menu.production_funds_label.text.contains("TURNO RIVAL"))
    assert(menu.production_purchase_buttons["line"].disabled and menu.production_filter_index==1)
    row_id=menu.production_purchase_buttons["line"].get_instance_id()
    main._process(0.0)
    assert(menu.production_purchase_buttons["line"].get_instance_id()==row_id)
    board._ai_running=false
    board.state["economy"]["credits"][0]=0
    main._process(0.0)
    assert(menu.production_available_count==0 and menu.production_funds_label.text.contains("SIN MODELOS DISPONIBLES"))
    board.state=legal_state.duplicate(true)
    board.selected_factory_pos=Vector2i(-1,-1)
    main._process(0.0)
    assert(board.selected_factory_pos==Vector2i(-1,-1) and menu.production_purchase_buttons.is_empty())
    assert(menu.production_site_picker.selected==-1 and menu.tabs.current_tab==2)
    menu._change_production_site(menu.production_site_positions.find(old_pos))
    assert(board.selected_factory_pos==old_pos and menu.production_available_count>0)
    assert(board.state==legal_state)
    print("PASS live command center: stable rows, equal-state replacement, AI/funds refresh and no passive factory selection")
    print("PASS command center cache recovery: explicit temporary mutation cannot hide a restored Main key")

    # Screen selection is read-only, and the original match was never saved
    # or changed by the previews.
    main.board.state = original
    assert(main.board.state == original)
    main.queue_free()
    print("PASS army and production: 2-column 35+ roster, real unit stats, legal purchase gating, actual costs and no combat mutations")
    quit(0)

# Use a genuinely legal many-unit battle and the actual scrollbar range.
# Two live refreshes in one frame must preserve reading position; hiding
# and reopening before deferred layout must retire the old restoration.
func _check_public_roster(main: Control, menu: Control) -> void:
    var board: Control = main.board
    var original: Dictionary = board.state.duplicate(true)
    var original_ai: bool = board.ai_enabled
    var cases: int = 0
    var flag_cases: int = 0
    for side in [0,1]:
        var base: Dictionary = Session.start([
            Roles.make_unit("A",side,Vector2i(1,1),"line"),
            Roles.make_unit("B",side,Vector2i(1,2),"line"),
            Roles.make_unit("X",1-side,Vector2i(8,5),"line")
        ],Scenarios.terrain(0),side,false)
        var frozen: Dictionary = base.duplicate(true)
        assert(menu._owned_army(base,side).size() == 2)
        for field in ["id","hp","faction","pos"]:
            var values: Array = {"id":[null,"",3,false,{},[]],
                "hp":[null,"10",10.0,true,0,{}],
                "faction":[null,str(side),float(side),bool(side),-1,{}],
                "pos":[null,"1,1",Vector2(1,1),Vector2i(-1,1),Vector2i(99,1),{}]}[field]
            for value in values:
                var state: Dictionary = base.duplicate(true)
                state["units"][0][field] = value
                var before: Dictionary = state.duplicate(true)
                assert(menu._owned_army(state,side) == [state["units"][1]])
                assert(state == before)
                cases += 1
        var ambiguous: Dictionary = base.duplicate(true)
        ambiguous["units"][2]["id"] = "A"
        assert(menu._owned_army(ambiguous,side) == [ambiguous["units"][1]])
        cases += 1
        # Actual row/detail controls: all invalid flags retain HP/attention
        # but cannot enter the "sin actuar" roster filter.
        for field in ["moved","acted"]:
            for value in [null,"false",0,0.0,{},[]]:
                var state: Dictionary = base.duplicate(true)
                state["units"][0][field] = value
                state["units"][0]["hp"] = 2
                var before: Dictionary = state.duplicate(true)
                board.state = state
                board.ai_enabled = false
                menu.open_for(board,"Ejercito")
                menu._select_army_unit("A")
                assert(menu.army_selected_id == "A" and menu.army_stats_grid != null)
                var has_unavailable: bool = false
                for label in menu.army_details_body.find_children("*","Label",true,false):
                    if label.text == "ACCIONES NO DISPONIBLES":
                        has_unavailable = true
                assert(has_unavailable and menu.army_filter_picker.get_item_text(1) == "SIN ACTUAR · 1")
                menu._set_army_filter(1)
                assert(not menu.army_row_nodes["A"].visible and menu.army_row_nodes["B"].visible)
                menu._set_army_filter(2)
                assert(menu.army_row_nodes["A"].visible and not menu.army_row_nodes["B"].visible)
                assert(board.state == before)
                flag_cases += 1
        board.state = ambiguous
        menu.open_for(board,"Ejercito")
        assert(menu.army_row_nodes.keys() == ["B"] and menu.army_selected_id == "B")
        menu._select_army_unit("A")
        assert(menu.army_selected_id == "B")
        board.state = base
        menu.open_for(board,"Ejercito")
        assert(menu.army_row_nodes.size() == 2 and menu.army_filter_picker.get_item_text(1) == "SIN ACTUAR · 2")
        assert(base == frozen)
    assert(cases == 50 and flag_cases == 24)
    board.cancel_selection()
    board.state = original
    board.ai_enabled = original_ai
    menu.open_for(board,"Ejercito")
    print("PASS command public roster: 50 malformed or ambiguous records, 24 native flag cases, both viewers and exact recovery")

func _check_live_scroll(main:Control,menu:Control)->void:
    var board:Control=main.board
    var terrain:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var units:Array=[]
    for i in range(35):
        units.append(Roles.make_unit("SCROLL%d" % i,0,Vector2i(i%10,int(i/10.0)),"line"))
    units.append(Roles.make_unit("RIVAL",1,Vector2i(9,7),"line"))
    board.cancel_selection()
    board.state=Session.start(units,terrain)
    board.ai_enabled=false
    menu.open_for(board,"Ejercito")
    await process_frame
    await process_frame
    var bar:VScrollBar=menu.army_list_scroll.get_v_scroll_bar()
    var offset:int=mini(180,int(bar.max_value-bar.page))
    assert(offset>0)
    menu.army_list_scroll.scroll_vertical=offset
    assert(menu.army_list_scroll.scroll_vertical==offset)
    var first:ScrollContainer=menu.army_list_scroll
    board.state["units"][0]["hp"]-=1
    main._process(0.0)
    assert(menu.army_list_scroll!=first and not menu._pending_scroll_restore.is_empty())
    board.state["units"][1]["hp"]-=1
    main._process(0.0)
    assert(menu._pending_scroll_restore["offsets"]["list"]==offset)
    var snapshot:Dictionary=board.state.duplicate(true)
    await process_frame
    await process_frame
    await process_frame
    assert(menu.army_list_scroll.scroll_vertical==offset)
    assert(menu._pending_scroll_restore.is_empty() and menu.tabs.current_tab==1 and board.state==snapshot)
    board.state["units"][2]["hp"]-=1
    main._process(0.0)
    assert(not menu._pending_scroll_restore.is_empty())
    menu.hide()
    menu.open_for(board,"Ejercito")
    await process_frame
    await process_frame
    await process_frame
    assert(menu._pending_scroll_restore.is_empty() and menu.army_list_scroll.scroll_vertical==0)
    menu.hide()
    print("PASS command live scroll: legal 35-unit roster, repeated refresh restores offset and reopening retires stale restore")


# The catalog may inspect a non-playable snapshot but cannot manufacture
# a legal quote or disclose funds on the basis of a coerced owner value.
func _check_comparison_authority() -> void:
    var phases: int = 0
    var rejected: int = 0
    var recovered: int = 0
    for side in [0,1]:
        var own := Vector2i(0 if side==0 else 9,3)
        var rival := Vector2i(9 if side==0 else 0,3)
        for fog in [false,true]:
            var base: Dictionary = Session.start([
                Roles.make_unit("A",side,own+Vector2i(1 if side==0 else -1,0),"line"),
                Roles.make_unit("X",1-side,rival+Vector2i(-1 if side==0 else 1,0),"line")
            ],Scenarios.terrain(0),side,fog,false,true)
            var reference: Dictionary=base.duplicate(true)
            var legal: Dictionary=CompareData.candidate(base,own,"line",side)
            assert(not legal.is_empty() and legal["available"] and Economy.can_purchase(base,own,"line"))
            assert(CompareData.candidate(base,rival,"line",side).is_empty())
            for mode in range(11):
                var state: Dictionary=base.duplicate(true)
                var reason: String="Estado de turno no válido"
                match mode:
                    0: state["winner"]="-1"
                    1: state["winner"]=false
                    2: state["winner"]=2
                    3: state.erase("winner")
                    4: state["faction"]=str(side)
                    5: state["faction"]=false
                    6: state["faction"]=-1
                    7: state.erase("faction")
                    8:
                        state["winner"]=side
                        reason="La batalla terminó"
                    9:
                        state["faction"]=1-side
                        reason="No es tu turno"
                    10:
                        Economy.site_at(state["economy"],own)["produced_turn"]="0"
                        reason="Estado de producción no válido"
                var frozen: Dictionary=state.duplicate(true)
                var quote: Dictionary=CompareData.candidate(state,own,"line",side)
                assert(not quote.is_empty() and not quote["available"] and quote["reason"]==reason)
                assert(not Economy.can_purchase(state,own,"line"))
                assert(quote["funds"]==legal["funds"] and quote["price"]==legal["price"])
                assert(state==frozen)
                phases+=1
            for mode in range(8):
                var state: Dictionary=base.duplicate(true)
                match mode:
                    0: state["economy"]=null
                    1: state["economy"]["sites"]=false
                    2: state["economy"]["credits"]=null
                    3: state["economy"]["credits"]=[0]
                    4: state["economy"]["credits"][side]="500"
                    5: Economy.site_at(state["economy"],own)["owner"]=str(side)
                    6: Economy.site_at(state["economy"],own)["kind"]=false
                    7: state["economy"]["modern"]="false"
                var frozen: Dictionary=state.duplicate(true)
                assert(CompareData.candidate(state,own,"line",side).is_empty())
                assert(CompareData.compare(state,own,"line","scout",side).is_empty())
                assert(state==frozen)
                rejected+=1
            assert(CompareData.candidate(base,own,"line",side)==legal and base==reference)
            recovered+=1
    assert(phases==44 and rejected==32 and recovered==4)
    print("PASS production comparison authority: 44 denied phase quotes, 32 malformed projections rejected, 4 legal recoveries, no mutation")

# Actual native row and detail buttons agree with navigation authority.
# Force an old button before refresh, then force the disabled replacements.
func _map_buttons(menu: Control) -> Array[Button]:
    var buttons: Array[Button] = []
    for body in [menu.army_list_body,menu.army_details_body]:
        for child in body.find_children("*","Button",true,false):
            if child.text in ["Mapa","LOCALIZAR EN EL MAPA"]:
                buttons.append(child)
    return buttons

func _check_army_navigation_gates(main: Control, menu: Control) -> void:
    var board: Control = main.board
    var original: Dictionary = board.state.duplicate(true)
    var original_ai: bool = board.ai_enabled
    var observed: Array[String] = []
    var receive := func(uid: String): observed.append(uid)
    menu.inspect_unit_requested.connect(receive)
    var denied: int = 0
    var recoveries: int = 0
    for mode in ["comparison","campaign","ai_running","pending","rival","terminal"]:
        board.state = original.duplicate(true)
        board.ai_enabled = true
        menu.open_for(board,"Ejercito")
        var prior: Array[Button] = _map_buttons(menu)
        assert(prior.size() >= 2 and prior.all(func(button): return not button.disabled))
        match mode:
            "comparison": board.compare_mode = true
            "campaign": board.campaign_locked = true
            "ai_running": board._ai_running = true
            "pending": board.pending_order = {"kind":"move","unit_id":"A"}
            "rival": board.state["faction"] = 1
            "terminal": board.state["winner"] = 0
        var frozen: Dictionary = board.state.duplicate(true)
        var selected: String = board.selected_id
        var inspected: Vector2i = board.inspected_cell
        var previous_count: int = observed.size()
        for button in prior:
            button.pressed.emit()
        assert(observed.size() == previous_count and menu.visible)
        assert(not menu._may_locate_unit())
        menu.sync_live(main._battle_summary_key())
        var blocked: Array[Button] = _map_buttons(menu)
        assert(blocked.size() == prior.size())
        for button in blocked:
            assert(button.disabled)
            button.pressed.emit()
        assert(observed.size() == previous_count and menu.visible)
        assert(board.selected_id == selected and board.inspected_cell == inspected and board.state == frozen)
        assert(menu.army_stats_grid != null)
        denied += 1
        board.compare_mode = false
        board.campaign_locked = false
        board._ai_running = false
        board.pending_order.clear()
        board.state = original.duplicate(true)
        menu.sync_live(main._battle_summary_key())
        var restored: Array[Button] = _map_buttons(menu)
        assert(restored.size() == prior.size() and restored.all(func(button): return not button.disabled))
        restored.back().pressed.emit()
        assert(observed.size() == previous_count+1 and not menu.visible)
        assert(board.selected_id == observed.back() and board.state == original)
        recoveries += 1
    menu.inspect_unit_requested.disconnect(receive)
    board.cancel_selection()
    board.ai_enabled = original_ai
    board.state = original.duplicate(true)
    menu.open_for(board,"Ejercito")
    assert(denied == 6 and recoveries == 6)
    print("PASS command army navigation: six locked native catalogs, stale and disabled signals denied, six legal recoveries")

# Prove native table/row identity, not just an unchanged dictionary or text.
# The real production catalog drives the fixture, including role and price.
func _check_comparator_retention(main: Control,menu: Control) -> void:
    var state: Dictionary=main.board.state
    var original: Dictionary=state.duplicate(true)
    var result: Dictionary=CompareData.compare(state,main.board.selected_factory_pos,menu.selected_catalog_role,menu.comparison_catalog_role,0)
    assert(not result.is_empty())
    var tint:=Color("#2375F3")
    var standalone: Control=CompareView.new()
    root.add_child(standalone)
    standalone.show_comparison(result,tint)
    var table: Node=standalone.find_child("TablaComparativa",true,false)
    assert(table!=null and standalone.visible)
    var rows: Array=table.get_children()
    var direct: Array=standalone._content.get_children()
    var frozen: Dictionary=result.duplicate(true)
    var count: int=0
    var live_table: Node=menu.comparison_preview.find_child("TablaComparativa",true,false)
    assert(live_table!=null)
    for index in range(40):
        standalone.show_comparison(result.duplicate(true),tint)
        menu._update_comparison_preview()
        assert(standalone.find_child("TablaComparativa",true,false)==table and table.get_children()==rows)
        assert(standalone._content.get_children()==direct)
        assert(menu.comparison_preview.find_child("TablaComparativa",true,false)==live_table)
        count+=1
    # Mutating the input after the previous bind must invalidate the cache.
    result["left"]["reason"]="Prueba de estado actualizado"
    standalone.show_comparison(result,tint)
    var changed: Node=standalone.find_child("TablaComparativa",true,false)
    assert(changed!=null and changed!=table)
    var found: bool=false
    for node in standalone._content.get_children():
        if node is Label and node.text.contains("Prueba de estado actualizado"):
            found=true
    assert(found)
    var other_tint:=Color("#C43B41")
    standalone.show_comparison(result,other_tint)
    var recolored: Node=standalone.find_child("TablaComparativa",true,false)
    assert(recolored!=null and recolored!=changed)
    standalone.show_comparison({},other_tint)
    assert(not standalone.visible and standalone._content.get_child_count()==0)
    standalone.show_comparison(frozen,tint)
    assert(standalone.visible and standalone.find_child("TablaComparativa",true,false)!=recolored)
    await process_frame
    assert(not is_instance_valid(table) and not is_instance_valid(changed) and not is_instance_valid(recolored))
    assert(state==original and result["left"]["reason"]=="Prueba de estado actualizado")
    assert(count==40)
    standalone.queue_free()
    print("PASS retained production comparator: 40 stable native tables and rows, 2 changed projections rebuilt, clear/recover and retired nodes freed")

# Native comparison cards must be all-or-nothing, and invalid rows must
# release the old projection instead of showing stale or contradictory data.
func _check_comparator_projection(main:Control,menu:Control) -> void:
    var state:Dictionary=main.board.state
    var frozen:Dictionary=state.duplicate(true)
    var role:String=menu.selected_catalog_role
    var exact:Dictionary=CompareData.compare(state,main.board.selected_factory_pos,role,role,0)
    var single:Dictionary=CompareData.compare(state,main.board.selected_factory_pos,role,"",0)
    assert(not exact.is_empty() and not exact["right"].is_empty() and not single.is_empty())
    var view:Control=CompareView.new()
    root.add_child(view)
    var denied:int=0
    var recovered:int=0
    var retired:Array=[]
    for quote in [exact,single]:
        var original:Dictionary=quote.duplicate(true)
        for mode in range(14):
            view.show_comparison(quote)
            var table:Node=view.find_child("TablaComparativa",true,false)
            assert(view.visible and table!=null and table.get_child_count()==9)
            retired.append(table)
            var bad:Dictionary=quote.duplicate(true)
            match mode:
                0: bad["left"]["role"]=false
                1: bad["left"]["domain"]="fake"
                2: bad["left"]["price"]="3"
                3: bad["left"]["available"]=1
                4: bad["left"]["reason"]=[]
                5: bad["left"]["ammo_capacity"]=-1
                6: bad["left"]["range_min"]=0
                7: bad["rows"][0]["metric"]="FALSO"
                8: bad["rows"][0]["left"]+=1
                9: bad["rows"][0]["right"]+=1
                10: bad["rows"][0]["difference"]+=1
                11: bad["rows"].pop_back()
                12: bad["rows"][0]={}
                13: bad["right"]=null
            var before:Dictionary=bad.duplicate(true)
            view.show_comparison(bad)
            assert(not view.visible and view._content.get_child_count()==0 and view._rendered_projection.is_empty())
            assert(bad==before)
            denied+=1
            view.show_comparison(quote)
            var fresh:Node=view.find_child("TablaComparativa",true,false)
            assert(view.visible and fresh!=null and fresh!=table and fresh.get_child_count()==9)
            recovered+=1
        assert(quote==original)
    await process_frame
    for node in retired:
        assert(not is_instance_valid(node))
    assert(state==frozen and denied==28 and recovered==28)
    view.queue_free()
    print("PASS production comparator projection: 28 contradictory cards cleared, 28 native recoveries, one/two columns, retired nodes freed")
