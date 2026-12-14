extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Bridge=preload("res://scripts/ui/M04BattleReceiptsV1.gd")
const Drone=preload("res://scripts/ui/M08BattleReceiptsV1.gd")
const Sub=preload("res://scripts/ui/M06BattleActionsV1.gd")
const SUB_DRIVER:="M06_AccionesBatalla"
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
    var drivers:Dictionary={}
    var channels:Dictionary={}
    for key in [Bridge.DRIVER,Drone.DRIVER,SUB_DRIVER]:
        var node:Node=live_scene(view).get_node_or_null(key)
        if node==null:
            continue
        node.set_process(false)
        drivers[key]=node
        var snapshot:Dictionary={}
        for channel in (["_effects","_ambient_clock","_ambient_pending","_ambient_cursor"] if key==SUB_DRIVER else (["_active","_retired","_fires"] if key==Bridge.DRIVER else ["_active","_retired"])):
            var value:Variant=node.get(channel)
            snapshot[channel]=value.duplicate(true) if value is Dictionary or value is Array else value
        channels[key]=snapshot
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
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m04-m06-m08-mixed")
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
        for channel in channels[key]:
            check(drivers[key].get(channel)==channels[key][channel],"readback preserves "+key+" "+channel)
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

func freeze(scene:Node3D)->void:
    for key in [Bridge.DRIVER,Drone.DRIVER,SUB_DRIVER]:
        var node:Node=scene.get_node_or_null(key)
        if node!=null:
            node.set_process(false)

func effect_count(node:Node,kind:String)->int:
    if node==null:
        return 0
    var count:int=0
    for e in node.get("_effects"):
        if e.get("kind")==kind:
            count+=1
    return count

func advance_all(scene:Node3D,delta:float)->void:
    for key in [Bridge.DRIVER,Drone.DRIVER,SUB_DRIVER]:
        var node:Node=scene.get_node_or_null(key)
        if node==null:
            continue
        if key==SUB_DRIVER:
            node.advance(delta)
        else:
            node._process(delta)
    freeze(scene)

func wreck_name(role:String,id:String)->String:
    return ("EfectoHundimientoM04_" if role=="frigate" else ("EfectoHundimientoM06_" if role=="submarine" else "EfectoRetiroM08_"))+id

func body_path(role:String)->String:
    return "Body" if role=="submarine" else "Buque"

