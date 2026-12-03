extends SceneTree
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Scenarios=preload("res://scripts/core/Scenarios.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Report=preload("res://scripts/ui/BattleReport.gd")
const TurnReadout=preload("res://scripts/ui/BattleTurnReadout.gd")

func _initialize()->void:
    call_deferred("_run")

func _tap(board:Control,cell:Vector2i)->void:
    board._tap(board._board_origin()+(Vector2(cell)+Vector2(0.5,0.5))*board._cell_size())

func _run()->void:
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
    main.queue_free()
    await process_frame
    print("PASS camp classic orders: actual Main controls, explicit confirm, cancel, occupied target and save")
    quit(0)
