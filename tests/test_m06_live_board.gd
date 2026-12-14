extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Bridge=preload("res://scripts/ui/M06BattleActionsV1.gd")
const DRIVER: String="M06_AccionesBatalla"
const Art=preload("res://scripts/ui/M06SubmarineV1.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M06 live: "+label)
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
    var d:Node=live_scene(view).get_node_or_null(DRIVER)
    check(d!=null,"public driver present")
    if d!=null:
        d.set_process(false)
    return d
func count_kind(d:Node,kind:String)->int:
    if d==null:
        return 0
    var entries:Array=d.get("_effects")
    return entries.filter(func(e:Dictionary)->bool: return e.get("kind")==kind).size()

func capture_live(view:Control,board:Control,label:String,focus:Vector3)->Image:
    var frozen:Dictionary=board.state.duplicate(true)
    # Playback._refresh() may re-enable _process after a manual step.
    # Freeze exactly the chosen phase before waiting for GPU readback.
    var playback:Node=live_scene(view).get_node(DRIVER)
    playback.set_process(false)
    var channels:Dictionary={}
    for key in ["_effects","_ambient_clock","_ambient_pending","_ambient_cursor"]:
        var value:Variant=playback.get(key)
        channels[key]=value.duplicate(true) if value is Array or value is Dictionary else value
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
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m06-battle")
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
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"submarine")
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(4,2),"submarine")
    b["hp"]=1
    var remote:Dictionary=Roles.make_unit("remote",1,Vector2i(9,7),"submarine")
    var baseline:Dictionary=Session.start([a,b,remote],water(),0,true)
    board.state=baseline.duplicate(true)
    board.selected_id=""
    await process_frame
    check(view.open_from_board(board),"actual live map")
    var d:Node=driver(view)
    if d==null:
        view.free()
        board.free()
        quit(1)
        return
    check(not live_scene(view).has_node("Unidad3D_remote"),"hidden contact not rendered")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"real preview")
    check(board.state==baseline and count_kind(d,"move")==0,"preview has no playback")
    view.call("_cancel_3d_order")
    check(board.state==baseline and count_kind(d,"move")==0,"cancel has no playback")
    check(view.tap_battle_cell(Vector2i(3,2)),"new quote")
    board.selected_id=""
    view.call("_confirm_3d_order")
    d=driver(view)
    check(d!=null and count_kind(d,"move")==0 and board.state==baseline,"stale quote does not animate")
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    check(expected.get("valid",false),"independent engine movement reference")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"actual live confirmation")
    d=driver(view)
    var m:Node3D=live_scene(view).get_node("Unidad3D_a")
    check(board.state==expected["state"] and d!=null and count_kind(d,"move")==1,"one authoritative move and active wake")
    d.advance(0.0)
    check(Art.has_model(m) and is_equal_approx(m.position.x,2*Terrain.CELL),"public origin actual model")
    d.advance(0.3)
    check(m.get_node("WaterFX/Wake").visible,"native navigation wake")
    var move_focus:Vector3=Terrain.world_at(Vector2i(3,2))
    var sailing:Image=await capture_live(view,board,"live-move",move_focus)
    d.advance(5.0)
    check(is_equal_approx(m.position.x,3*Terrain.CELL) and not (m.get_node("WaterFX/Wake") as Node3D).visible,"navigation settles")
    var settled:Image=await capture_live(view,board,"live-settled",move_focus)
    check(raster_change(sailing,settled)>12,"actual movement changes same-camera raster")
    var combat:Dictionary=Session.attack(board.state,"a","b")
    check(combat.get("valid",false),"independent engine attack reference")
    check(view.tap_battle_cell(Vector2i(4,2)) and view.tap_battle_cell(Vector2i(4,2)),"actual live attack confirmation")
    check(board.state==combat["state"],"one authoritative combat")
    d=driver(view)
    check(live_scene(view).has_node("EfectoHundimientoM06_b") and not live_scene(view).has_node("Unidad3D_b"),"confirmed fatal effect separate from actor")
    check(d!=null and count_kind(d,"attack")==1,"confirmed shooter flash")
    d.advance(0.30)
    var attack_focus:Vector3=Terrain.world_at(Vector2i(3,2))+Vector3(Terrain.CELL*0.5,0,0)
    var shooter:Node3D=live_scene(view).get_node("Unidad3D_a")
    check(shooter.get_meta(Bridge.FLAG,"")=="attack" and shooter.get_node("WaterFX/Disturbance").visible,"confirmed native water attack pulse before raster")
    check(is_equal_approx(shooter.rotation.y,-PI*0.5),"real confirmed attack aims at public target")
    var firing:Image=await capture_live(view,board,"live-fire",attack_focus)
    var wreck:Node3D=live_scene(view).get_node("EfectoHundimientoM06_b") as Node3D
    var wreck_id:int=wreck.get_instance_id()
    d.advance(0.60)
    var sinking_ship:Node3D=wreck.get_node("Body") as Node3D
    check(sinking_ship.visible and sinking_ship.position.y < -0.8 and sinking_ship.position.y > -2.5,"chosen partial sinking phase")
    var sinking:Image=await capture_live(view,board,"live-sinking",attack_focus)
    check(raster_change(firing,sinking)>12,"actual firing and sinking change same-camera raster")
    var sinking_pose:Transform3D=sinking_ship.transform
    view.call("_refresh_from_board")
    d=driver(view)
    check(live_scene(view).has_node("EfectoHundimientoM06_b") and d!=null and board.state==combat["state"],"wreck continuity and exact state")
    var carried:Node3D=live_scene(view).get_node("EfectoHundimientoM06_b") as Node3D
    check(carried.get_instance_id()==wreck_id,"actual wreck node retained across refresh")
    check(carried.get_node("Body").transform.is_equal_approx(sinking_pose),"wreck phase retained")
    d.advance(5.0)
    d.advance(5.0)
    check(not live_scene(view).has_node("EfectoHundimientoM06_b"),"expired wreck removed")
    view.close_view()
    check(not board.is_connected("tactical_action_committed",view._record_m06_ai_action),"live signal disconnected")

    # Compare the same real BasicAI action in detailed and fast presentation.
    for mode in ["detailed","fast","disabled","stale"]:
        var own:Dictionary=Roles.make_unit("own",0,Vector2i(2,3),"submarine")
        var enemy:Dictionary=Roles.make_unit("enemy",1,Vector2i(3,3),"submarine")
        var spare:Dictionary=Roles.make_unit("spare",0,Vector2i(1,6),"submarine")
        var initial:Dictionary=Session.start([own,enemy,spare],water(),1)
        var reference:Dictionary=AI.step(initial)
        check(reference.get("valid",false) and reference.get("action")=="attack","deterministic actual AI fixture "+mode)
        if not reference.get("valid",false) or reference.get("action")!="attack":
            continue
        board.state=initial.duplicate(true)
        board.selected_id=""
        board.ai_enabled=true
        board.ai_detailed=mode!="fast"
        check(view.open_from_board(board),"actual AI live map "+mode)
        check(board.call("_begin_ai_turn") and board.call("_advance_ai_action"),"real AI commit "+mode)
        check(board.state==reference["state"],"AI state equality "+mode)
        var receipt:Dictionary=view.get("_m06_ai_receipt")
        check(receipt.is_empty()==(mode=="fast"),"detailed receipt only "+mode)
        if mode=="disabled":
            board.ai_detailed=false
        elif mode=="stale":
            board.state=board.state.duplicate(true)
        view.sync_live_battle(100)
        d=driver(view)
        if d!=null:
            check((count_kind(d,"attack")>0 or count_kind(d,"impact")>0)==(mode=="detailed"),"presentation policy on consumption "+mode)
        check(board.state==reference["state"],"visual playback read-only "+mode)
        if mode=="detailed" and d!=null:
            d.advance(0.25)
            var visible_hit:bool=false
            for actor in ["own","enemy"]:
                var impact:Node3D=live_scene(view).get_node_or_null("Unidad3D_"+actor+"/Body/Damage/Impact") as Node3D
                visible_hit=visible_hit or (is_instance_valid(impact) and impact.visible)
            check(visible_hit,"confirmed AI impact before raster")
            await capture_live(view,board,"live-ai-impact",Terrain.world_at(Vector2i(2,3)))
        view.close_view()
        board.call("_reset_ai_presentation")
    view.free()
    board.free()
    if failures==0:
        print("PASS M06 live map: real player preview, cancel, movement, attack, wreck refresh, detailed and fast AI")
        print("M06 LIVE RASTERS: five actual shared viewport captures and two same-camera phase comparisons")
    quit(0 if failures==0 else 1)
