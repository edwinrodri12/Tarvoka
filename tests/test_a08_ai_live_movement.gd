extends SceneTree
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Frame=preload("res://tests/A08LiveFrameCapture.gd")
var checks:int=0
var failures:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A08 AI live movement: "+label)

func frame(view:Control,label:String) -> Image:
    Frame.freeze(view)
    var viewport:=view.get("preview") as SubViewport
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var img:Image=viewport.get_texture().get_image()
    check(img!=null and not img.is_empty() and img.get_size()==Vector2i(900,650),"real framebuffer "+label)
    if img!=null and not img.is_empty():
        var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-ai-live")
        DirAccess.make_dir_recursive_absolute(folder)
        check(img.save_png(folder+"/"+label+".png")==OK,"saved framebuffer "+label)
    return img

func changed_pixels(a:Image,b:Image) -> int:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return 0
    var changed:int=0
    for y in range(0,a.get_height(),2):
        for x in range(0,a.get_width(),2):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>0.05:
                changed+=1
    return changed

func _run() -> void:
    root.size=Vector2i(1152,648)
    for mode in ["visible","first_turn","fast","replaced","mutated","reopen","hidden_origin"]:
        var tiles:Array=[]
        for y in range(8):
            var row:Array=[]
            for x in range(10):
                row.append("plain")
            tiles.append(row)
        var observer:Dictionary=Roles.make_unit("observer",0,Vector2i(6,3),"line")
        if mode=="hidden_origin":
            observer["vision"]=3
        var origin:=Vector2i(2,3)
        var bomber:Dictionary=Roles.make_unit("A08-enemy",1,origin,"bomber")
        var before:Dictionary=Session.start([observer,bomber],tiles,0 if mode=="first_turn" else 1,mode=="hidden_origin")
        var ai_before:Dictionary=Session.end_turn(before).get("state",{}) if mode=="first_turn" else before
        var expected:Dictionary=AI.step(ai_before)
        check(expected.get("valid",false) and expected.get("action")=="move" and expected.get("unit_id")=="A08-enemy","actual AI move "+mode)
        if expected.get("action")!="move":
            continue
        var target:Vector2i=expected["destination"]
        check(target==Vector2i(3,3),"actual straight endpoint "+mode)
        check(expected["state"]==Session.move(ai_before,"A08-enemy",target).get("state",{}),"independent authority "+mode)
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
            check(false,"real map open "+mode)
            view.free()
            board.free()
            continue
        if mode=="first_turn":
            board.finish_turn()
        else:
            check(bool(board.call("_begin_ai_turn")),"real AI begins "+mode)
        if mode=="fast":
            check(bool(board.call("_advance_ai_action")),"fast AI move")
        else:
            board.call("_process",0.0)
            check(is_equal_approx(float(board.get("_ai_delay")),Board.AI_PRESENTATION_INTERVAL),"observable slot "+mode)
        check(board.state==expected["state"],"committed state "+mode)
        var receipt:Dictionary=view.get("_a08_move_receipt")
        check(receipt.is_empty()==(mode in ["fast","hidden_origin"]),"receipt gate "+mode)
        if mode=="replaced":
            board.state=board.state.duplicate(true)
        elif mode=="mutated":
            board.state["_test_nonce"]=1
        elif mode=="reopen":
            view.close_view(false)
            check(view.open_from_board(board),"reopen drops prior move")
        var authority:Dictionary=board.state.duplicate(true)
        view.sync_live_battle(301)
        var scene:=view.get("_scene") as Node3D
        var actions:=scene.get_node_or_null("A08_AccionesBatalla") as Terrain.BomberActions
        var model:=scene.get_node_or_null("Unidad3D_A08-enemy") as Node3D
        check(Art.has_model(model),"actual model at public destination "+mode)
        var positive:bool=mode in ["visible","first_turn"]
        check(actions!=null and actions.active()==positive,"flight only for exact public receipt "+mode)
        if actions!=null and model!=null:
            actions.set_process(false)
            var cells:Dictionary=view.get("_cells")
            var dest_world:Vector3=Terrain.world_at(target)+Vector3(0,Terrain.height_at(cells,target)+2.45,0)
            if positive:
                var start_world:Vector3=model.position
                var rest_yaw:float=model.rotation.y
                check(is_equal_approx(start_world.x,Terrain.world_at(origin).x),"flight starts at actual prior cell")
                check(model.get_meta("cell")==target and model.has_meta("tarvoka_a08_live_action"),"visual interpolation does not change identity")
                check(not actions.play_observed_move("A08-enemy",origin,target,start_world,Vector2i.RIGHT),"active duplicate rejected")
                if mode=="visible":
                    var holder:=view.get("holder") as SubViewportContainer
                    var viewport:=view.get("preview") as SubViewport
                    var camera:=view.get("camera") as Camera3D
                    holder.stretch=false
                    await process_frame
                    await process_frame
                    viewport.size=Vector2i(900,650)
                    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
                    var focus:Vector3=(start_world+dest_world)*0.5
                    camera.size=7.0
                    camera.position=focus+Vector3(4.0,5.8,4.0)
                    camera.look_at(focus)
                    var initial:Image=await frame(view,"flight-start")
                    actions.advance(Terrain.BomberActions.AI_MOVE_TIME*0.5)
                    var halfway:Image=await frame(view,"flight-mid")
                    check(changed_pixels(initial,halfway)>30,"actual native flight pixels change")
                else:
                    actions.advance(Terrain.BomberActions.AI_MOVE_TIME*0.5)
                check(model.position.x>start_world.x and model.position.x<dest_world.x and model.position.y>2.0,"actual midflight pose")
                var heading:float=-PI*0.5
                check(absf(angle_difference(model.rotation.y,heading))<0.01,"cruise faces public destination")
                actions.advance(Terrain.BomberActions.AI_MOVE_TIME*0.45)
                check(actions.active() and absf(angle_difference(model.rotation.y,rest_yaw))<0.15,"arrival eases to rest before completion")
                actions.advance(Terrain.BomberActions.AI_MOVE_TIME*0.05+0.005)
                check(absf(angle_difference(model.rotation.y,rest_yaw))<0.001,"no final heading snap")
                check(not actions.active() and not model.has_meta("tarvoka_a08_live_action"),"flight completes")
                check(Terrain.BomberActions.AI_MOVE_TIME<Board.AI_PRESENTATION_INTERVAL,"flight fits board cadence")
                if mode=="visible":
                    await frame(view,"flight-end")
                board.call("_process",Board.AI_PRESENTATION_INTERVAL-0.01)
                check(board.state==authority,"no extra AI order before fixed interval")
            check(model.position.is_equal_approx(dest_world),"exact authoritative destination "+mode)
        check((view.get("_a08_move_receipt") as Dictionary).is_empty(),"receipt consumed once "+mode)
        check(board.state==authority,"presentation read only "+mode)
        view.close_view(false)
        check(not board.is_connected("tactical_action_committed",Callable(view,"_record_a08_ai_attack")),"observer disconnected")
        view.free()
        board.free()
        await process_frame
    if failures==0:
        print("PASS A08 AI LIVE MOVEMENT: ",checks," checks")
    quit(0 if failures==0 else 1)
