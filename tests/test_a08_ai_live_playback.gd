extends SceneTree
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Frame=preload("res://tests/A08LiveFrameCapture.gd")
var failures:int=0
var checks:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A08 AI live: "+label)

func _run() -> void:
    root.size=Vector2i(1152,648)
    for mode in ["hit","defeat","hidden_defeat","first_turn","replaced","mutated","fast","mode_changed","reopen"]:
        var tiles:Array=[]
        for y in range(8):
            var row:Array=[]
            for x in range(10):
                row.append("plain")
            tiles.append(row)
        var victim:Dictionary=Roles.make_unit("A08-target",0,Vector2i(2,3),"bomber")
        if mode in ["defeat","hidden_defeat"]:
            victim["hp"]=1
        var reserve_cell:Vector2i=Vector2i(2,4) if mode=="defeat" else Vector2i(9,7)
        var reserve:Dictionary=Roles.make_unit("reserve",0,reserve_cell,"line")
        var enemy:Dictionary=Roles.make_unit("fighter",1,Vector2i(3,3),"fighter")
        var before:Dictionary=Session.start([victim,reserve,enemy],tiles,0 if mode=="first_turn" else 1,true)
        var ai_before:Dictionary=before if mode!="first_turn" else Session.end_turn(before).get("state",{})
        var expected:Dictionary=AI.step(ai_before)
        var actual_attack:bool=expected.get("valid",false) and expected.get("action")=="attack" and expected.get("defender_id")=="A08-target"
        check(actual_attack,"deterministic AI fixture "+mode)
        if not actual_attack:
            continue
        var board:=Board.new()
        board.autosave_enabled=false
        root.add_child(board)
        board.set_process(false)
        board.ai_enabled=true
        board.ai_detailed=mode!="fast"
        board.state=before.duplicate(true)
        board.selected_id=""
        var view:=View.new()
        root.add_child(view)
        if not view.open_from_board(board):
            check(false,"open real live map "+mode)
            view.free()
            board.free()
            continue
        var scene:=view.get("_scene") as Node3D
        var prior:=scene.get_node_or_null("Unidad3D_A08-target") as Node3D
        check(Art.has_model(prior),"prior public A08 "+mode)
        if prior==null:
            view.free()
            board.free()
            continue
        var original_id:int=prior.get_instance_id()
        if mode=="first_turn":
            board.finish_turn()
            check(board.state==ai_before and bool(board.get("_ai_running")),"actual first enemy turn")
        else:
            check(bool(board.call("_begin_ai_turn")),"start real AI "+mode)
        check(bool(board.call("_advance_ai_action")),"actual AI commit "+mode)
        check(board.state==expected["state"],"authoritative state "+mode)
        var receipt:Dictionary=view.get("_a08_ai_receipt")
        check(receipt.is_empty()==(mode in ["hidden_defeat","fast"]),"appropriate receipt "+mode)
        if mode=="replaced":
            board.state=board.state.duplicate(true)
        elif mode=="mutated":
            board.state["_a08_test_mutation"]=true
        elif mode=="mode_changed":
            board.ai_detailed=false
        elif mode=="reopen":
            view.close_view(false)
            check(not board.is_connected("tactical_action_committed",Callable(view,"_record_a08_ai_attack")),"observer disconnected before reopening")
            check(view.open_from_board(board),"explicit reopen discards old receipt")
        var authority:Dictionary=board.state.duplicate(true)
        view.sync_live_battle(101)
        scene=view.get("_scene") as Node3D
        check(is_instance_valid(scene),"live rebuilt scene "+mode)
        if scene!=null:
            var wrecks:=scene.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
            var actions:=scene.get_node_or_null("A08_AccionesBatalla") as Terrain.BomberActions
            var model:=scene.get_node_or_null("Unidad3D_A08-target") as Node3D
            if mode=="defeat":
                check(wrecks!=null and wrecks.count()==1 and model==null,"confirmed defeat has one visual-only wreck")
                if wrecks!=null and wrecks.count()==1:
                    wrecks.set_process(false)
                    var wreck:=wrecks.get_child(0) as Node3D
                    check(wreck.get_instance_id()==original_id and not wreck.has_meta("cell"),"same old public aircraft, no tactical identity")
                    var flash:=wreck.get_node("Effects/Impact") as Node3D
                    check(wreck.visible and Art.stage(wreck)<4 and flash.visible,"visible initial defeat impact, no disappearance")
                    check(flash.scale.x>=1.40 and flash.scale.x<=2.10,"bounded tactical lead-in flash")
                    var altitude:float=wreck.position.y
                    await Frame.prepare(view,wreck.position,Vector3(4.0,5.8,4.0),6.0)
                    var before_wreck:Image=await Frame.capture(view,"wreck-delay")
                    check(before_wreck!=null,"actual wreck delay framebuffer")
                    wrecks.advance(0.7)
                    check(wreck.visible and wreck.position.y<altitude,"actual falling 3D pose")
                    var falling:Image=await Frame.capture(view,"wreck-falling")
                    check(falling!=null and Frame.changed(before_wreck,falling)>30,"actual falling aircraft framebuffer")
                    var position:Vector3=wreck.position
                    view.call("_refresh_from_board",true)
                    scene=view.get("_scene") as Node3D
                    wrecks=scene.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
                    check(wrecks!=null and wrecks.count()==1 and is_instance_valid(wreck) and wreck.position.is_equal_approx(position),"AI wreck survives ordinary refresh")
                    if wrecks!=null:
                        wrecks.set_process(false)
                        wrecks.advance(0.80)
                        var cells:Dictionary=scene.get_meta("public_cells",{})
                        check(is_instance_valid(wreck) and Art.stage(wreck)==4 and is_equal_approx(wreck.position.y,Terrain.height_at(cells,Vector2i(2,3))+0.23),"grounded wreck at confirmed terrain height")
                        check((wreck.get_node("Effects/Smoke") as Node3D).visible and (wreck.get_node("Effects/Fire") as Node3D).visible and (wreck.get_node("Effects/FireCore") as Node3D).visible,"grounded wreck actual smoke and fire")
                        check(not flash.visible and flash.scale.is_equal_approx(Vector3.ONE),"flash reset after impact")
                        await Frame.prepare(view,wreck.position,Vector3(4.0,5.8,4.0),5.0)
                        var grounded:Image=await Frame.capture(view,"wreck-grounded")
                        check(grounded!=null,"native grounded wreck framebuffer")
                        var smoke:=wreck.get_node("Effects/Smoke") as Node3D
                        var flame:=wreck.get_node("Effects/Fire") as Node3D
                        var core:=wreck.get_node("Effects/FireCore") as Node3D
                        check(smoke.position.y>flame.position.y and smoke.scale.x>=2.30 and absf(flame.rotation.x+PI*0.5)<0.01,"upright visible grounded plume, bounded existing effects")
                        smoke.hide()
                        var fire_only:Image=await Frame.capture(view,"wreck-grounded-fire")
                        check(fire_only!=null and Frame.changed(grounded,fire_only)>30,"actual grounded smoke visible in native pixels")
                        flame.hide()
                        core.hide()
                        var no_fx:Image=await Frame.capture(view,"wreck-grounded-no-fx")
                        check(no_fx!=null and Frame.changed(fire_only,no_fx)>30,"actual grounded fire visible in native pixels")
                        smoke.show()
                        flame.show()
                        core.show()
                        check(not Art.emphasize_tactical_wreck(wreck,NAN,1.5),"invalid visual phase rejected")
                        wrecks.advance(0.51)
                        await process_frame
                        check(not is_instance_valid(wreck),"AI wreck expires")
                        var cleared:Image=await Frame.capture(view,"wreck-cleared")
                        check(cleared!=null and Frame.changed(grounded,cleared)>30,"native removal of wreck and smoke")
            elif mode=="hidden_defeat":
                check(wrecks==null and model==null and not is_instance_valid(prior),"hidden defeat exposes neither model nor wreck")
            elif mode in ["hit","first_turn"]:
                check(actions!=null and actions.impact_active() and Art.has_model(model),"actual queued impact "+mode)
                if actions!=null and model!=null:
                    actions.set_process(false)
                    check(Terrain.BomberActions.AI_IMPACT_DELAY+Terrain.BomberActions.AI_IMPACT_TIME<Board.AI_PRESENTATION_INTERVAL,"defensive impact fits fixed board cadence")
                    if mode=="hit":
                        await Frame.prepare(view,model.position,Vector3(4.0,5.8,4.0),5.0)
                    var rest:Image=null
                    if mode=="hit":
                        rest=await Frame.capture(view,"hit-rest")
                        check(rest!=null,"actual rest framebuffer")
                    actions.advance(0.28)
                    check(model.has_meta("tarvoka_a08_live_hit"),"actual model impact pose "+mode)
                    var flash:=model.get_node("Effects/Impact") as Node3D
                    check(flash.visible and flash.scale.x>=1.40 and flash.scale.x<=2.10,"tactical flash readability "+mode)
                    if mode=="hit":
                        var struck:Image=await Frame.capture(view,"hit-active")
                        check(struck!=null and Frame.changed(rest,struck)>8,"actual defensive impact framebuffer")
                    actions.advance(0.21)
                    check(not actions.impact_active() and not model.has_meta("tarvoka_a08_live_hit"),"impact stops "+mode)
                    check(not flash.visible and flash.scale.is_equal_approx(Vector3.ONE),"flash reset on surviving aircraft "+mode)
            else:
                check(wrecks==null and (actions==null or not actions.impact_active()),"no stale or fast visual "+mode)
        check((view.get("_a08_ai_receipt") as Dictionary).is_empty(),"one-time receipt "+mode)
        view.sync_live_battle(102)
        check(board.state==authority,"presentation never changes state "+mode)
        view.close_view(false)
        check(not board.is_connected("tactical_action_committed",Callable(view,"_record_a08_ai_attack")),"observer disconnected "+mode)
        view.free()
        board.free()
        await process_frame
    if failures==0:
        print("PASS A08 AI LIVE PLAYBACK: ",checks," checks")
    quit(0 if failures==0 else 1)
