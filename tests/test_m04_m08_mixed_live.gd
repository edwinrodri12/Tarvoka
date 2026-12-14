extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Bridge=preload("res://scripts/ui/M04BattleReceiptsV1.gd")
const Drone=preload("res://scripts/ui/M08BattleReceiptsV1.gd")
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
    var drone:Node=live_scene(view).get_node(Drone.DRIVER)
    playback.set_process(false)
    drone.set_process(false)
    var channels:Dictionary={}
    for key in ["_active","_retired","_fires"]:
        channels[key]=playback.get(key).duplicate(true)
    var drone_channels:Dictionary={}
    for key in ["_active","_retired"]:
        drone_channels[key]=drone.get(key).duplicate(true)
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
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m04-mixed")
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
    for key in drone_channels:
        check(drone.get(key)==drone_channels[key],"M08 phase preserved "+label+" "+key)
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
    for mode in ["double_retire","survivor","return_fire"]:
        var actor_role:String="frigate" if mode=="return_fire" else "usv"
        var target_role:String="usv" if mode=="return_fire" else "frigate"
        var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),actor_role)
        var b:Dictionary=Roles.make_unit("b",1,Vector2i(3,2),target_role)
        if mode!="survivor":
            b["hp"]=1
        var initial:Dictionary=Session.start([a,b,Roles.make_unit("own-reserve",0,Vector2i(1,5),"patrol"),Roles.make_unit("enemy-reserve",1,Vector2i(9,7),"patrol")],water(),0,true)
        var reference:Dictionary=Session.attack(initial,"a","b")
        check(reference.get("valid",false),"authoritative mixed exchange "+mode)
        if not reference.get("valid",false):
            continue
        board.state=initial.duplicate(true)
        board.selected_id=""
        await process_frame
        check(view.open_from_board(board),"live mixed map "+mode)
        var commits:Array[Dictionary]=[]
        var listener:Callable=func(event:Dictionary): commits.append(event)
        board.connect("tactical_action_committed",listener)
        check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"mixed order preview "+mode)
        check(commits.is_empty() and board.state==initial,"preview is read-only "+mode)
        view.call("_cancel_3d_order")
        check(commits.is_empty() and board.state==initial,"cancel is read-only "+mode)
        check(view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"mixed order confirmed "+mode)
        board.disconnect("tactical_action_committed",listener)
        check(commits.size()==1 and board.state==reference["state"],"one authoritative mixed receipt "+mode)
        var frozen:Dictionary=board.state.duplicate(true)
        var scene:Node3D=live_scene(view)
        var m04:Node=scene.get_node_or_null(Bridge.DRIVER)
        var m08:Node=scene.get_node_or_null(Drone.DRIVER)
        check(m04!=null and m08!=null and m04!=m08,"independent public drivers "+mode)
        if m04==null or m08==null:
            view.close_view()
            continue
        m04.set_process(false)
        m08.set_process(false)
        var drone_id:String="b" if mode=="return_fire" else "a"
        var frigate_id:String="a" if mode=="return_fire" else "b"
        var drone:Node3D=scene.get_node_or_null("EfectoRetiroM08_"+drone_id) as Node3D
        check(drone!=null and not scene.has_node("Unidad3D_"+drone_id),"nonselectable drone retirement "+mode)
        var frigate:Node3D=scene.get_node_or_null(("EfectoHundimientoM04_" if mode=="double_retire" else "Unidad3D_")+frigate_id) as Node3D
        check(frigate!=null and frigate!=drone,"distinct frigate actor "+mode)
        if drone==null or frigate==null:
            view.close_view()
            continue
        check(m08.get("_retired").size()==1 and m08.get("_retired")[0]["model"]==drone,"M08 owns only drone "+mode)
        if mode=="double_retire":
            check(m04.get("_retired").size()==1 and m04.get("_retired")[0]["model"]==frigate and not scene.has_node("Unidad3D_b"),"M04 owns only defeated frigate")
        elif mode=="survivor":
            check(m04.get("_active").has(frigate_id) and m04.get("_active")[frigate_id]["model"]==frigate and m04.get("_retired").is_empty(),"M04 public incoming effect")
            check((frigate.get_node("Buque/Impact") as Node3D).visible,"incoming impact visible")
        else:
            check(m04.get("_fires").has(frigate_id) and m04.get("_fires")[frigate_id]["model"]==frigate and m04.get("_retired").is_empty(),"M04 public firing effect")
        m04._process(.24)
        m08._process(.24)
        await capture_live(view,board,"mixed-"+mode,Terrain.world_at(Vector2i(3,2)))
        check(board.state==frozen,"mixed animation is read-only "+mode)
        if mode=="double_retire":
            var id04:int=frigate.get_instance_id()
            var id08:int=drone.get_instance_id()
            var pose04:Transform3D=(frigate.get_node("Buque") as Node3D).transform
            var pose08:Transform3D=(drone.get_node("Buque") as Node3D).transform
            view.call("_refresh_from_board")
            scene=live_scene(view)
            frigate=scene.get_node_or_null("EfectoHundimientoM04_b") as Node3D
            drone=scene.get_node_or_null("EfectoRetiroM08_a") as Node3D
            check(frigate!=null and drone!=null,"both retired visuals survive same refresh")
            if frigate!=null and drone!=null:
                check(frigate.get_instance_id()==id04 and drone.get_instance_id()==id08,"same two nodes")
                check((frigate.get_node("Buque") as Node3D).transform.is_equal_approx(pose04) and (drone.get_node("Buque") as Node3D).transform.is_equal_approx(pose08),"both phases survive refresh")
            m04=scene.get_node_or_null(Bridge.DRIVER)
            m08=scene.get_node_or_null(Drone.DRIVER)
        if is_instance_valid(m04) and is_instance_valid(m08):
            m04._process(5.0)
            m08._process(5.0)
            m04.set_process(false)
            m08.set_process(false)
            await process_frame
            check(not live_scene(view).has_node("EfectoRetiroM08_"+drone_id),"drone retirement expires "+mode)
            check(not live_scene(view).has_node("EfectoHundimientoM04_"+frigate_id),"frigate retirement expires "+mode)
            check(m04.get("_retired").is_empty() and m08.get("_retired").is_empty(),"both drivers clear retirement "+mode)
        check(board.state==frozen,"mixed cleanup is read-only "+mode)
        view.close_view()
    view.free()
    board.free()
    if failures==0:
        print("PASS M04/M08 mixed live combat: three real orders, independent drivers, double retirement continuity and cleanup")
    quit(0 if failures==0 else 1)
