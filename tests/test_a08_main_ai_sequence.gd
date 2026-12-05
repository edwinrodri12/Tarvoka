extends SceneTree
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
var checks:int=0
var failures:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A08 Main AI sequence: "+label)

func _run() -> void:
    root.size=Vector2i(1152,648)
    var main:Control=load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.set_process(false)
    var board:Control=main.board
    board.autosave_enabled=false
    board.set_process(false)
    board.require_order_confirmation=true
    for mode in ["visible","arrival","fast"]:
        var tiles:Array=[]
        for y in range(8):
            var row:Array=[]
            row.resize(10)
            row.fill("plain")
            tiles.append(row)
        var target:Dictionary=Roles.make_unit("target",0,Vector2i(6,3),"line")
        var reserve:Dictionary=Roles.make_unit("reserve",0,Vector2i(9,7),"line")
        var bomber:Dictionary=Roles.make_unit("A08-enemy",1,Vector2i(2,3),"bomber")
        var before:Dictionary=Session.start([target,reserve,bomber],tiles,1,mode=="arrival")
        var move:Dictionary=AI.step(before)
        check(move.get("action")=="move" and move.get("unit_id")=="A08-enemy" and move.get("destination")==Vector2i(3,3),"actual deterministic move "+mode)
        if move.get("action")!="move":
            continue
        var attack:Dictionary=AI.step(move["state"])
        check(attack.get("action")=="attack" and attack.get("attacker_id")=="A08-enemy" and attack.get("defender_id")=="target","actual follow-up strike "+mode)
        if attack.get("action")!="attack":
            continue
        # The target must survive for the fog arrival case to retain the
        # source after the strike. Use real terrain/role, not fake HP.
        # In arrival mode the line dies and the distant reserve cannot
        # see the attacker; a valid attack therefore has no source replay.
        board.ai_enabled=true
        board.ai_detailed=mode!="fast"
        board.state=before.duplicate(true)
        board.pending_order.clear()
        board.selected_id=""
        main._process(0.0)
        main._open_battle_3d()
        var view:Control=main.battle_3d_view
        check(is_instance_valid(view) and view.visible,"real Main view opens "+mode)
        if not is_instance_valid(view) or not view.visible:
            continue
        main._process(0.0)
        check(bool(board.call("_begin_ai_turn")),"real AI turn begins "+mode)
        if mode=="fast":
            check(bool(board.call("_advance_ai_action")),"fast real movement")
        else:
            board.call("_process",0.0)
        check(board.state==move["state"],"exact first order "+mode)
        main._process(0.0)
        var scene:=view.get("_scene") as Node3D
        var actions:=scene.get_node_or_null("A08_AccionesBatalla") as Terrain.BomberActions
        var model:=scene.get_node_or_null("Unidad3D_A08-enemy") as Node3D
        check(Art.has_model(model),"real contact at destination "+mode)
        check(actions!=null and actions.active()==(mode=="visible"),"Main drives correct public flight "+mode)
        if actions!=null:
            actions.set_process(false)
            if mode=="visible":
                actions.advance(Terrain.BomberActions.AI_MOVE_TIME)
                check(not actions.active() and model.get_meta("cell")==Vector2i(3,3),"flight finishes before attack")
        check((view.get("_a08_move_receipt") as Dictionary).is_empty(),"movement receipt consumed")
        main._process(0.0)
        check(view.get("_scene")==scene and (actions==null or not actions.active()),"unchanged Main tick never repeats move")
        if mode=="fast":
            check(bool(board.call("_advance_ai_action")),"fast actual follow-up attack")
        else:
            board.call("_process",Board.AI_PRESENTATION_INTERVAL)
        check(board.state==attack["state"],"exact second order "+mode)
        main._process(0.0)
        scene=view.get("_scene") as Node3D
        actions=scene.get_node_or_null("A08_AccionesBatalla") as Terrain.BomberActions
        model=scene.get_node_or_null("Unidad3D_A08-enemy") as Node3D
        if mode=="visible":
            check(actions!=null and actions.active() and Art.has_model(model),"Main starts real offensive animation after movement")
            if actions!=null and model!=null:
                actions.set_process(false)
                actions.advance(Terrain.BomberActions.AI_ATTACK_TIME*0.5)
                check((model.get_node("Airframe/Bay/Door_1") as Node3D).rotation.z>0.8,"follow-up opens actual payload bay")
                actions.advance(Terrain.BomberActions.AI_ATTACK_TIME*0.5+0.005)
                check(not actions.active(),"follow-up playback completes")
        else:
            check(actions==null or not actions.active(),"no source playback after fog loss or fast order "+mode)
        check((view.get("_a08_move_receipt") as Dictionary).is_empty() and (view.get("_a08_ai_receipt") as Dictionary).is_empty(),"no stale receipts after consecutive orders")
        main._process(0.0)
        check(board.state==attack["state"],"Main never changes tactical state")
        board.call("_complete_ai_turn")
        var ended:Dictionary=Session.end_turn(attack["state"])
        check(board.state==ended.get("state"),"real turn completion "+mode)
        main._process(0.0)
        scene=view.get("_scene") as Node3D
        actions=scene.get_node_or_null("A08_AccionesBatalla") as Terrain.BomberActions
        check(actions==null or not actions.active(),"turn change clears old visuals "+mode)
        view.close_view(false)
        check(not board.is_connected("tactical_action_committed",Callable(view,"_record_a08_ai_attack")),"Main close disconnects observer")
    main.free()
    await process_frame
    if failures==0:
        print("PASS A08 MAIN AI SEQUENCE: ",checks," checks")
    quit(0 if failures==0 else 1)
