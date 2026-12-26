extends SceneTree
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const CampActions=preload("res://scripts/ui/CampBattleActions3D.gd")
const Playback=preload("res://scripts/ui/CampOrderPlayback3D.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")

func _initialize() -> void:
    call_deferred("_run")

func _camp(kind:String,cell:Vector2i,side:int,hp:int=5) -> Dictionary:
    return {"kind":kind,"pos":cell,"owner":side,"hp":hp,"max_hp":5,"vision":2 if kind=="reconocimiento" else 0}

# Verify the actual battle scene across occupation, two structural hits,
# removal and restoration, mirrored for both sides. Aircraft overhead are
# not ground occupants and must not shrink the camp into the rear strip.
func _check_render_lifecycle(map:Array)->void:
    for side in [0,1]:
        var cell:=Vector2i(4 if side==0 else 5,2)
        var attack_cell:=cell+Vector2i(-1 if side==0 else 1,0)
        var friendly_cell:=Vector2i(1 if side==0 else 8,6)
        var state:Dictionary=Session.start([
            Roles.make_unit("attacker",side,attack_cell,"line"),
            Roles.make_unit("reserve",1-side,friendly_cell,"line"),
            Roles.make_unit("overhead",1-side,cell,"fighter")
        ],map,side,false,false,true,true)
        state["camps"]=[{"kind":"defensivo","pos":cell,"owner":1-side,
            "hp":10,"max_hp":10,"vision":0}]
        assert(Camps.valid(state))
        var before:Dictionary=state.duplicate(true)
        var name:String="CampamentoTactico_defensivo_%d_%d" % [cell.x,cell.y]
        var initial:Node3D=Terrain.build(state,"",side)
        assert(initial.get_meta("render_stats")["camps"]==1)
        var model:Node3D=initial.get_node(name)
        assert(model.get_meta("owner_public")==1-side)
        assert(not model.get_meta("camp_occupied_public"))
        assert(int(model.get_meta("visual_damage"))==0)
        var footprint:Vector2=model.get_meta("camp_visual_footprint")
        initial.free()
        var occupied:Dictionary=state.duplicate(true)
        occupied["units"][1]["pos"]=cell
        var occupied_scene:Node3D=Terrain.build(occupied,"",1-side)
        var occupied_model:Node3D=occupied_scene.get_node(name)
        assert(occupied_model.get_meta("camp_occupied_public"))
        assert(occupied_model.get_meta("camp_visual_footprint").y<=Terrain.CELL*0.30+0.0001)
        occupied_scene.free()
        var shot:Dictionary=Session.attack_camp(state,"attacker",cell)
        assert(shot["valid"] and not shot["destroyed"] and state==before)
        var damaged:Dictionary=shot["state"]
        assert(damaged["camps"][0]["hp"]==5)
        var damaged_scene:Node3D=Terrain.build(damaged,"",side)
        assert(int(damaged_scene.get_node(name).get_meta("visual_damage"))==1)
        assert(not damaged_scene.get_node(name).get_meta("camp_occupied_public"))
        damaged_scene.free()
        var next:Dictionary=Session.end_turn(damaged)["state"]
        next=Session.end_turn(next)["state"]
        var second:Dictionary=Session.attack_camp(next,"attacker",cell)
        assert(second["valid"] and second["destroyed"])
        var destroyed:Node3D=Terrain.build(second["state"],"",side)
        assert(destroyed.get_meta("render_stats")["camps"]==0)
        assert(destroyed.get_node_or_null(name)==null)
        assert(destroyed.find_child("Unidad3D_overhead",true,false)!=null)
        destroyed.free()
        var restored:Dictionary=Codec.decode(Codec.encode(before))
        assert(restored==before)
        var restored_scene:Node3D=Terrain.build(restored,"",1-side)
        var restored_model:Node3D=restored_scene.get_node(name)
        assert(int(restored_model.get_meta("visual_damage"))==0)
        assert(restored_model.get_meta("camp_visual_footprint")==footprint)
        assert(not restored_model.get_meta("camp_occupied_public"))
        restored_scene.free()
        assert(state==before)
    print("PASS camp native lifecycle: both factions, air layer, ground occupancy, damage, removal and restore")


