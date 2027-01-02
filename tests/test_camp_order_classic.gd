extends SceneTree

const Storage = preload("res://tests/helpers/ExternalQaProfile.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Scenarios=preload("res://scripts/core/Scenarios.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Report=preload("res://scripts/ui/BattleReport.gd")
const TurnReadout=preload("res://scripts/ui/BattleTurnReadout.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const CombatPreview=preload("res://scripts/ui/CombatPreviewData.gd")

func _initialize()->void:
    call_deferred("_run")

func _tap(board:Control,cell:Vector2i)->void:
    board._tap(board._board_origin()+(Vector2(cell)+Vector2(0.5,0.5))*board._cell_size())

# A prepared order is not a permission token. Revalidate the real state
# when confirmation is pressed, even if the selected cell did not change.
func _check_stale_orders(board:Control,build_state:Dictionary,attack_state:Dictionary)->void:
    var committed:Array=[]
    var listener:Callable=func(event:Dictionary): committed.append(event)
    board.tactical_action_committed.connect(listener)
    for reason in ["credits","acted","turn"]:
        board.state=build_state.duplicate(true)
        board.selected_id="eng"
        assert(board.prepare_camp_order(Vector2i(3,2)))
        match reason:
            "credits":
                board.state["economy"]["credits"][0]=79
            "acted":
                board.state["units"][0]["acted"]=true
            "turn":
                board.state=Session.end_turn(board.state)["state"]
        var snapshot:Dictionary=board.state.duplicate(true)
        assert(not board.confirm_pending_order())
        assert(board.pending_order.is_empty() and board.state==snapshot)
        assert(committed.is_empty())
    for reason in ["removed","replaced","friendly","ammo","acted","selection"]:
        board.state=attack_state.duplicate(true)
        board.selected_id="guard"
        assert(board.prepare_camp_order(Vector2i(4,2)))
        match reason:
            "removed":
                board.state["camps"].remove_at(0)
            "replaced":
                var camp:Dictionary=board.state["camps"][0]
                camp["kind"]="medico"
                camp["hp"]=5
                camp["max_hp"]=5
            "friendly":
                board.state["camps"][0]["owner"]=0
            "ammo":
                board.state["units"][1]["ammo"]=0
            "acted":
                board.state["units"][1]["acted"]=true
            "selection":
                board.selected_id="eng"
        var snapshot:Dictionary=board.state.duplicate(true)
        assert(not board.confirm_pending_order())
        assert(board.pending_order.is_empty() and board.state==snapshot)
        assert(committed.is_empty())
    board.state=attack_state.duplicate(true)
    board.selected_id="guard"
    assert(board.prepare_camp_order(Vector2i(4,2)))
    assert(board.confirm_pending_order())
    assert(committed.size()==1 and committed[0]["kind"]=="attack_camp")
    assert(board.pending_order.is_empty())
    assert(board.state["units"][2]["hp"]==attack_state["units"][2]["hp"])
    assert(board.state["camps"][0]["hp"]<attack_state["camps"][0]["hp"])
    assert(Codec.decode(Codec.encode(board.state))==board.state)
    board.tactical_action_committed.disconnect(listener)
    print("PASS camp stale orders: nine changed previews rejected, no events or spending, valid retry")

# Run a real AI structure attack through the board's paced action path.
# The exact same engine result may be visible or hidden to Blue; only
# actual sight determines the presentation pause and the public report.
func _check_ai_structure_privacy(board:Control,rules:Dictionary)->void:
    var map:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var cell:=Vector2i(7,5)
    var event_log:Array=[]
    var listener:Callable=func(event:Dictionary): event_log.append(event)
    board.tactical_action_committed.connect(listener)
    board.ai_enabled=true
    for mode in ["hidden","visible","no_fog"]:
        var fog:bool=mode!="no_fog"
        var observer:=Vector2i(1,1) if mode=="hidden" else Vector2i(7,3)
        var state:Dictionary=Session.start([
            Roles.make_unit("observer",0,observer,"line"),
            Roles.make_unit("raider",1,Vector2i(8,5),"line")
        ],map,1,fog,false,true)
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        # The raider already moved this turn. Do not let an unrelated
        # pursuit or finishing setup outrank the structural attack.
        state["units"][1]["moved"]=true
        state["camps"]=[{"kind":"defensivo","owner":0,"pos":cell,"hp":5,"max_hp":7,"vision":0}]
        if fog:
            state=Visibility.update_exploration(state)
        assert(Visibility.visible_cells(state,0).has(cell)==(mode!="hidden"))
        var snapshot:Dictionary=state.duplicate(true)
        var expected:Dictionary=Session.attack_camp(state,"raider",cell)
        assert(expected["valid"] and expected["destroyed"])
        board.state=state
        event_log.clear()
        assert(board._begin_ai_turn())
        assert(board._advance_ai_action())
        assert(board._ai_last_action_observable==(mode!="hidden"))
        assert(board._ai_counts["attack_camp"]==1 and board._ai_counts["attack"]==0, "mode=%s counts=%s" % [mode,board._ai_counts])
        assert(board.state==expected["state"] and state==snapshot)
        assert(event_log.size()==1 and event_log[0]["kind"]=="attack_camp")
        assert(board.state["units"][0]==state["units"][0])
        # A no-fog observer can receive the exact public action count.
        # In fog, even a visible action must not disclose total enemy orders.
        board._complete_ai_turn()
        assert(not board._ai_running and board.state["faction"]==0)
        if fog:
            assert(board.last_enemy_turn_report=="Turno enemigo finalizado. Inteligencia limitada por niebla.")
        else:
            assert(board.last_enemy_turn_report.contains("Campamentos: 0 construidos, 1 atacados."))
        assert(board.state==Session.end_turn(expected["state"])["state"])
        assert(Codec.decode(Codec.encode(board.state))==board.state)
    board.tactical_action_committed.disconnect(listener)
    board.ai_enabled=false
    print("PASS camp AI presentation: actual hidden/visible attacks, pacing, private report and state parity")

func _run()->void:
    if not Storage.begin(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg"]):
        push_error("camp_order_classic QA requires a pre-start isolated profile; use tools/run_isolated_godot_qa.py")
        quit(1)
        return
    var main:Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main._continue_from_home()
    main._set_compact_hud(true)
    var board:Control=main.board
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    board.set_isometric(false)
    var state:Dictionary=Session.start([
        Roles.make_unit("eng",0,Vector2i(3,2),"engineer"),
        Roles.make_unit("guard",0,Vector2i(4,3),"line"),
        Roles.make_unit("enemy",1,Vector2i(4,2),"engineer"),
        Roles.make_unit("other",1,Vector2i(8,6),"tank")
    ],Scenarios.terrain(0),0,false,false,true,true)
    board.state=state
    await process_frame
    _tap(board,Vector2i(3,2))
    main._process(0.0)
    var hud:Control=main.immersive_battle_hud
    assert(board.selected_id=="eng" and not hud.camp_action_button.visible)
    assert(not main.sidebar_camp_button.visible)
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    board.state=Session.configure_camps(state,rules)["state"]
    board.state["camps"]=[{"kind":"defensivo","owner":1,"pos":Vector2i(4,2),"hp":7,"max_hp":7,"vision":0}]
    main._process(0.0)
    assert(hud.camp_action_button.visible and main.sidebar_camp_button.visible)
    var before:Dictionary=board.state.duplicate(true)
    hud.camp_action_button.pressed.emit()
    assert(board.pending_order["kind"]=="deploy_camp")
    assert(hud.camp_confirm_button.visible and not hud.camp_action_button.visible)
    assert(Report.pending_preview(board.state,board.pending_order).contains("80 créditos"))
    assert(TurnReadout.snapshot(board.state,board.selected_id,board.pending_order,false)["detail"].contains("CONSTRUCCIÓN"))
    var staged:Dictionary=board.pending_order.duplicate(true)
    _tap(board,Vector2i(3,2))
    _tap(board,Vector2i(4,2))
    assert(board.pending_order==staged and board.state==before)
    hud.order_cancel.pressed.emit()
    main._process(0.0)
    assert(board.pending_order.is_empty() and board.state==before)
    assert(hud.camp_action_button.visible)
    hud.camp_action_button.pressed.emit()
    hud.camp_confirm_button.pressed.emit()
    main._process(0.0)
    assert(board.pending_order.is_empty() and board.state["camps"].size()==2)
    assert(board.state["economy"]["credits"][0]==before["economy"]["credits"][0]-80)
    _tap(board,Vector2i(4,3))
    _tap(board,Vector2i(4,2))
    main._process(0.0)
    assert(board.pending_order["kind"]=="attack")
    assert(hud.camp_action_button.visible)
    var pre_hit:Dictionary=board.state.duplicate(true)
    hud.camp_action_button.pressed.emit()
    assert(board.pending_order["kind"]=="attack_camp")
    assert(Report.pending_preview(board.state,board.pending_order).contains("ATAQUE ESTRUCTURAL"))
    assert(TurnReadout.snapshot(board.state,board.selected_id,board.pending_order,false)["detail"].contains("ATAQUE ESTRUCTURAL"))
    _tap(board,Vector2i(4,2))
    assert(board.state==pre_hit and board.pending_order["kind"]=="attack_camp")
    hud.camp_confirm_button.pressed.emit()
    main._process(0.0)
    assert(board.state["units"][2]["hp"]==pre_hit["units"][2]["hp"])
    assert(board.state["camps"][0]["hp"]<pre_hit["camps"][0]["hp"])
    assert(board.pending_order.is_empty() and not hud.camp_confirm_button.visible)
    assert(Codec.decode(Codec.encode(board.state))==board.state)
    _check_stale_orders(board,before,pre_hit)
    _check_3d_camp_receipt(board,before,pre_hit)
    _check_ai_structure_privacy(board,rules)
    _check_layered_enemy_ui(main,board)
    _check_layered_enemy_3d_bridge(board)
    _check_3d_order_ui_authority(board)
    _check_3d_preview_ticket(board)
    _check_3d_camp_ticket(board,before,pre_hit)
    main.queue_free()
    await process_frame
    print("PASS camp classic orders: actual Main controls, explicit confirm, cancel, occupied target and save")
    if not Storage.finish():
        push_error("camp_order_classic QA profile changed during test")
        quit(1)
        return
    print("PASS camp_order_classic profile isolation: temporary player data preserved through native scene lifecycle")
    quit(0)


# Capture the actual synchronous board signal through the 3D bridge.
# Never rerun an action merely to recover a visual receipt.
func _check_3d_camp_receipt(board:Control,build_state:Dictionary,attack_state:Dictionary)->void:
    var events:Array[Dictionary]=[]
    var watcher:Callable=func(facts:Dictionary): events.append(facts.duplicate(true))
    board.tactical_action_committed.connect(watcher)
    var listeners:int=board.tactical_action_committed.get_connections().size()
    for mode in ["cancel","stale","build","attack","lethal","replaced"]:
        var building:bool=mode in ["cancel","stale","build","replaced"]
        board.state=(build_state if building else attack_state).duplicate(true)
        if mode=="lethal":
            board.state["camps"][0]["hp"]=1
        var uid:String="eng" if building else "guard"
        var cell:=Vector2i(3,2) if building else Vector2i(4,2)
        assert(Orders.select(board,uid))
        var intent:Dictionary=Hints.camp_intent(board.state,uid,cell)
        assert(not intent.is_empty())
        var quote:Dictionary=Orders.request_preview(board,intent)
        assert(quote.get("valid",false))
        var before:Dictionary=board.state.duplicate(true)
        var expected:Dictionary=Session.deploy_camp(before,uid,intent["target_id"]) if building else Session.attack_camp(before,uid,cell)
        assert(expected["valid"])
        events.clear()
        if mode=="cancel":
            Orders.cancel_preview(board,quote)
        elif mode=="stale":
            board.state["economy"]["credits"][0]=79
            before=board.state.duplicate(true)
        # Simulate a re-entrant same-value state replacement during the
        # actual committed signal; the valid action still succeeds.
        var replace_state:Callable=func(_facts:Dictionary):
            board.state=board.state.duplicate(true)
        if mode=="replaced":
            board.tactical_action_committed.connect(replace_state)
        var receipt:Dictionary=Orders.confirm_camp_receipt(board,quote)
        if mode=="replaced":
            board.tactical_action_committed.disconnect(replace_state)
        assert(board.tactical_action_committed.get_connections().size()==listeners)
        if mode in ["cancel","stale"]:
            assert(receipt=={"committed":false,"result":{}} and events.is_empty())
            assert(board.state==before)
        elif mode=="replaced":
            assert(receipt=={"committed":true,"result":{}})
            assert(events.size()==1 and events[0]["result"]==expected)
            assert(board.state==expected["state"])
            assert(Codec.decode(Codec.encode(board.state))==board.state)
        else:
            assert(receipt["committed"] and receipt["result"]==expected)
            assert(is_same(receipt["state_ref"],board.state))
            assert(events.size()==1 and events[0]["result"]==expected)
            assert(board.state==expected["state"])
            if mode=="lethal":
                assert(receipt["result"]["destroyed"])
            receipt["result"]["state"]["camps"].clear()
            assert(board.state==expected["state"])
            assert(Orders.confirm_camp_receipt(board,quote)=={"committed":false,"result":{}})
            assert(events.size()==1)
            assert(Codec.decode(Codec.encode(board.state))==board.state)
        assert(board.pending_order.is_empty())
    # The structural receipt API does not consume a normal pending shot.
    board.state=attack_state.duplicate(true)
    assert(Orders.select(board,"guard"))
    var normal:Dictionary=Orders.legal_intent(board.state,"guard",Vector2i(4,2))
    assert(normal["kind"]=="attack")
    var normal_quote:Dictionary=Orders.request_preview(board,normal)
    assert(normal_quote.get("valid",false))
    var pending:Dictionary=board.pending_order.duplicate(true)
    var before:Dictionary=board.state.duplicate(true)
    events.clear()
    assert(Orders.confirm_camp_receipt(board,normal_quote)=={"committed":false,"result":{}})
    assert(board.pending_order==pending and board.state==before and events.is_empty())
    Orders.cancel_preview(board,normal_quote)
    board.tactical_action_committed.disconnect(watcher)
    print("PASS camp 3D confirmation receipt: actual build, hit, destruction, cancellation, stale and detached facts")
    print("PASS camp human signal replacement: valid order retained, obsolete visual facts suppressed")

# Actual classic and compact HUD buttons change only the exact pending ID.
# Both confirmation paths must match Session.attack on the chosen enemy.
func _check_layered_enemy_ui(main:Control,board:Control)->void:
    var hud:Control=main.immersive_battle_hud
    var events:Array=[]
    var listener:Callable=func(event:Dictionary): events.append(event)
    board.tactical_action_committed.connect(listener)
    var checked:=0
    var executed:=0
    for side in [0,1]:
        var origin:=Vector2i(3 if side==0 else 6,3)
        var cell:=origin+Vector2i(1 if side==0 else -1,0)
        for fog in [false,true]:
            for reverse in [false,true]:
                var base:Dictionary=Session.start([
                    Roles.make_unit("attacker",side,origin,"fighter"),
                    Roles.make_unit("surface",1-side,cell,"line"),
                    Roles.make_unit("air",1-side,cell,"fighter")
                ],Scenarios.terrain(0),side,fog,false,false,true)
                if reverse:
                    base["units"].reverse()
                for mode in ["confirm","tap","cancel","stale"]:
                    board.state=base.duplicate(true)
                    board.cancel_selection()
                    events.clear()
                    _tap(board,origin)
                    _tap(board,cell)
                    main._process(0.0)
                    assert(board.selected_id=="attacker" and board.pending_order["kind"]=="attack")
                    assert(hud.attack_target_button.visible and main.sidebar_target_button.visible and main.compact_target_button.visible and main.expanded_target_button.visible)
                    var before:Dictionary=board.state.duplicate(true)
                    var first:String=board.pending_order["target_id"]
                    # Real button signals in both layouts. No orders or
                    # damage until the explicit confirmation/second tap.
                    if reverse:
                        main.sidebar_target_button.pressed.emit()
                    else:
                        hud.attack_target_button.pressed.emit()
                    var chosen:String=board.pending_order["target_id"]
                    assert(chosen!=first and board.state==before and events.is_empty())
                    assert(Report.pending_preview(board.state,board.pending_order).contains("contra "+chosen))
                    var forecast:Dictionary=CombatPreview.estimate(board.state,board.pending_order)
                    assert(forecast.get("valid",false) and forecast["defender_id"]==chosen)
                    var quote:Dictionary=Hints.attack_options(board.state,"attacker",cell)[chosen]
                    assert(forecast["enemy_loss"]==mini(forecast["defender_hp"],quote["damage"]))
                    if mode=="cancel":
                        hud.order_cancel.pressed.emit()
                        main._process(0.0)
                        assert(board.pending_order.is_empty() and board.state==before and events.is_empty())
                    elif mode=="stale":
                        for unit in board.state["units"]:
                            if unit["id"]==chosen:
                                unit["hp"]=0
                        var stale:Dictionary=board.state.duplicate(true)
                        assert(not board.cycle_pending_attack_target())
                        _tap(board,cell)
                        assert(board.pending_order.is_empty() and board.state==stale and events.is_empty())
                    else:
                        var expected:Dictionary=Session.attack(before,"attacker",chosen)
                        assert(expected["valid"])
                        if mode=="tap":
                            _tap(board,cell)
                        else:
                            main._confirm_order()
                        assert(board.state==expected["state"] and board.pending_order.is_empty())
                        assert(events.size()==1 and events[0]["result"]["defender_id"]==chosen)
                        assert(Codec.decode(Codec.encode(board.state))==board.state)
                        executed+=1
                    main._process(0.0)
                    assert(not hud.attack_target_button.visible and not main.sidebar_target_button.visible)
                    checked+=1
    # A weapon with one legal layer must not acquire another target.
    board.state=Session.start([
        Roles.make_unit("attacker",0,Vector2i(3,3),"mobile_aa"),
        Roles.make_unit("surface",1,Vector2i(4,3),"line"),
        Roles.make_unit("air",1,Vector2i(4,3),"fighter")
    ],Scenarios.terrain(0),0,false,false,false,true)
    board.cancel_selection()
    _tap(board,Vector2i(3,3))
    _tap(board,Vector2i(4,3))
    main._process(0.0)
    assert(board.pending_order["target_id"]=="air" and not hud.attack_target_button.visible)
    assert(not board.cycle_pending_attack_target())
    board.cancel_prepared_order()
    board.tactical_action_committed.disconnect(listener)
    assert(checked==32 and executed==16)
    print("PASS layered enemy UI choices: 32 real previews, 16 exact attacks, cancellation and stale-ID denial")

# The view must own the current preview before replacing it. Exact-ID
# choices are not a new combat path; TouchBoard remains the sole committer.
func _check_layered_enemy_3d_bridge(board:Control)->void:
    var events:Array=[]
    var listener:Callable=func(event:Dictionary): events.append(event)
    board.tactical_action_committed.connect(listener)
    var checked:=0
    var executed:=0
    for side in [0,1]:
        var origin:=Vector2i(3 if side==0 else 6,3)
        var cell:=origin+Vector2i(1 if side==0 else -1,0)
        for fog in [false,true]:
            for reverse in [false,true]:
                var base:Dictionary=Session.start([
                    Roles.make_unit("attacker",side,origin,"fighter"),
                    Roles.make_unit("surface",1-side,cell,"line"),
                    Roles.make_unit("air",1-side,cell,"fighter")
                ],Scenarios.terrain(0),side,fog,false,false,true)
                if reverse:
                    base["units"].reverse()
                for mode in ["confirm","cancel","stale","replaced","turn"]:
                    board.state=base.duplicate(true)
                    assert(Orders.select(board,"attacker"))
                    events.clear()
                    var snapshot:Dictionary=board.state.duplicate(true)
                    var intent:Dictionary=Orders.legal_intent(board.state,"attacker",cell)
                    assert(intent["kind"]=="attack")
                    assert(Orders.legal_intent(board.state,"attacker",cell,"missing").is_empty())
                    var quote:Dictionary=Orders.request_preview(board,intent)
                    assert(quote.get("valid",false))
                    assert(Orders.attack_choices(board,quote).keys()==["air","surface"])
                    var next:Dictionary=Orders.cycle_attack_preview(board,quote)
                    assert(next.get("valid",false) and next["order"]["target_id"]!=quote["order"]["target_id"])
                    assert(board.state==snapshot and events.is_empty())
                    assert(not Orders.confirm(board,quote))
                    assert(Orders.attack_choices(board,quote).is_empty())
                    Orders.cancel_preview(board,quote)
                    assert(board.pending_order==next["order"])
                    var target:String=next["order"]["target_id"]
                    if mode=="confirm":
                        var expected:Dictionary=Session.attack(snapshot,"attacker",target)
                        assert(expected["valid"] and Orders.confirm(board,next))
                        assert(board.state==expected["state"] and events.size()==1)
                        assert(events[0]["result"]["defender_id"]==target)
                        assert(Codec.decode(Codec.encode(board.state))==board.state)
                        executed+=1
                    elif mode=="cancel":
                        Orders.cancel_preview(board,next)
                        assert(board.state==snapshot and board.pending_order.is_empty() and events.is_empty())
                    elif mode=="replaced":
                        # Another view staged the original enemy again.
                        var replacement:Dictionary=Orders.request_preview(board,intent)
                        assert(replacement.get("valid",false))
                        assert(Orders.cycle_attack_preview(board,next).is_empty())
                        assert(not Orders.confirm(board,next))
                        Orders.cancel_preview(board,next)
                        assert(board.pending_order==replacement["order"] and board.state==snapshot and events.is_empty())
                        Orders.cancel_preview(board,replacement)
                    else:
                        if mode=="stale":
                            for unit in board.state["units"]:
                                if unit["id"]==target:
                                    unit["hp"]=0
                        else:
                            board.state=Session.end_turn(board.state)["state"]
                        var stale:Dictionary=board.state.duplicate(true)
                        assert(Orders.cycle_attack_preview(board,next).is_empty())
                        assert(not Orders.confirm(board,next))
                        assert(board.state==stale and events.is_empty())
                    checked+=1
    board.state=Session.start([
        Roles.make_unit("attacker",0,Vector2i(3,3),"mobile_aa"),
        Roles.make_unit("surface",1,Vector2i(4,3),"line"),
        Roles.make_unit("air",1,Vector2i(4,3),"fighter")
    ],Scenarios.terrain(0),0,false,false,false,true)
    assert(Orders.select(board,"attacker"))
    assert(Orders.legal_intent(board.state,"attacker",Vector2i(4,3),"surface").is_empty())
    var single:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,"attacker",Vector2i(4,3),"air"))
    assert(single.get("valid",false) and Orders.attack_choices(board,single).is_empty())
    assert(Orders.cycle_attack_preview(board,single).is_empty())
    Orders.cancel_preview(board,single)
    board.tactical_action_committed.disconnect(listener)
    assert(checked==40 and executed==8)
    print("PASS layered enemy 3D bridge: 40 owned previews, 8 exact attacks, stale and replacement denial")

# UI locks are separate from serialized battle authority. The bridge
# must reject both fresh staging and confirmation of a previously legal
# quote without modifying selection, comparison state or the board.
func _check_3d_order_ui_authority(board:Control)->void:
    var checked:=0
    var events:Array=[]
    var listener:Callable=func(event:Dictionary): events.append(event)
    board.tactical_action_committed.connect(listener)
    for side in [0,1]:
        var origin:=Vector2i(3 if side==0 else 6,3)
        var cell:=origin+Vector2i(1 if side==0 else -1,0)
        for fog in [false,true]:
            var base:Dictionary=Session.start([
                Roles.make_unit("attacker",side,origin,"fighter"),
                Roles.make_unit("surface",1-side,cell,"line"),
                Roles.make_unit("air",1-side,cell,"fighter")
            ],Scenarios.terrain(0),side,fog,false,false,true)
            for mode in ["campaign","ai_running","compare","no_confirm","wrong_ai_side","faction_text","faction_bool","winner_text","winner_bool","terrain_text","terrain_empty","units_text"]:
                if mode=="wrong_ai_side" and side==0:
                    continue
                board.state=base.duplicate(true)
                board.campaign_locked=false
                board._ai_running=false
                board.compare_mode=false
                board.require_order_confirmation=true
                board.ai_enabled=false
                assert(Orders.select(board,"attacker"))
                var intent:Dictionary=Orders.legal_intent(board.state,"attacker",cell)
                var quote:Dictionary=Orders.request_preview(board,intent)
                assert(quote.get("valid",false))
                events.clear()
                match mode:
                    "campaign": board.campaign_locked=true
                    "ai_running": board._ai_running=true
                    "compare": board.compare_mode=true
                    "no_confirm": board.require_order_confirmation=false
                    "wrong_ai_side": board.ai_enabled=true
                    "faction_text": board.state["faction"]=str(side)
                    "faction_bool": board.state["faction"]=bool(side)
                    "winner_text": board.state["winner"]="-1"
                    "winner_bool": board.state["winner"]=false
                    "terrain_text": board.state["terrain"]="bad"
                    "terrain_empty": board.state["terrain"]=[]
                    "units_text": board.state["units"]="bad"
                var before:Dictionary=board.state.duplicate(true)
                var pending:Dictionary=board.pending_order.duplicate(true)
                var selected:String=board.selected_id
                var message:String=board.message
                assert(not Orders.can_control(board))
                assert(not Orders.select(board,"attacker"))
                assert(Orders.request_preview(board,intent).is_empty())
                assert(Orders.attack_choices(board,quote).is_empty())
                assert(Orders.cycle_attack_preview(board,quote).is_empty())
                assert(not Orders.confirm(board,quote))
                assert(board.pending_order==pending and board.selected_id==selected and board.state==before and board.message==message and events.is_empty())
                if mode in ["faction_text","faction_bool","winner_text","winner_bool","terrain_text","terrain_empty","units_text"]:
                    assert(Orders.legal_intent(board.state,"attacker",cell).is_empty())
                    if mode not in ["winner_text","winner_bool"]:
                        assert(Orders.visible_friends(board.state,origin).is_empty())
                # Cancel must remain possible when an owned quote is locked.
                Orders.cancel_preview(board,quote)
                assert(board.pending_order.is_empty() and board.state==before)
                checked+=1
    board.state=Session.start([Roles.make_unit("attacker",0,Vector2i(3,3),"fighter"),Roles.make_unit("enemy",1,Vector2i(4,3),"line")],Scenarios.terrain(0),0,false,false,false,true)
    board.campaign_locked=false
    board._ai_running=false
    board.compare_mode=false
    board.require_order_confirmation=true
    board.ai_enabled=false
    assert(Orders.can_control(board) and Orders.select(board,"attacker"))
    var retry:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,"attacker",Vector2i(4,3)))
    assert(retry.get("valid",false) and Orders.confirm(board,retry))
    assert(events.size()==1)
    board.tactical_action_committed.disconnect(listener)
    assert(checked==46)
    print("PASS 3D order UI authority: 46 locked or malformed previews denied, owned cancellation and valid retry")

