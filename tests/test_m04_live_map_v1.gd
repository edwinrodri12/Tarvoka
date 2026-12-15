extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Bridge=preload("res://scripts/ui/M04BattleReceiptsV1.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M04 live: "+label)
func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows
func live_scene(view:Control)->Node3D:
    return view.get("_scene") as Node3D
func driver(view:Control)->Node:
    var d:Node=live_scene(view).get_node_or_null(Bridge.DRIVER)
    check(d!=null,"public driver present")
    if d!=null:
        d.set_process(false)
    return d
func idle(view:Control)->bool:
    var d:=live_scene(view).get_node_or_null(Bridge.DRIVER)
    return d==null or (d.get("_active").is_empty() and d.get("_retired").is_empty() and d.get("_fires").is_empty())

func capture_live(view:Control,board:Control,label:String,focus:Vector3)->Image:
    var frozen:Dictionary=board.state.duplicate(true)
    # Playback._refresh() may re-enable _process after a manual step.
    # Freeze exactly the chosen phase before waiting for GPU readback.
    var playback:Node=live_scene(view).get_node(Bridge.DRIVER)
    playback.set_process(false)
    var channels:Dictionary={}
    for key in ["_active","_retired","_fires"]:
        channels[key]=playback.get(key).duplicate(true)
    var viewport:SubViewport=view.get("preview") as SubViewport
    var holder:SubViewportContainer=view.get("holder") as SubViewportContainer
    var cam:Camera3D=view.get("camera") as Camera3D
    var rest_stretch:bool=holder.stretch
    var rest_shrink:int=holder.stretch_shrink
    var rest_viewport:Vector2i=viewport.size
    var rest_update:int=viewport.render_target_update_mode
    var rest_transform:Transform3D=cam.transform
    var rest_size:float=cam.size
    holder.stretch=false
    await process_frame
    await process_frame
    viewport.size=Vector2i(900,650)
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    cam.size=5.0
    cam.position=focus+Vector3(4.0,5.0,4.0)
    cam.look_at(focus)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=viewport.get_texture().get_image()
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m04-live")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"live raster directory")
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"actual live framebuffer "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(folder+"/"+label+".png")==OK,"actual live capture "+label)
    cam.transform=rest_transform
    cam.size=rest_size
    viewport.render_target_update_mode=rest_update
    holder.stretch_shrink=rest_shrink
    holder.stretch=rest_stretch
    if rest_stretch:
        view.call_deferred("_sync_viewport_size")
    else:
        viewport.size=rest_viewport
    check(board.state==frozen,"live raster read-only "+label)
    for key in channels:
        check(playback.get(key)==channels[key],"readback preserves chosen animation phase "+label+" "+key)
    return image

func raster_change(a:Image,b:Image)->int:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return 0
    var changed:int=0
    for y in range(0,a.get_height(),3):
        for x in range(0,a.get_width(),3):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>0.05:
                changed+=1
    return changed