# Visual-only controller receives real authoritative results and an
# existing public model snapshot. It is not yet wired to the shared 3D
# order controller, which has a separate concurrent reservation.
func _check_native_actions(map:Array)->void:
    var cell:=Vector2i(3,2)
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var state:Dictionary=Session.start([
        Roles.make_unit("eng",0,cell,"engineer"),
        Roles.make_unit("foe",1,Vector2i(8,6),"line")
    ],map,0,true,false,true,true)
    var configured:Dictionary=Session.configure_camps(state,rules)
    assert(configured["valid"])
    state=configured["state"]
    var before:Dictionary=state.duplicate(true)
    var built:Dictionary=Session.deploy_camp(state,"eng","defensivo")
    assert(built["valid"] and state==before)
    var scene:Node3D=Terrain.build(built["state"],"",0)
    root.add_child(scene)
    var controller:Node=CampActions.new()
    scene.add_child(controller)
    var model:Node3D=scene.get_node("CampamentoTactico_defensivo_3_2")
    var deployed:Dictionary=built["state"].duplicate(true)
    assert(not controller.play_committed("deploy_camp",state,{"valid":false},0))
    assert(controller.play_committed("deploy_camp",state,built,0))
    assert(controller.active_count()==1 and model.get_meta("visual_deploy_progress")==0.0)
    controller.advance(CampActions.DEPLOY_TIME*0.5)
    assert(is_equal_approx(model.get_meta("visual_deploy_progress"),0.5))
    controller.stop()
    assert(controller.active_count()==0 and model.get_meta("visual_deploy_progress")==1.0)
    assert(not model.has_meta(CampActions.FLAG))
    # Runtime frames can arrive late on mobile. Show an intermediate
    # deployment pose before expiry, without changing explicit advance.
    assert(controller.play_committed("deploy_camp",state,built,0))
    controller._process(0.0)
    assert(model.get_meta("visual_deploy_progress")==0.0)
    controller._process(CampActions.DEPLOY_TIME+0.1)
    assert(controller.active_count()==1)
    assert(is_equal_approx(model.get_meta("visual_deploy_progress"),0.5))
    controller._process(CampActions.DEPLOY_TIME+0.1)
    assert(controller.active_count()==0 and model.get_meta("visual_deploy_progress")==1.0)
    assert(not model.has_meta(CampActions.FLAG))
    assert(built["state"]==deployed and Codec.decode(Codec.encode(deployed))==deployed)
    scene.free()
    # All four approved shapes have a real tactical mesh. One structural
    # attack leaves HP, another destroys it; never animate the occupant.
    for kind in ["defensivo","reconocimiento","suministros","medico"]:
        for lethal in [false,true]:
            var target:=Vector2i(4,2)
            var start:Dictionary=Session.start([
                Roles.make_unit("attacker",0,Vector2i(3,2),"line"),
                Roles.make_unit("occupant",1,target,"line")
            ],map,0,true)
            start["camps"]=[{"kind":kind,"owner":1,"pos":target,
                "hp":1 if lethal else 7,"max_hp":7,"vision":2 if kind=="reconocimiento" else 0}]
            start=Visibility.update_exploration(start)
            var old_scene:Node3D=Terrain.build(start,"",0)
            var captured:Dictionary=CampActions.capture_public_target(old_scene,start,target,0)
            assert(not captured.is_empty() and captured["viewer"]==0)
            assert(CampActions.capture_public_target(old_scene,start,target,1).is_empty())
            var hit:Dictionary=Session.attack_camp(start,"attacker",target)
            assert(hit["valid"] and hit["destroyed"]==lethal)
            old_scene.free() # Snapshot survives the normal scene rebuild.
            var next:Node3D=Terrain.build(hit["state"],"",0)
            root.add_child(next)
            var fx:Node=CampActions.new()
            next.add_child(fx)
            var exact:Dictionary=hit["state"].duplicate(true)
            assert(not fx.play_committed("attack_camp",start,hit,0,{}))
            # A stale receipt cannot cross hotseat/viewer changes, even
            # for a destroyed camp with no model in the rebuilt scene.
            var wrong_viewer:Dictionary=captured.duplicate(true)
            wrong_viewer["viewer"]=1
            assert(not fx.play_committed("attack_camp",start,hit,0,wrong_viewer))
            assert(not fx.play_committed("attack_camp",start,hit,1,captured))
            var cells:Dictionary=next.get_meta("public_cells")
            var public_tile:Dictionary=cells[target].duplicate(true)
            cells[target]["visible"]=false
            assert(not fx.play_committed("attack_camp",start,hit,0,captured))
            cells[target]=public_tile
            assert(fx.active_count()==0 and fx.get_child_count()==0)
            var forged:Dictionary=hit.duplicate(true)
            forged["damage"]+=1
            assert(not fx.play_committed("attack_camp",start,forged,0,captured))
            assert(fx.play_committed("attack_camp",start,hit,0,captured))
            assert(fx.active_count()==1 and fx.get_child_count()==1)
            var effect:Node3D=fx.get_child(0)
            assert(effect.get_meta("visual_only") and effect.get_meta("structural_damage")==hit["damage"])
            assert(effect.get_meta("destroyed")==lethal)
            assert(effect.get_child_count()==2)
            assert(next.get_node_or_null("CampamentoTactico_%s_4_2" % kind)==null if lethal else next.get_node_or_null("CampamentoTactico_%s_4_2" % kind)!=null)
            assert(next.get_node_or_null("Unidad3D_occupant")!=null)
            fx.advance(0.25)
            assert(effect.get_node("Humo").visible)
            fx.advance(CampActions.DESTROY_TIME+0.1)
            assert(fx.active_count()==0 and fx.get_child_count()==0)
            # A slow first render step must show both flash and smoke,
            # for surviving and destroyed camps; a second step expires.
            assert(fx.play_committed("attack_camp",start,hit,0,captured))
            var duration:float=CampActions.DESTROY_TIME if lethal else CampActions.HIT_TIME
            fx._process(duration+0.1)
            assert(fx.active_count()==1 and fx.get_child_count()==1)
            var delayed:Node3D=fx.get_child(0)
            assert(delayed.get_node("Destello").visible and delayed.get_node("Humo").visible)
            fx._process(duration+0.1)
            assert(fx.active_count()==0 and fx.get_child_count()==0)
            assert(hit["state"]==exact and exact["units"][1]==start["units"][1])
            next.free()
    var hidden_cell:=Vector2i(7,5)
    var hidden:Dictionary=Session.start([
        Roles.make_unit("watch",0,Vector2i(1,1),"line"),
        Roles.make_unit("raider",1,Vector2i(8,5),"line")
    ],map,1,true)
    hidden["camps"]=[{"kind":"defensivo","owner":0,"pos":hidden_cell,
        "hp":1,"max_hp":7,"vision":0}]
    hidden=Visibility.update_exploration(hidden)
    var fog_scene:Node3D=Terrain.build(hidden,"",0)
    assert(CampActions.capture_public_target(fog_scene,hidden,hidden_cell,0).is_empty())
    var hidden_hit:Dictionary=Session.attack_camp(hidden,"raider",hidden_cell)
    assert(hidden_hit["valid"] and hidden_hit["destroyed"])
    fog_scene.free()
    var fog_after:Node3D=Terrain.build(hidden_hit["state"],"",0)
    root.add_child(fog_after)
    var fog_fx:Node=CampActions.new()
    fog_after.add_child(fog_fx)
    assert(not fog_fx.play_committed("attack_camp",hidden,hidden_hit,0,{"cell":hidden_cell}))
    assert(fog_fx.active_count()==0 and fog_fx.get_child_count()==0)
    fog_after.free()
    # Three real targets in one scene exercise eviction without allocating
    # any additional persistent meshes or leaving detached active effects.
    var fleet:Dictionary=Session.start([
        Roles.make_unit("a",0,Vector2i(3,3),"line"),
        Roles.make_unit("b",0,Vector2i(5,3),"line"),
        Roles.make_unit("c",0,Vector2i(7,3),"line"),
        Roles.make_unit("foe",1,Vector2i(9,6),"line")
    ],map,0,false)
    var targets:Array[Vector2i]=[Vector2i(3,2),Vector2i(5,2),Vector2i(7,2)]
    fleet["camps"]=[]
    for target in targets:
        fleet["camps"].append({"kind":"defensivo","owner":1,"pos":target,
            "hp":7,"max_hp":7,"vision":0})
    var initial:Node3D=Terrain.build(fleet,"",0)
    var captures:Array=[]
    var histories:Array=[]
    var hits:Array=[]
    for i in range(targets.size()):
        captures.append(CampActions.capture_public_target(initial,fleet,targets[i],0))
        histories.append(fleet)
        var hit:Dictionary=Session.attack_camp(fleet,["a","b","c"][i],targets[i])
        assert(hit["valid"] and not hit["destroyed"])
        hits.append(hit)
        fleet=hit["state"]
    initial.free()
    var final_scene:Node3D=Terrain.build(fleet,"",0)
    root.add_child(final_scene)
    var bounded:Node=CampActions.new()
    final_scene.add_child(bounded)
    var final_state:Dictionary=fleet.duplicate(true)
    for i in range(targets.size()):
        assert(bounded.play_committed("attack_camp",histories[i],hits[i],0,captures[i]))
        assert(bounded.active_count()==mini(i+1,CampActions.MAX_ACTIVE))
        assert(bounded.get_child_count()==bounded.active_count())
    assert(final_scene.get_meta("render_stats")["camps"]==3)
    bounded.stop()
    assert(bounded.active_count()==0 and bounded.get_child_count()==0)
    assert(fleet==final_state)
    final_scene.free()
    print("PASS camp slow first frame: deployment and eight structural impacts retain visible phase then expire")
    print("PASS camp native actions: actual deployment, eleven structural hits, expiry, budget and hidden targets")


