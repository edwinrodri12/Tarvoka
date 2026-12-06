extends SceneTree
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Receipt=preload("res://scripts/ui/A08AIAttackReceipt.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Frame=preload("res://tests/A08LiveFrameCapture.gd")
const Payload=preload("res://scripts/ui/A08PayloadImpact3D.gd")
const Anchor=preload("res://scripts/ui/A08PayloadAnchor.gd")
var failures:int=0
var checks:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A08 AI offense: "+label)

func _run() -> void:
    root.size=Vector2i(1152,648)
    for mode in ["attack","counter","hidden","replaced","fast","no_damage_fact"]:
        var tiles:Array=[]
        for y in range(8):
            var row:Array=[]
            for x in range(10):
                row.append("plain")
            tiles.append(row)
        # Approved terrain cover lets the real 9 HP AA survive the 10 ATK
        # bomber, rather than fabricating extra HP or changing its profile.
        if mode=="counter":
            tiles[3][2]="forest"
        var target:Dictionary=Roles.make_unit("target",0,Vector2i(2,3),"mobile_aa" if mode=="counter" else "tank")
        var bomber:Dictionary=Roles.make_unit("A08-enemy",1,Vector2i(3,3),"bomber")
        var reserve:Dictionary=Roles.make_unit("reserve",0,Vector2i(9,7),"line")
        if mode=="hidden":
            # An authoritative attack can still be observed as a hit against
            # a friendly target even when the source is outside its sight.
            target["vision"]=1
            bomber["pos"]=Vector2i(4,3)
        var before:Dictionary=Session.start([target,reserve,bomber],tiles,1,true)
        var expected:Dictionary=AI.step(before)
        check(expected.get("valid",false) and expected.get("action")=="attack" and expected.get("attacker_id")=="A08-enemy" and expected.get("defender_id")=="target","actual AI chooses bomber "+mode)
        if expected.get("action")!="attack" or expected.get("attacker_id")!="A08-enemy" or expected.get("defender_id")!="target":
            continue
        check(expected["state"]==Session.attack(before,"A08-enemy","target").get("state",{}),"independent authoritative exchange "+mode)
        check((int(expected.get("counter_damage",0))>0)==(mode=="counter"),"fixture has intended actual counterdamage "+mode)
        var board:=Board.new()
        board.autosave_enabled=false
        root.add_child(board)
        board.set_process(false)
        board.ai_enabled=true
        board.ai_detailed=mode!="fast"
        board.state=before.duplicate(true)
        var view:=View.new()
        root.add_child(view)
        if not view.open_from_board(board):
            check(false,"open actual map "+mode)
            view.free()
            board.free()
            continue
        var scene:=view.get("_scene") as Node3D
        var prior:=scene.get_node_or_null("Unidad3D_A08-enemy") as Node3D
        check(Art.has_model(prior)==(mode!="hidden"),"source visibility "+mode)
        check(bool(board.call("_begin_ai_turn")),"start actual board AI "+mode)
        if mode=="fast":
            check(bool(board.call("_advance_ai_action")),"fast AI commit")
        else:
            board.call("_process",0.0)
            check(is_equal_approx(float(board.get("_ai_delay")),Board.AI_PRESENTATION_INTERVAL),"real board starts fixed presentation window "+mode)
        check(board.state==expected["state"],"exact combat state "+mode)
        var receipt:Dictionary=view.get("_a08_ai_receipt")
        if mode in ["hidden","fast"]:
            check(receipt.is_empty(),"no source receipt "+mode)
        else:
            var record:Dictionary=receipt.get("participants",{}).get("A08-enemy",{})
            check(record.get("attack_heading")==Vector2i(-1,0),"confirmed public attack heading "+mode)
            var surface:Dictionary=record.get("target_anchor",{})
            check(not surface.is_empty() and surface.get("id")=="target" and surface.get("cell")==Vector2i(2,3),"exact prior public target anchor "+mode)
            if mode=="counter":
                check(int(record.get("hp",0))>int(record.get("after_hp",0)),"counterdamage kept")
            else:
                check(int(record.get("hp",0))==int(record.get("after_hp",-1)),"offense without received damage")
        if mode=="replaced":
            board.state=board.state.duplicate(true)
        elif mode=="no_damage_fact":
            var bad:Dictionary=expected.duplicate(false)
            bad["state"]=board.state
            bad["damage"]=0
            var fake:Dictionary={"kind":"attack","unit_id":"A08-enemy","result":bad}
            view.call("_record_a08_ai_attack",fake)
            check((view.get("_a08_ai_receipt") as Dictionary).is_empty(),"unsupported attack fact rejected")
        var authority:Dictionary=board.state.duplicate(true)
        view.sync_live_battle(201)
        scene=view.get("_scene") as Node3D
        var model:=scene.get_node_or_null("Unidad3D_A08-enemy") as Node3D
        var actions:=scene.get_node_or_null("A08_AccionesBatalla") as Terrain.BomberActions
        var pulse:=scene.get_node_or_null(Payload.CONTROLLER) as Node3D
        if mode in ["attack","counter"]:
            var measured:Dictionary=Anchor.capture(scene,"target",Vector2i(2,3),0,0)
            var ground:float=Terrain.height_at(scene.get_meta("public_cells",{}),Vector2i(2,3))
            print("A08 TARGET ANCHOR ",mode,": post=",measured," ground=",ground," effect=",pulse!=null)
        check((pulse!=null)==(mode in ["attack","counter"]),"target pulse only after confirmed public release "+mode)
        if mode in ["attack","counter"]:
            check(actions!=null and actions.active() and Art.has_model(model),"actual offensive playback "+mode)
            if actions!=null and model!=null:
                actions.set_process(false)
                if pulse!=null:
                    pulse.set_process(false)
                    check(not pulse.visible and pulse.get_meta("visual_only",false) and not pulse.has_meta("cell"),"delayed visual-only target effect")
                    check(pulse.position.x==Terrain.world_at(Vector2i(2,3)).x and pulse.position.z==Terrain.world_at(Vector2i(2,3)).z,"exact confirmed target cell")
                    var surface:Dictionary=Anchor.capture(scene,"target",Vector2i(2,3),0,0)
                    if not surface.is_empty():
                        check(pulse.position.y>=float(surface["top"])+0.23,"flash clears actual target mesh")
                    check(Payload.start(scene,"A08-enemy",Vector2i(3,3),Vector2i(2,3),"ground",0.55,{})==null,"duplicate target pulse rejected")
                var primary_time:float=Terrain.BomberActions.AI_COUNTER_ATTACK_TIME if mode=="counter" else Terrain.BomberActions.AI_ATTACK_TIME
                check(primary_time+(Terrain.BomberActions.AI_COUNTER_IMPACT_TIME if mode=="counter" else 0.0)<Board.AI_PRESENTATION_INTERVAL,"visual budget fits fixed board cadence")
                await Frame.prepare(view,model.position,Vector3(4.0,-1.1,4.0),5.0)
                var closed:Image=await Frame.capture(view,mode+"-bay-closed")
                check(closed!=null,"native closed bay framebuffer "+mode)
                if pulse!=null:
                    pulse.call("advance",primary_time*0.5-0.01)
                    check(not pulse.visible,"no impact before release")
                actions.advance(primary_time*0.5)
                if pulse!=null:
                    pulse.call("advance",0.011)
                    check(pulse.visible and (pulse.get_node("Destello") as MeshInstance3D).visible,"confirmed target flash after release")
                var door:=model.get_node("Airframe/Bay/Door_1") as Node3D
                check(door.rotation.z>0.8 and model.has_meta("tarvoka_a08_live_action"),"real payload bay opens "+mode)
                check(absf(angle_difference(model.rotation.y,PI*0.5))<0.01,"faces public target "+mode)
                var opened:Image=await Frame.capture(view,mode+"-bay-open")
                check(opened!=null and Frame.changed(closed,opened)>8,"native payload animation visibly changes frame "+mode)
                var target_frame:Image=null
                var smoke_frame:Image=null
                var target_label:String="payload-target" if mode=="attack" else "payload-counter-target"
                if pulse!=null:
                    await Frame.prepare(view,pulse.position,Vector3(3.5,5.5,4.0),5.0)
                    target_frame=await Frame.capture(view,target_label+"-impact")
                    check(target_frame!=null,"actual target impact framebuffer "+mode)
                    pulse.call("advance",Payload.PULSE_TIME*0.65)
                    var smoke:=pulse.get_node("Humo") as MeshInstance3D
                    var flash:=pulse.get_node("Destello") as MeshInstance3D
                    check(pulse.visible and smoke.visible and not flash.visible,"actual smoke-only late phase "+mode)
                    check(smoke.scale.x>=0.40 and smoke.scale.x<=0.43,"bounded readable smoke-only scale "+mode)
                    smoke_frame=await Frame.capture(view,target_label+"-smoke")
                    check(smoke_frame!=null and Frame.changed(target_frame,smoke_frame)>8,"native flash to smoke transition "+mode)
                if pulse!=null:
                    pulse.call("advance",Payload.PULSE_TIME+0.01)
                    check(not pulse.visible and pulse.is_queued_for_deletion(),"pulse expires inside presentation slot")
                if target_frame!=null:
                    var rest_target:Image=await Frame.capture(view,target_label+"-rest")
                    check(rest_target!=null and Frame.changed(target_frame,rest_target)>8,"target impact visibly changes native frame "+mode)
                    var smoke_pixels:int=Frame.changed_luma_pixels(smoke_frame,rest_target)
                    print("A08 smoke full-resolution luminance ",mode,": ",smoke_pixels)
                    check(smoke_frame!=null and smoke_pixels>350,"native smoke substantially differs from clean target "+mode)
                # Restore exactly the same camera before comparing the
                # bomber's counterdamage against its own closed-bay frame.
                if mode=="counter":
                    await Frame.prepare(view,model.position,Vector3(4.0,-1.1,4.0),5.0)
                actions.advance(primary_time*0.5+0.005)
                check(not actions.active() and absf(door.rotation.z)<0.001,"primary attack restored "+mode)
                if mode=="counter":
                    check(actions.impact_active(),"queued counter-impact survives primary animation")
                    actions.advance(0.08)
                    check(model.has_meta("tarvoka_a08_live_hit"),"counter-impact actual model pose")
                    var impact:Image=await Frame.capture(view,"counter-impact")
                    check(impact!=null and Frame.changed(closed,impact)>8,"native counter-impact framebuffer")
                    actions.advance(0.125)
                    check(not actions.impact_active() and not model.has_meta("tarvoka_a08_live_hit"),"counter-impact completes")
                else:
                    check(not actions.impact_active(),"no invented counterdamage")
                # Advance the real board clock without granting a visual-only
                # delay. No extra engine order occurs inside the 0.60 s slot.
                board.call("_process",Board.AI_PRESENTATION_INTERVAL-0.01)
                check(board.state==authority,"animation fits actual board clock "+mode)
        else:
            check(actions==null or (not actions.active() and not actions.impact_active()),"no unsupported playback "+mode)
            if mode=="hidden":
                check(model==null,"no hidden source model")
        check((view.get("_a08_ai_receipt") as Dictionary).is_empty(),"receipt consumed "+mode)
        view.sync_live_battle(202)
        check(board.state==authority,"presentation preserves rules "+mode)
        view.close_view(false)
        view.free()
        board.free()
        await process_frame
    if failures==0:
        print("PASS A08 AI OFFENSE: ",checks," checks")
    quit(0 if failures==0 else 1)