func _run()->void:
    var board:Control=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var view:Control=View.new()
    root.add_child(view)
    var cases:Array=[
        {"name":"drone_submarine","actor":"usv","target":"submarine","spectator":"frigate"},
        {"name":"submarine_frigate","actor":"submarine","target":"frigate","spectator":"usv"},
        {"name":"frigate_submarine","actor":"frigate","target":"submarine","spectator":"usv"}]
    for config in cases:
        var label:String=config["name"]
        var actor_role:String=config["actor"]
        var target_role:String=config["target"]
        var spectator_role:String=config["spectator"]
        var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),actor_role)
        var b:Dictionary=Roles.make_unit("b",1,Vector2i(3,2),target_role)
        b["hp"]=1
        var spare:Dictionary=Roles.make_unit("spare",0,Vector2i(2,4),spectator_role)
        var hidden:Dictionary=Roles.make_unit("hidden",1,Vector2i(9,7),spectator_role)
        var initial:Dictionary=Session.start([a,b,spare,hidden],water(),0,true)
        var reference:Dictionary=Session.attack(initial,"a","b")
        check(reference.get("valid",false),"authoritative mixed exchange "+label)
        if not reference.get("valid",false):
            continue
        board.state=initial.duplicate(true)
        board.selected_id=""
        await process_frame
        check(view.open_from_board(board),"three-role map "+label)
        var scene:Node3D=live_scene(view)
        freeze(scene)
        check(not scene.has_node("Unidad3D_hidden"),"hidden naval actor not allocated "+label)
        var spectator:Node3D=scene.get_node_or_null("Unidad3D_spare") as Node3D
        check(spectator!=null,"public third unit "+label)
        if spectator==null:
            view.close_view()
            continue
        var rest:Transform3D=spectator.transform
        var commits:Array[Dictionary]=[]
        var listener:Callable=func(event:Dictionary): commits.append(event)
        board.connect("tactical_action_committed",listener)
        check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"real order preview "+label)
        check(commits.is_empty() and board.state==initial,"preview read-only "+label)
        view.call("_cancel_3d_order")
        check(commits.is_empty() and board.state==initial,"cancel read-only "+label)
        check(view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"real order confirmed "+label)
        board.disconnect("tactical_action_committed",listener)
        check(commits.size()==1 and board.state==reference["state"],"exactly one committed exchange "+label)
        var frozen:Dictionary=board.state.duplicate(true)
        scene=live_scene(view)
        freeze(scene)
        var m04:Node=scene.get_node_or_null(Bridge.DRIVER)
        var m06:Node=scene.get_node_or_null(SUB_DRIVER)
        var m08:Node=scene.get_node_or_null(Drone.DRIVER)
        # M08 lazily allocates its driver only for an actual committed
        # action. A public spectator need not own an empty controller.
        check(m04!=null and m06!=null and (actor_role!="usv" or m08!=null),"participants own their independent drivers "+label)
        if m04==null or m06==null or (actor_role=="usv" and m08==null):
            view.close_view()
            continue
        spectator=scene.get_node_or_null("Unidad3D_spare") as Node3D
        check(spectator!=null and spectator.transform.is_equal_approx(rest),"unrelated unit stays at its cell "+label)
        check(not scene.has_node("Unidad3D_hidden"),"no hidden effects "+label)
        check(not scene.has_node(wreck_name(spectator_role,"spare")),"no spectator wreck "+label)
        var idle08:bool=m08==null or (m08.get("_active").is_empty() and m08.get("_retired").is_empty())
        var target:Node3D=scene.get_node_or_null(wreck_name(target_role,"b")) as Node3D
        check(target!=null and not scene.has_node("Unidad3D_b"),"only confirmed defeated target retires "+label)
        if target==null:
            view.close_view()
            continue
        var drone:Node3D=null
        if actor_role=="usv":
            drone=scene.get_node_or_null(wreck_name("usv","a")) as Node3D
            check(drone!=null and not scene.has_node("Unidad3D_a"),"consumed actor independent of target "+label)
            check(effect_count(m06,"sink")==1 and m08.get("_retired").size()==1 and m04.get("_active").is_empty() and m04.get("_retired").is_empty() and m04.get("_fires").is_empty(),"independent dual retirement and uninvolved M04 "+label)
        elif actor_role=="submarine":
            check(effect_count(m06,"attack")==1 and m04.get("_retired").size()==1 and idle08,"M06 attack, M04 wreck, uninvolved M08 "+label)
        else:
            check(m04.get("_fires").has("a") and effect_count(m06,"sink")==1 and idle08,"M04 attack, M06 wreck, uninvolved M08 "+label)
        advance_all(scene,.31)
        await capture_live(view,board,"mixed-"+label,Terrain.world_at(Vector2i(3,2)))
        var target_id:int=target.get_instance_id()
        var target_pose:Transform3D=(target.get_node(body_path(target_role)) as Node3D).transform
        var drone_id:int=drone.get_instance_id() if is_instance_valid(drone) else 0
        var drone_pose:Transform3D=(drone.get_node("Buque") as Node3D).transform if is_instance_valid(drone) else Transform3D.IDENTITY
        view.call("_refresh_from_board")
        scene=live_scene(view)
        freeze(scene)
        target=scene.get_node_or_null(wreck_name(target_role,"b")) as Node3D
        check(target!=null and target.get_instance_id()==target_id,"same defeated model retained "+label)
        if target!=null:
            check((target.get_node(body_path(target_role)) as Node3D).transform.is_equal_approx(target_pose),"same defeated phase retained "+label)
        if drone_id!=0:
            drone=scene.get_node_or_null(wreck_name("usv","a")) as Node3D
            check(drone!=null and drone.get_instance_id()==drone_id,"same consumed model retained")
            if drone!=null:
                check((drone.get_node("Buque") as Node3D).transform.is_equal_approx(drone_pose),"same consumed phase retained")
        for j in range(3):
            advance_all(scene,5.0)
        await process_frame
        check(not scene.has_node(wreck_name(target_role,"b")) and not scene.has_node(wreck_name("usv","a")),"all confirmed wrecks expire "+label)
        check(board.state==frozen,"refresh and cleanup are read-only "+label)
        view.close_view()
    view.free()
    board.free()
    if failures==0:
        print("PASS M04/M06/M08 mixed live combat: three-role maps, exact receipts, isolated controllers and concurrent wreck continuity")
    quit(0 if failures==0 else 1)