# Independent pixel evidence from the real battle terrain and approved
# camp mesh. The post-attack state is identical for all four frames.
# This tests the isolated visual controller, not the live order bridge.
func _action_frame(view:SubViewport)->Image:
    for frame in range(5):
        await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    assert(image!=null and not image.is_empty())
    return image

func _action_pixels(a:Image,b:Image,center:Vector2i)->int:
    assert(a.get_size()==b.get_size())
    var count:int=0
    for y in range(maxi(0,center.y-75),mini(a.get_height(),center.y+76)):
        for x in range(maxi(0,center.x-75),mini(a.get_width(),center.x+76)):
            var before:Color=a.get_pixel(x,y)
            var after:Color=b.get_pixel(x,y)
            if maxf(absf(before.r-after.r),maxf(absf(before.g-after.g),absf(before.b-after.b)))>0.09:
                count+=1
    return count

func _check_native_action_pixels(map:Array)->void:
    if DisplayServer.get_name()=="headless":
        return
    var target:=Vector2i(4,2)
    var state:Dictionary=Session.start([
        Roles.make_unit("attacker",0,Vector2i(3,2),"line"),
        Roles.make_unit("reserve",1,Vector2i(8,6),"line")
    ],map,0,false)
    state["camps"]=[{"kind":"defensivo","owner":1,"pos":target,
        "hp":1,"max_hp":7,"vision":0}]
    var old_scene:Node3D=Terrain.build(state,"",0)
    var receipt:Dictionary=CampActions.capture_public_target(old_scene,state,target,0)
    assert(not receipt.is_empty())
    var hit:Dictionary=Session.attack_camp(state,"attacker",target)
    assert(hit["valid"] and hit["destroyed"])
    old_scene.free()
    var after:Dictionary=hit["state"].duplicate(true)
    var scene:Node3D=Terrain.build(after,"",0)
    var holder:=SubViewportContainer.new()
    holder.size=Vector2(640,400)
    root.add_child(holder)
    var view:=SubViewport.new()
    view.size=Vector2i(640,400)
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    holder.add_child(view)
    view.add_child(scene)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=4.8
    view.add_child(camera)
    var focus:Vector3=receipt["position"]+Vector3(0.0,0.18,0.0)
    camera.position=focus+Vector3(4.0,5.0,6.0)
    camera.look_at(focus,Vector3.UP)
    camera.current=true
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-55,24,0)
    sun.light_energy=1.5
    view.add_child(sun)
    var fx:Node=CampActions.new()
    scene.add_child(fx)
    var baseline:Image=await _action_frame(view)
    assert(fx.play_committed("attack_camp",state,hit,0,receipt))
    fx.set_process(false)
    var flash:Image=await _action_frame(view)
    fx.advance(CampActions.DESTROY_TIME*0.42)
    fx.set_process(false)
    var smoke:Image=await _action_frame(view)
    fx.stop()
    var clean:Image=await _action_frame(view)
    var center:=Vector2i(camera.unproject_position(focus))
    var flash_pixels:int=_action_pixels(baseline,flash,center)
    var smoke_pixels:int=_action_pixels(baseline,smoke,center)
    assert(flash_pixels>3 and smoke_pixels>3,
        "Structural visual pixels: flash=%d smoke=%d" % [flash_pixels,smoke_pixels])
    assert(fx.active_count()==0 and fx.get_child_count()==0)
    assert(scene.get_node_or_null("CampamentoTactico_defensivo_4_2")==null)
    assert(hit["state"]==after and Codec.decode(Codec.encode(after))==after)
    for frame in [{"name":"baseline","image":baseline},{"name":"flash","image":flash},
        {"name":"smoke","image":smoke},{"name":"clean","image":clean}]:
        assert(frame["image"].save_png("res://artifacts/tarvoka_camp_action_%s.png" % frame["name"])==OK)
    print("PASS camp native impact pixels: flash=%d smoke=%d; four real viewport frames" % [flash_pixels,smoke_pixels])
    holder.free()
    await process_frame