# Repeated equal values are not repeated ownership. Deep copies of the
# current quote retain the same ticket, but old and fabricated quotes do not.
func _check_3d_preview_ticket(board:Control)->void:
    var checked:=0
    var committed:=0
    var events:Array=[]
    var listener:Callable=func(event:Dictionary): events.append(event)
    board.tactical_action_committed.connect(listener)
    var other:Control=board.get_script().new()
    root.add_child(other)
    other.ai_enabled=false
    other.autosave_enabled=false
    other.require_order_confirmation=true
    for side in [0,1]:
        var origin:=Vector2i(3 if side==0 else 6,3)
        var cell:=origin+Vector2i(1 if side==0 else -1,0)
        for fog in [false,true]:
            var base:Dictionary=Session.start([
                Roles.make_unit("attacker",side,origin,"fighter"),
                Roles.make_unit("surface",1-side,cell,"line"),
                Roles.make_unit("air",1-side,cell,"fighter")
            ],Scenarios.terrain(0),side,fog,false,false,true)
            for mode in ["cycle","reprepare","2d","board","forged","move"]:
                board.state=base.duplicate(true)
                board.campaign_locked=false
                board._ai_running=false
                board.compare_mode=false
                board.require_order_confirmation=true
                board.ai_enabled=false
                assert(Orders.select(board,"attacker"))
                var intent:Dictionary=Orders.legal_intent(board.state,"attacker",cell,"air")
                if mode=="move":
                    var moves:Dictionary=Hints.for_unit(board.state,"attacker")["moves"]
                    assert(not moves.is_empty())
                    intent=Orders.legal_intent(board.state,"attacker",moves.keys()[0])
                var first:Dictionary=Orders.request_preview(board,intent)
                assert(Orders.owns_preview(board,first))
                var before:Dictionary=board.state.duplicate(true)
                var next:Dictionary={}
                events.clear()
                if mode=="cycle":
                    var middle:Dictionary=Orders.cycle_attack_preview(board,first)
                    assert(Orders.owns_preview(board,middle))
                    next=Orders.cycle_attack_preview(board,middle)
                    assert(next.get("order")==first["order"] and not Orders.owns_preview(board,middle))
                elif mode=="2d":
                    board.cancel_prepared_order()
                    var enemy:Dictionary={}
                    for unit in board.state["units"]:
                        if unit["id"]=="air":
                            enemy=unit
                            break
                    assert(not enemy.is_empty())
                    board._request_order(cell,enemy)
                    assert(board.pending_order==first["order"])
                    assert(not Orders.owns_preview(board,first))
                    assert(not Orders.confirm(board,first))
                    Orders.cancel_preview(board,first)
                    assert(board.pending_order==first["order"] and board.state==before and events.is_empty())
                    next=Orders.request_preview(board,intent)
                else:
                    Orders.cancel_preview(board,first)
                    assert(board.pending_order.is_empty())
                    next=Orders.request_preview(board,intent)
                assert(Orders.owns_preview(board,next) and not Orders.owns_preview(board,first))
                assert(not Orders.confirm(board,first) and Orders.cycle_attack_preview(board,first).is_empty())
                Orders.cancel_preview(board,first)
                assert(board.pending_order==next["order"] and board.state==before and events.is_empty())
                if mode=="board":
                    other.state=before.duplicate(true)
                    assert(Orders.select(other,"attacker"))
                    var foreign:Dictionary=Orders.request_preview(other,intent)
                    assert(Orders.owns_preview(other,foreign) and not Orders.owns_preview(other,next))
                    assert(not Orders.confirm(other,next))
                    Orders.cancel_preview(other,next)
                    assert(other.pending_order==foreign["order"] and other.state==before)
                    Orders.cancel_preview(other,foreign)
                if mode=="forged":
                    var fake:Dictionary=next.duplicate(true)
                    fake.erase("ticket")
                    assert(not Orders.owns_preview(board,fake) and not Orders.confirm(board,fake))
                    fake["ticket"]=RefCounted.new()
                    assert(not Orders.owns_preview(board,fake) and not Orders.confirm(board,fake))
                    Orders.cancel_preview(board,fake)
                    assert(board.pending_order==next["order"])
                var copy:Dictionary=next.duplicate(true)
                assert(Orders.owns_preview(board,copy))
                var expected:Dictionary=Session.move(before,"attacker",intent["cell"]) if mode=="move" else Session.attack(before,"attacker","air")
                assert(expected["valid"] and Orders.confirm(board,copy))
                assert(board.state==expected["state"] and events.size()==1 and not Orders.owns_preview(board,next))
                assert(not Orders.confirm(board,next))
                assert(Codec.decode(Codec.encode(board.state))==board.state)
                committed+=1
                checked+=1
    other.free()
    board.tactical_action_committed.disconnect(listener)
    assert(checked==24 and committed==24)
    print("PASS 3D preview ticket identity: 24 replacements, 24 exact commits, equal-order replay and forged ticket denial")

