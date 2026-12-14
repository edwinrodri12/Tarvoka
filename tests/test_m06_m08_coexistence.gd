extends SceneTree
# Joint integration fixture only. Uses actual confirmed orders, never modifies
# balance or attempts to replace either role's presentation controller.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("M06/M08 coexistence: "+message)
func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows
func hp(state:Dictionary,id:String)->int:
    for unit in state["units"]:
        if unit["id"]==id:
            return int(unit["hp"])
    return -1
func live(view:Control)->Node3D:
    return view.get("_scene") as Node3D
func freeze(view:Control)->void:
    for path in ["M06_AccionesBatalla","M08_AccionesBatalla"]:
        var d:Node=live(view).get_node_or_null(path)
        if d!=null:
            d.set_process(false)
func capture(view:Control,board:Control,label:String)->void:
    var frozen:Dictionary=board.state.duplicate(true)
    freeze(view)
    var viewport:SubViewport=view.get("preview")
    var holder:SubViewportContainer=view.get("holder")
    var cam:Camera3D=view.get("camera")
    var old_stretch:bool=holder.stretch
    var old_size:Vector2i=viewport.size
    var old_mode:int=viewport.render_target_update_mode
    var old_transform:Transform3D=cam.transform
    var old_camera:float=cam.size
    holder.stretch=false
    await process_frame
    viewport.size=Vector2i(900,650)
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    var focus:Vector3=Terrain.world_at(Vector2i(2,2))+Vector3(Terrain.CELL*0.5,0,0)
    cam.size=5.0
    cam.position=focus+Vector3(4,5,4)
    cam.look_at(focus)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var img:Image=viewport.get_texture().get_image()
    check(img!=null and not img.is_empty() and img.get_size()==Vector2i(900,650),"framebuffer "+label)
    if img!=null and not img.is_empty():
        check(img.save_png("res://build/qa/m06-m08/"+label+".png")==OK,"save "+label)
    cam.transform=old_transform
    cam.size=old_camera
    viewport.render_target_update_mode=old_mode
    holder.stretch=old_stretch
    if old_stretch:
        view.call_deferred("_sync_viewport_size")
    else:
        viewport.size=old_size
    check(board.state==frozen,"read-only framebuffer")
func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m06-m08")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence folder")
    var board:Control=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var view:Control=View.new()
    root.add_child(view)
    var signals:Array=[]
    var listener:Callable=func(event:Dictionary):signals.append(event)
    board.connect("tactical_action_committed",listener)
    var cases:Array=[]
    for role in ["submarine","usv"]:
        for weak in [false,true]:
            var target_role:String="usv" if role=="submarine" else "submarine"
            var label:String=role+("_weak" if weak else "_full")
            var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),role)
            var b:Dictionary=Roles.make_unit("b",1,Vector2i(3,2),target_role)
            if weak:
                b["hp"]=1
            var own:Dictionary=Roles.make_unit("own",0,Vector2i(1,5),"patrol")
            var remote:Dictionary=Roles.make_unit("remote",1,Vector2i(9,7),"patrol")
            var baseline:Dictionary=Session.start([a,b,own,remote],water(),0,true)
            var expected:Dictionary=Session.attack(baseline,"a","b")
            check(expected.get("valid",false),"independent legal exchange "+label)
            if not expected.get("valid",false):
                continue
            board.state=baseline.duplicate(true)
            board.selected_id=""
            signals.clear()
            await process_frame
            check(view.open_from_board(board),"open "+label)
            check(not live(view).has_node("Unidad3D_remote"),"fog "+label)
            check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"preview "+label)
            check(board.state==baseline and signals.is_empty(),"no preview side effects")
            view.call("_cancel_3d_order")
            check(view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"confirm "+label)
            check(board.state==expected["state"] and signals.size()==1,"single authoritative commit "+label)
            freeze(view)
            var sub_id:String="a" if role=="submarine" else "b"
            var usv_id:String="b" if role=="submarine" else "a"
            var sub_dead:bool=hp(board.state,sub_id)==0
            var usv_dead:bool=hp(board.state,usv_id)==0
            var sub_name:String="EfectoHundimientoM06_"+sub_id
            var usv_name:String="EfectoRetiroM08_"+usv_id
            var sub_effect:Node3D=live(view).get_node_or_null(sub_name)
            var usv_effect:Node3D=live(view).get_node_or_null(usv_name)
            check(is_instance_valid(sub_effect)==sub_dead,"submarine defeat only if authoritative")
            check(is_instance_valid(usv_effect)==usv_dead,"drone retirement only if authoritative")
            check(live(view).has_node("Unidad3D_"+sub_id)==not sub_dead,"submarine actor occupancy")
            check(live(view).has_node("Unidad3D_"+usv_id)==not usv_dead,"drone actor occupancy")
            var ids:Dictionary={}
            for node in [sub_effect,usv_effect]:
                if is_instance_valid(node):
                    ids[str(node.name)]=node.get_instance_id()
            check(ids.size()==int(sub_dead)+int(usv_dead),"exclusive retirement ownership")
            var sub_driver:Node=live(view).get_node_or_null("M06_AccionesBatalla")
            var usv_driver:Node=live(view).get_node_or_null("M08_AccionesBatalla")
            if sub_driver!=null:
                sub_driver.advance(0.30)
            if usv_driver!=null:
                usv_driver._process(0.30)
            await capture(view,board,label)
            view.call("_refresh_from_board")
            freeze(view)
            for name in ids:
                var carried:Node=live(view).get_node_or_null(name)
                check(is_instance_valid(carried) and carried.get_instance_id()==ids[name],"same retirement across refresh "+name)
            sub_driver=live(view).get_node_or_null("M06_AccionesBatalla")
            usv_driver=live(view).get_node_or_null("M08_AccionesBatalla")
            if sub_driver!=null:
                sub_driver.advance(5.0)
                sub_driver.advance(5.0)
            if usv_driver!=null:
                usv_driver._process(5.0)
            await process_frame
            for name in ids:
                check(not live(view).has_node(name),"cleanup "+name)
            check(board.state==expected["state"] and signals.size()==1,"playback read-only")
            cases.append({"case":label,"submarine_hp":hp(board.state,sub_id),"usv_hp":hp(board.state,usv_id),"commits":signals.size()})
            view.close_view()
            check(not board.is_connected("tactical_action_committed",view._record_m06_ai_action) and not board.is_connected("tactical_action_committed",view._record_m08_ai_action),"both listeners released")
    check(cases.size()==4,"four exchanges")
    var report:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if report!=null:
        report.store_string(JSON.stringify({"source_commit":OS.get_environment("GITHUB_SHA"),"cases":cases,"failures":failures,"release_approved":false},"  "))
        report.close()
    else:
        check(false,"receipt")
    board.disconnect("tactical_action_committed",listener)
    view.free()
    board.free()
    if failures==0:
        print("PASS M06 M08 coexistence: real orders, independent retirement and refresh")
    quit(0 if failures==0 else 1)