# Exercise the actual board command signal and the same quote bridge
# used by the shared map. Rebuild a real public scene between confirmation
# and playback. No second simulation is performed by the visual bridge.
func _check_confirmed_playback(map:Array)->void:
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var board:Control=Board.new()
    board.autosave_enabled=false
    board.ai_enabled=false
    root.add_child(board)
    board.require_order_confirmation=true
    board.set_process(false)
    var events:Array[Dictionary]=[]
    var listener:Callable=func(event:Dictionary): events.append(event)
    board.tactical_action_committed.connect(listener)
    for side in [0,1]:
        var build_cell:=Vector2i(3 if side==0 else 6,2)
        var target:=build_cell+Vector2i(1 if side==0 else -1,0)
        var guard:=target+Vector2i(0,1)
        var state:Dictionary=Session.start([
            Roles.make_unit("eng",side,build_cell,"engineer"),
            Roles.make_unit("guard",side,guard,"line"),
            Roles.make_unit("enemy",1-side,Vector2i(8 if side==0 else 1,6),"line")
        ],map,side,false,false,true,true)
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        state["economy"]["credits"][side]=80
        state["camps"]=[{"kind":"defensivo","owner":1-side,"pos":target,
            "hp":1,"max_hp":7,"vision":0}]
        board.state=state.duplicate(true)
        var scene:Node3D=Terrain.build(board.state,"",side)
        var before:Dictionary=board.state.duplicate(true)
        events.clear()
        assert(Orders.select(board,"eng"))
        var intent:Dictionary=Hints.camp_intent(board.state,"eng",build_cell)
        var quote:Dictionary=Orders.request_preview(board,intent)
        assert(not quote.is_empty() and board.state==before)
        Orders.cancel_preview(board,quote)
        var cancelled:Dictionary=Playback.confirm(board,quote,scene,side)
        assert(not cancelled["committed"] and cancelled["playback"].is_empty())
        assert(events.is_empty() and board.state==before)
        quote=Orders.request_preview(board,intent)
        board.state["economy"]["credits"][side]=79
        var poor:Dictionary=board.state.duplicate(true)
        var stale:Dictionary=Playback.confirm(board,quote,scene,side)
        assert(not stale["committed"] and stale["playback"].is_empty())
        assert(events.is_empty() and board.state==poor)
        board.state=before.duplicate(true)
        quote=Orders.request_preview(board,intent)
        var expected:Dictionary=Session.deploy_camp(before,"eng","defensivo")
        assert(expected["valid"])
        var confirmed:Dictionary=Playback.confirm(board,quote,scene,side)
        assert(confirmed["committed"] and not confirmed["playback"].is_empty())
        assert(events.size()==1 and events[0]["result"]==expected)
        assert(board.state==expected["state"])
        assert(not Playback.play(board,scene,side,confirmed["playback"].duplicate()))
        scene.free()
        scene=Terrain.build(board.state,"",side)
        root.add_child(scene)
        assert(Playback.play(board,scene,side,confirmed["playback"]))
        assert(confirmed["playback"].is_empty())
        var fx:Node=scene.get_node(Playback.CONTROLLER_NAME)
        fx.set_process(false)
        assert(fx.active_count()==1)
        assert(not Playback.play(board,scene,side,confirmed["playback"]))
        fx.stop()
        var deployed:Dictionary=board.state.duplicate(true)
        assert(Orders.select(board,"guard"))
        intent=Hints.camp_intent(board.state,"guard",target)
        quote=Orders.request_preview(board,intent)
        expected=Session.attack_camp(deployed,"guard",target)
        assert(expected["valid"] and expected["destroyed"])
        confirmed=Playback.confirm(board,quote,scene,side)
        assert(confirmed["committed"] and events.size()==2)
        assert(events[1]["result"]==expected and board.state==expected["state"])
        scene.free()
        scene=Terrain.build(board.state,"",side)
        root.add_child(scene)
        var wrong:Dictionary=confirmed["playback"].duplicate()
        assert(not Playback.play(board,scene,1-side,wrong) and wrong.is_empty())
        assert(scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
        var hit_state:Dictionary=board.state
        board.state=deployed.duplicate(true)
        var outdated:Dictionary=confirmed["playback"].duplicate()
        assert(not Playback.play(board,scene,side,outdated) and outdated.is_empty())
        board.state=hit_state.duplicate(true)
        assert(board.state==hit_state and not is_same(board.state,hit_state))
        var replaced:Dictionary=confirmed["playback"].duplicate()
        assert(not Playback.play(board,scene,side,replaced) and replaced.is_empty())
        assert(scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
        board.state=hit_state
        assert(Playback.play(board,scene,side,confirmed["playback"]))
        fx=scene.get_node(Playback.CONTROLLER_NAME)
        fx.stop()
        assert(fx.active_count()==0 and events.size()==2)
        assert(board.state==expected["state"] and Codec.decode(Codec.encode(board.state))==board.state)
        assert(scene.get_node_or_null("CampamentoTactico_defensivo_%d_%d" % [target.x,target.y])==null)
        scene.free()
        # Lack of an eligible public scene must not block a legal order.
        board.state=before.duplicate(true)
        assert(Orders.select(board,"eng"))
        quote=Orders.request_preview(board,Hints.camp_intent(board.state,"eng",build_cell))
        var no_scene:Dictionary=Playback.confirm(board,quote,null,side)
        assert(no_scene["committed"] and no_scene["playback"].is_empty() and events.size()==3)
        assert(board.state==deployed)
    board.tactical_action_committed.disconnect(listener)
    board.free()
    print("PASS camp confirmed playback: both factions, exact board events, cancellation, stale receipts and scene rebuild")
    print("PASS camp human receipt identity: both factions reject equal replacement before playback")


# Detailed AI must supply the actual pre-action context to visual
# playback, not the last rendered snapshot. Fast and hidden actions
# retain identical gameplay but never receive a public visual receipt.
func _check_ai_confirmed_playback(map:Array)->void:
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var board:Control=Board.new()
    board.autosave_enabled=false
    root.add_child(board)
    board.ai_enabled=true
    board.set_process(false)
    for mode in ["hidden","visible","no_fog","fast","replaced","mode_changed"]:
        var target:=Vector2i(7,5)
        var observer:=Vector2i(1,1) if mode=="hidden" else Vector2i(7,3)
        var state:Dictionary=Session.start([
            Roles.make_unit("observer",0,observer,"line"),
            Roles.make_unit("raider",1,Vector2i(8,5),"line")
        ],map,1,mode!="no_fog",false,true)
        var configured:Dictionary=Session.configure_camps(state,rules)
        assert(configured["valid"])
        state=configured["state"]
        state["units"][1]["moved"]=true
        state["camps"]=[{"kind":"defensivo","owner":0,"pos":target,
            "hp":5,"max_hp":7,"vision":0}]
        state=Visibility.update_exploration(state)
        var initial:Dictionary=state.duplicate(true)
        var expected:Dictionary=Session.attack_camp(state,"raider",target)
        assert(expected["valid"] and expected["destroyed"])
        board.state=state
        board.ai_detailed=mode!="fast"
        var scene:Node3D=Terrain.build(state,"",0)
        var events:Array[Dictionary]=[]
        var receipts:Array[Dictionary]=[]
        var listener:Callable=func(event:Dictionary):
            events.append(event)
            receipts.append(Playback.capture_ai(board,scene,0,event))
            assert(Playback.capture_ai(board,scene,1,event).is_empty())
        board.tactical_action_committed.connect(listener)
        assert(board._begin_ai_turn() and board._advance_ai_action())
        board.tactical_action_committed.disconnect(listener)
        assert(events.size()==1 and receipts.size()==1)
        assert(events[0]["kind"]=="attack_camp")
        assert(board.state==expected["state"] and state==initial)
        var public_effect:bool=mode in ["visible","no_fog","replaced","mode_changed"]
        assert(events[0].has("camp_visual_before")==public_effect)
        var receipt:Dictionary=receipts[0]
        assert(receipt.is_empty()!=public_effect)
        if public_effect:
            assert(receipt["before"]==initial and receipt["result"]["state"]==board.state)
            assert(receipt["target"]["viewer"]==0)
            var incomplete:Dictionary=events[0].duplicate()
            incomplete.erase("camp_visual_before")
            assert(Playback.capture_ai(board,scene,0,incomplete).is_empty())
            var copied_event:Dictionary=events[0].duplicate(true)
            assert(copied_event["result"]["state"]==board.state)
            assert(not is_same(copied_event["result"]["state"],board.state))
            assert(Playback.capture_ai(board,scene,0,copied_event).is_empty())
            # The captured receipt owns its state and must not follow
            # subsequent mutations of the live board or event.
            var saved_hp:int=board.state["units"][0]["hp"]
            board.state["units"][0]["hp"]-=1
            assert(receipt["result"]["state"]["units"][0]["hp"]==saved_hp)
            board.state["units"][0]["hp"]=saved_hp
        scene.free()
        scene=Terrain.build(board.state,"",0)
        root.add_child(scene)
        var later:Dictionary=receipt.duplicate()
        var should_play:bool=mode in ["visible","no_fog"]
        if mode=="replaced":
            var actual:Dictionary=board.state
            board.state=actual.duplicate(true)
            assert(board.state==actual and not is_same(board.state,actual))
        elif mode=="mode_changed":
            board.ai_detailed=false
        assert(Playback.play(board,scene,0,receipt)==should_play)
        assert(receipt.is_empty())
        if should_play:
            var controller:Node=scene.get_node(Playback.CONTROLLER_NAME)
            assert(controller.active_count()==1 and controller.get_child(0).get_meta("destroyed"))
            controller.stop()
        else:
            assert(scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
        board._complete_ai_turn()
        assert(not Playback.play(board,scene,0,later) and later.is_empty())
        assert(board.state==Session.end_turn(expected["state"])["state"])
        assert(Codec.decode(Codec.encode(board.state))==board.state)
        scene.free()
    board.free()
    print("PASS camp AI playback receipts: visible, hidden, fast, exact prior state and stale turn rejection")
    print("PASS camp AI receipt identity: copied event, identical replacement and changed presentation mode rejected")

# Actual AI construction is a different receipt path from structural
# attacks: it has no prior camp model to capture. Mirror the established
# planner fixture, with an engineer facing a ranged threat and no move left.
func _check_ai_deployment_playback(map:Array)->void:
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var board:Control=Board.new()
    board.autosave_enabled=false
    root.add_child(board)
    board.ai_enabled=true
    board.set_process(false)
    var cell:=Vector2i(6,2)
    for mode in ["visible","hidden","no_fog","fast"]:
        var state:Dictionary=Session.start([
            Roles.make_unit("engineer",1,cell,"engineer"),
            Roles.make_unit("artillery",0,Vector2i(6,4),"artillery")
        ],map,1,mode!="no_fog",false,true,true)
        for site in state["economy"]["sites"]:
            site["owner"]=1
        state=Session.configure_camps(state,rules)["state"]
        state["units"][0]["moved"]=true
        state["units"][1]["vision"]=1 if mode=="hidden" else 3
        state=Visibility.update_exploration(state)
        var initial:Dictionary=state.duplicate(true)
        var expected:Dictionary=Session.deploy_camp(state,"engineer","defensivo")
        assert(expected["valid"])
        board.state=state
        board.ai_detailed=mode!="fast"
        var scene:Node3D=Terrain.build(state,"",0)
        var events:Array[Dictionary]=[]
        var receipts:Array[Dictionary]=[]
        var listener:Callable=func(event:Dictionary):
            events.append(event)
            receipts.append(Playback.capture_ai(board,scene,0,event))
        board.tactical_action_committed.connect(listener)
        assert(board._begin_ai_turn() and board._advance_ai_action())
        board.tactical_action_committed.disconnect(listener)
        assert(events.size()==1 and receipts.size()==1)
        assert(events[0]["kind"]=="deploy_camp" and board.state==expected["state"])
        var public_effect:bool=mode in ["visible","no_fog"]
        assert(events[0].has("camp_visual_before")==public_effect)
        var receipt:Dictionary=receipts[0]
        assert(receipt.is_empty()!=public_effect)
        scene.free()
        scene=Terrain.build(board.state,"",0)
        root.add_child(scene)
        assert(Playback.play(board,scene,0,receipt)==public_effect and receipt.is_empty())
        if public_effect:
            var controller:Node=scene.get_node(Playback.CONTROLLER_NAME)
            var model:Node3D=scene.get_node("CampamentoTactico_defensivo_6_2")
            assert(controller.active_count()==1 and model.get_meta("visual_deploy_progress")==0.0)
            controller.advance(CampActions.DEPLOY_TIME)
            assert(controller.active_count()==0 and model.get_meta("visual_deploy_progress")==1.0)
        else:
            assert(scene.get_node_or_null(Playback.CONTROLLER_NAME)==null)
        assert(state==initial and board.state==expected["state"])
        assert(Codec.decode(Codec.encode(board.state))==board.state)
        board._complete_ai_turn()
        assert(board.state==Session.end_turn(expected["state"])["state"])
        scene.free()
    board.free()
    print("PASS camp AI deployment playback: real build, hidden/fast suppression and exact service ledger")

# Render-side profile validation must agree with the classic/radar
# marker contract, not silently coerce a malformed owner or damage state.
func _check_3d_public_profiles(map:Array)->void:
    var state:Dictionary=Session.start([
        Roles.make_unit("watch",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"line")
    ],map,0,false,false,true,true)
    var rules:Dictionary={"construction":{
        "defensivo":{"cost":80,"hp":5},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":5},
        "medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var configured:Dictionary=Session.configure_camps(state,rules)
    assert(configured["valid"])
    state=configured["state"]
    state["camps"]=[
        _camp("suministros",Vector2i(3,2),0),
        _camp("medico",Vector2i(4,2),0,2),
        _camp("defensivo",Vector2i(6,3),1,3),
        _camp("reconocimiento",Vector2i(8,6),1)]
    assert(Camps.valid(state))
    var original:Dictionary=state.duplicate(true)
    for viewer in [0,1]:
        var baseline:Node3D=Terrain.build(state,"",viewer)
        assert(baseline.get_meta("render_stats")["camps"]==4)
        var cells:Dictionary=baseline.get_meta("public_cells")
        for index in range(4):
            var source:Dictionary=state["camps"][index]
            var cell:Vector2i=source["pos"]
            var name:String="CampamentoTactico_%s_%d_%d" % [source["kind"],cell.x,cell.y]
            assert(baseline.get_node_or_null(name)!=null)
            for reason in ["owner_string","hp_array","hp_above_max","profile_hp","profile_vision","extra_field"]:
                var bad:Dictionary=state.duplicate(true)
                var entry:Dictionary=bad["camps"][index]
                match reason:
                    "owner_string":
                        entry["owner"]=str(viewer)
                    "hp_array":
                        entry["hp"]=[5]
                    "hp_above_max":
                        entry["hp"]=6
                    "profile_hp":
                        entry["max_hp"]=6
                    "profile_vision":
                        entry["vision"]=3 if entry["kind"]=="reconocimiento" else 1
                    "extra_field":
                        entry["invalid"]=true
                var before:Dictionary=bad.duplicate(true)
                assert(not Camps.valid(bad))
                var parent:=Node3D.new()
                assert(Terrain._make_camps(parent,bad,cells,viewer)==3)
                assert(parent.get_node_or_null(name)==null)
                assert(parent.get_child_count()==3 and bad==before)
                parent.free()
        var invalid_policy:Dictionary=state.duplicate(true)
        invalid_policy[Camps.RULES_FIELD]=null
        var rejected:=Node3D.new()
        assert(Terrain._make_camps(rejected,invalid_policy,cells,viewer)==0)
        assert(rejected.get_child_count()==0)
        rejected.free()
        # Full scene path, not just the helper, with malformed enemy entry.
        var bad_scene:Dictionary=state.duplicate(true)
        var index:int=2 if viewer==0 else 0
        var target:Dictionary=bad_scene["camps"][index]
        target["owner"]=str(viewer)
        var target_cell:Vector2i=target["pos"]
        var name:String="CampamentoTactico_%s_%d_%d" % [target["kind"],target_cell.x,target_cell.y]
        var rendered:Node3D=Terrain.build(bad_scene,"",viewer)
        assert(rendered.get_meta("render_stats")["camps"]==3 and rendered.get_node_or_null(name)==null)
        rendered.free()
        # Legacy states with explicit camps retain the same visual models.
        var legacy:Dictionary=state.duplicate(true)
        legacy.erase(Camps.RULES_FIELD)
        var legacy_parent:=Node3D.new()
        assert(Terrain._make_camps(legacy_parent,legacy,cells,viewer)==4)
        legacy_parent.free()
        baseline.free()
    assert(state==original and Codec.decode(Codec.encode(state))==state)
    print("PASS camp 3D profile parity: 48 malformed entries, both viewers, full scene and legacy")


func _run() -> void:
    var map: Array=[]
    for y in range(8):
        var row: Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var state: Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")
    ],map,0,false,false,true,true)
    state["camps"]=[
        _camp("suministros",Vector2i(3,2),0),
        _camp("medico",Vector2i(4,2),0,2),
        _camp("defensivo",Vector2i(6,3),1,3),
        _camp("reconocimiento",Vector2i(8,6),1)
    ]
    assert(Camps.valid(state))
    var original: Dictionary=state.duplicate(true)
    var scene: Node3D=Terrain.build(state,"",0)
    assert(scene!=null and scene.get_meta("render_stats")["camps"]==4)
    var model: Node3D=scene.get_node("CampamentoTactico_suministros_3_2")
    assert(model.get_meta("camp_native_battle") and model.get_meta("camp_occupied_public"))
    # Ready-made (UnitArtShelf.gd): the finished one in every quality.
    assert(int(model.get_meta("visual_lod"))==13)
    assert(model.get_meta("visual_deploy_progress")==1.0)
    assert(model.get_meta("owner_public")==0)
    var occupied_size: Vector2=model.get_meta("camp_visual_footprint")
    assert(occupied_size.y<=Terrain.CELL*0.30+0.0001)
    var medical: Node3D=scene.get_node("CampamentoTactico_medico_4_2")
    assert(not medical.get_meta("camp_occupied_public"))
    assert(int(medical.get_meta("visual_damage"))==1)
    var footprint: Vector2=medical.get_meta("camp_visual_footprint")
    assert(footprint.x<=Terrain.CELL*0.87+0.0001 and footprint.y<=Terrain.CELL*0.87+0.0001)
    assert(scene.find_child("Unidad3D_guard",true,false)!=null)
    assert(state==original)
    if DisplayServer.get_name()!="headless":
        var holder:=SubViewportContainer.new()
        holder.size=Vector2(1024,640)
        root.add_child(holder)
        var view:=SubViewport.new()
        view.size=Vector2i(1024,640)
        view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
        holder.add_child(view)
        view.add_child(scene)
        var camera:=Camera3D.new()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=27.0
        view.add_child(camera)
        camera.position=Vector3(23,28,30)
        camera.look_at(Vector3(10.8,0.0,8.4),Vector3.UP)
        camera.current=true
        var sun:=DirectionalLight3D.new()
        sun.rotation_degrees=Vector3(-55,24,0)
        sun.light_energy=1.5
        view.add_child(sun)
        for frame in range(12):
            await process_frame
        var image: Image=view.get_texture().get_image()
        assert(image!=null and not image.is_empty())
        var colors: Dictionary={}
        for y in range(0,image.get_height(),24):
            for x in range(0,image.get_width(),24):
                colors[image.get_pixel(x,y).to_html()]=true
        assert(colors.size()>8)
        assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))==OK)
        assert(image.save_png("res://artifacts/tarvoka_native_camps_v1.png")==OK)
        holder.queue_free()
        await process_frame
    else:
        scene.free()
    var fog: Dictionary=state.duplicate(true)
    fog["fog_enabled"]=true
    fog=Visibility.update_exploration(fog)
    # A stale explored enemy tile is not proof that a camp still exists.
    fog["explored"]["0"].append(Vector2i(8,6))
    var masked: Node3D=Terrain.build(fog,"",0)
    assert(masked.get_node_or_null("CampamentoTactico_reconocimiento_8_6")==null)
    assert(masked.get_node_or_null("CampamentoTactico_suministros_3_2")!=null)
    assert(masked.get_meta("render_stats")["camps"]==2)
    masked.free()
    assert(state==original)
    _check_3d_public_profiles(map)
    _check_3d_ambiguous_cells(map)
    _check_render_lifecycle(map)
    _check_native_actions(map)
    await _check_native_action_pixels(map)
    _check_confirmed_playback(map)
    _check_ai_confirmed_playback(map)
    _check_ai_deployment_playback(map)
    print("PASS native tactical camps: approved meshes, bounded placement, occupancy, damage and fog")
    quit(0)