func _check_3d_camp_ticket(board:Control,build_state:Dictionary,attack_state:Dictionary)->void:
    var events:Array=[]
    var listener:Callable=func(event:Dictionary): events.append(event)
    board.tactical_action_committed.connect(listener)
    for building in [true,false]:
        board.state=(build_state if building else attack_state).duplicate(true)
        board.campaign_locked=false
        board._ai_running=false
        board.compare_mode=false
        board.ai_enabled=false
        board.require_order_confirmation=true
        var uid:String="eng" if building else "guard"
        var cell:=Vector2i(3,2) if building else Vector2i(4,2)
        assert(Orders.select(board,uid))
        var intent:Dictionary=Hints.camp_intent(board.state,uid,cell)
        var old:Dictionary=Orders.request_preview(board,intent)
        assert(Orders.owns_preview(board,old))
        Orders.cancel_preview(board,old)
        var current:Dictionary=Orders.request_preview(board,intent)
        assert(current["order"]==old["order"] and Orders.owns_preview(board,current))
        var before:Dictionary=board.state.duplicate(true)
        events.clear()
        assert(Orders.confirm_camp_receipt(board,old)=={"committed":false,"result":{}})
        Orders.cancel_preview(board,old)
        assert(board.pending_order==current["order"] and board.state==before and events.is_empty())
        var expected:Dictionary=Session.deploy_camp(before,uid,intent["target_id"]) if building else Session.attack_camp(before,uid,cell)
        var receipt:Dictionary=Orders.confirm_camp_receipt(board,current.duplicate(true))
        assert(expected["valid"] and receipt["committed"] and receipt["result"]==expected)
        assert(events.size()==1 and board.state==expected["state"] and not Orders.owns_preview(board,current))
    board.tactical_action_committed.disconnect(listener)
    print("PASS 3D structural preview ticket: repeated build and attack quotes deny retired tickets and commit once")