func _run()->void:
    var board:Control=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var view:Control=View.new()
    root.add_child(view)
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"frigate")
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(4,2),"frigate")
    b["hp"]=1
    var reserve:Dictionary=Roles.make_unit("reserve",0,Vector2i(1,5),"patrol")
    var remote:Dictionary=Roles.make_unit("remote",1,Vector2i(9,7),"frigate")
    var baseline:Dictionary=Session.start([a,b,reserve,remote],water(),0,true)
    board.state=baseline.duplicate(true)
    board.selected_id=""
    await process_frame
    check(view.open_from_board(board),"actual live map")
    check(not live_scene(view).has_node("Unidad3D_remote"),"hidden contact excluded")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"real preview")
    check(board.state==baseline and idle(view),"preview creates no effects")
    view.call("_cancel_3d_order")
    check(board.state==baseline and idle(view),"cancel has no effects")
    check(view.tap_battle_cell(Vector2i(3,2)),"new quote")
    board.selected_id=""
    view.call("_confirm_3d_order")
    check(board.state==baseline and idle(view),"stale quote rejected")
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    check(expected.get("valid",false),"independent engine movement")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"actual live confirmation")
    var d:Node=driver(view)
    if d==null:
        view.free()
        board.free()
        quit(1)
        return
    var m:=live_scene(view).get_node("Unidad3D_a") as Node3D
    check(board.state==expected["state"] and d.get("_active").size()==1,"one authoritative move and active wake")
    check(m.get_node("Wake").visible and is_equal_approx(m.position.x,2*Terrain.CELL),"actual origin")
    d._process(.3)
    var focus:Vector3=Terrain.world_at(Vector2i(3,2))
    var sailing:Image=await capture_live(view,board,"live-move",focus)
    d._process(5.0)
    check(is_equal_approx(m.position.x,3*Terrain.CELL) and not m.get_node("Wake").visible,"navigation settles")
    var settled:Image=await capture_live(view,board,"live-settled",focus)
    check(raster_change(sailing,settled)>12,"actual same-camera navigation raster")
    var combat:Dictionary=Session.attack(board.state,"a","b")
    check(combat.get("valid",false),"independent engine attack")
    check(view.tap_battle_cell(Vector2i(4,2)) and view.tap_battle_cell(Vector2i(4,2)),"actual live attack")
    check(board.state==combat["state"],"one authoritative combat")
    d=driver(view)
    var retired:=live_scene(view).get_node_or_null("EfectoHundimientoM04_b") as Node3D
    check(retired!=null and not live_scene(view).has_node("Unidad3D_b"),"defeated frigate not selectable")
    check(live_scene(view).has_node("Unidad3D_a/Buque/M04_DestelloConfirmado"),"confirmed outgoing effect")
    if d!=null and retired!=null:
        var retired_id:int=retired.get_instance_id()
        d._process(.4)
        var ship:=retired.get_node("Buque") as Node3D
        check(ship.position.y<0 and ship.position.y>-1.65 and not retired.get_node("Buque/Impact").visible,"confirmed sinking")
        await capture_live(view,board,"live-sinking",focus)
        var before:Transform3D=ship.transform
        view.call("_refresh_from_board")
        d=driver(view)
        retired=live_scene(view).get_node_or_null("EfectoHundimientoM04_b") as Node3D
        check(retired!=null and retired.get_instance_id()==retired_id and (retired.get_node("Buque") as Node3D).transform.is_equal_approx(before),"same retirement node and phase after refresh")
        if d!=null and retired!=null:
            d._process(5.0)
            check(retired.is_queued_for_deletion(),"effect expires")
            await process_frame
            check(not live_scene(view).has_node("EfectoHundimientoM04_b"),"expired effect removed")
    view.close_view()
    check(not board.is_connected("tactical_action_committed",view._record_m04_ai_action),"live signal disconnected")
    for mode in ["detailed","fast","disabled","stale"]:
        var own:Dictionary=Roles.make_unit("own",0,Vector2i(2,3),"frigate")
        own["hp"]=1
        var enemy:Dictionary=Roles.make_unit("enemy",1,Vector2i(3,3),"frigate")
        var spare:Dictionary=Roles.make_unit("spare",0,Vector2i(1,6),"corvette")
        var enemy_spare:Dictionary=Roles.make_unit("enemy-spare",1,Vector2i(9,7),"patrol")
        var initial:Dictionary=Session.start([own,enemy,spare,enemy_spare],water(),1)
        var reference:Dictionary=AI.step(initial)
        check(reference.get("valid",false) and reference.get("action")=="attack" and reference.get("attacker_id")=="enemy","deterministic AI fixture %s (valid=%s action=%s attacker=%s)"%[mode,str(reference.get("valid")),str(reference.get("action")),str(reference.get("attacker_id"))])
        if not reference.get("valid",false) or reference.get("action")!="attack" or reference.get("attacker_id")!="enemy":
            continue
        board.state=initial.duplicate(true)
        board.selected_id=""
        board.ai_enabled=true
        board.ai_detailed=mode!="fast"
        check(view.open_from_board(board),"live AI map "+mode)
        check(board.call("_begin_ai_turn") and board.call("_advance_ai_action"),"real AI commit "+mode)
        check(board.state==reference["state"],"AI authoritative equality "+mode)
        var receipt:Dictionary=view.get("_m04_ai_receipt")
        check(receipt.is_empty()==(mode=="fast"),"detailed receipt only "+mode)
        if mode=="disabled":
            board.ai_detailed=false
        elif mode=="stale":
            board.state=board.state.duplicate(true)
        view.sync_live_battle(100)
        var active:=live_scene(view).get_node_or_null("EfectoHundimientoM04_own") as Node3D
        check(is_instance_valid(active)==(mode=="detailed"),"detailed presentation policy "+mode)
        check(board.state==reference["state"],"playback read-only "+mode)
        if mode=="detailed" and is_instance_valid(active):
            d=driver(view)
            if d!=null:
                d._process(.3)
                await capture_live(view,board,"live-ai-sinking",Terrain.world_at(Vector2i(2,3)))
        view.close_view()
        board.call("_reset_ai_presentation")
    view.free()
    board.free()
    if failures==0:
        print("PASS M04 live map: real player confirmation, cancel, movement, sinking continuity and detailed AI policy")
    quit(0 if failures==0 else 1)