func _check_3d_ambiguous_cells(map:Array)->void:
    var state:Dictionary=Session.start([
        Roles.make_unit("watch",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"line")
    ],map,0)
    state["camps"]=[
        _camp("suministros",Vector2i(3,2),0),
        _camp("medico",Vector2i(4,2),0),
        _camp("defensivo",Vector2i(6,3),1),
        _camp("reconocimiento",Vector2i(8,6),1)]
    assert(Camps.valid(state))
    for viewer in [0,1]:
        var baseline:Node3D=Terrain.build(state,"",viewer)
        var cells:Dictionary=baseline.get_meta("public_cells")
        assert(baseline.get_meta("render_stats")["camps"]==4)
        for index in range(4):
            var source:Dictionary=state["camps"][index]
            var cell:Vector2i=source["pos"]
            var label:String="CampamentoTactico_%s_%d_%d" % [source["kind"],cell.x,cell.y]
            for defect in ["identical","opposite","malformed"]:
                var bad:Dictionary=state.duplicate(true)
                var sibling:Dictionary=source.duplicate(true)
                if defect=="opposite":
                    sibling["owner"]=1-source["owner"]
                elif defect=="malformed":
                    sibling["hp"]="5"
                bad["camps"].append(sibling)
                var before:Dictionary=bad.duplicate(true)
                var parent:=Node3D.new()
                assert(Terrain._make_camps(parent,bad,cells,viewer)==3)
                assert(parent.get_child_count()==3 and parent.get_node_or_null(label)==null)
                assert(bad==before)
                parent.free()
                if index==3 and defect=="opposite":
                    var rendered:Node3D=Terrain.build(bad,"",viewer)
                    assert(rendered.get_meta("render_stats")["camps"]==3 and rendered.get_node_or_null(label)==null)
                    rendered.free()
        baseline.free()
    print("PASS camp ambiguous 3D cells: 24 duplicate cases, both viewers and full scene")
