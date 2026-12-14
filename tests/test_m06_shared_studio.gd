extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/M06SubmarineV1.gd")
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M06 STUDIO: "+label)

func click(studio:Control,action:String)->void:
    var inventory:Control=studio.get("studio_animation_inventory")
    for node in inventory.find_children("*","Button",true,false):
        if node.get_meta("m06_native_action","")==action:
            node.pressed.emit()
            return
    check(false,"missing button "+action)

func step(studio:Control,seconds:float)->void:
    var tween:=studio.get("_m06_tween") as Tween
    check(tween!=null,"actual tween")
    if tween!=null:
        tween.pause()
        tween.custom_step(seconds)

# Actual camera projection of visible mesh vertices. No generated image
# or silhouette proxy. The conservative margin also covers shader offsets.
func projected_bounds(actor:Node3D,cam:Camera3D)->Rect2:
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for child in actor.find_children("*","MeshInstance3D",true,false):
        var part:=child as MeshInstance3D
        if not part.is_visible_in_tree():
            continue
        for point in part.mesh.get_faces():
            var pixel:Vector2=cam.unproject_position(part.to_global(point))
            lo=lo.min(pixel)
            hi=hi.max(pixel)
    return Rect2(lo,hi-lo)

func framing(studio:Control,actor:Node3D)->void:
    var cam:Camera3D=studio.get("camera")
    var viewport:SubViewport=studio.get("preview")
    var holder:SubViewportContainer=studio.get("model_holder")
    var old_stretch:bool=holder.stretch
    var old_size:Vector2i=viewport.size
    var old_yaw:float=studio.get("_yaw")
    var old_zoom:float=studio.get("_zoom")
    var old_rotation:Vector3=actor.rotation_degrees
    holder.stretch=false
    studio.set("_zoom",1.0)
    await process_frame
    for dimensions in [Vector2i(965,720),Vector2i(530,390),Vector2i(340,600)]:
        viewport.size=dimensions
        await process_frame
        studio.call("_update_camera")
        var fixed_size:float=cam.size
        for yaw in [-32.0,0.0,45.0,90.0,135.0,180.0,225.0,270.0,315.0]:
            actor.rotation_degrees.y=yaw
            for pose in [["idle",0.0,0],["idle",0.37,3],["move",0.65,0],["attack",0.65,0],["impact",0.65,0]]:
                Art.pose(actor,pose[0],pose[1],pose[2])
                var bounds:Rect2=projected_bounds(actor,cam)
                var area:=Vector2(dimensions)
                check(bounds.position.is_finite() and bounds.size.is_finite(),"finite actual camera projection")
                check(bounds.position.x>=area.x*0.025 and bounds.position.y>=area.y*0.025 and bounds.end.x<=area.x*0.975 and bounds.end.y<=area.y*0.975,"complete inspection frame %s / %s / %s bounds=%s"%[dimensions,yaw,pose[0],bounds])
                check(is_equal_approx(cam.size,fixed_size),"no camera jitter by action")
                if yaw==-32.0 and pose[0]=="idle" and pose[2]==0 and dimensions.x>dimensions.y:
                    check(bounds.size.x>=area.x*0.61,"larger actual landscape model")
    Art.pose(actor,"idle",0.0,0)
    actor.rotation_degrees=old_rotation
    studio.set("_yaw",old_yaw)
    studio.set("_zoom",old_zoom)
    holder.stretch=old_stretch
    if not old_stretch:
        viewport.size=old_size
    await process_frame
    studio.call("_update_camera")

func _run()->void:
    root.size=Vector2i(1280,720)
    var studio:Control=(load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene).instantiate()
    root.add_child(studio)
    await process_frame
    await process_frame
    var picker:=studio.get("role_picker") as OptionButton
    var idx:int=Models.ROLES.find("submarine")
    check(idx==25 and idx<picker.item_count and picker.get_item_text(idx).contains("M06"),"catalog index")
    for alias in ["m06","submarine","submarino"]:
        check(studio.call("_studio_role_from_link_key",alias)=="submarine","alias "+alias)
    picker.select(idx)
    picker.item_selected.emit(idx)
    await process_frame
    await process_frame
    var actor:=studio.get("model_root") as Node3D
    if not Art.has_model(actor):
        check(false,"actual actor")
        studio.free()
        quit(1)
        return
    var viewport:SubViewport=studio.get("preview")
    var entry:Dictionary=studio.call("_m06_web_snapshot")
    check(entry.get("same_selector")==true and entry.get("native_viewport")==true and entry.get("lod")==13,"same native viewer")
    for action in ["m06_move","m06_dive","m06_surface","m06_attack","m06_impact","m06_sink","m06_lod6","m06_lod8","m06_lod13","damage_0","damage_1","damage_2","damage_3","damage_4","stop"]:
        check(entry.get("buttons",{}).has(action),"button "+action)
    check(entry.get("scrollbar",{}).has("rect") and float(entry["scrollbar"]["max"])>float(entry["scrollbar"]["page"]),"native scroll thumb geometry")
    await framing(studio,actor)
    for faction in range(8):
        studio.call("_on_faction",faction)
        check(studio.get("model_root")==actor and actor.get_meta("m06_faction")==faction,"repaint same actor")
    click(studio,"m06_move")
    await create_timer(0.35).timeout
    click(studio,"m06_move")
    var held:Dictionary=studio.call("_m06_web_snapshot")
    var held_body:Transform3D=actor.get_node("Body").transform
    check(held.get("paused")==true and held.get("active_kind")=="move" and float(held.get("phase",0.0))>0.0,"native pause by same action")
    await create_timer(0.25).timeout
    var after_hold:Dictionary=studio.call("_m06_web_snapshot")
    check(after_hold.get("phase")==held.get("phase") and actor.get_node("Body").transform.is_equal_approx(held_body),"paused phase truly stationary")
    click(studio,"m06_move")
    var resumed:Dictionary=studio.call("_m06_web_snapshot")
    check(resumed.get("playing")==true and resumed.get("playback_id")==held.get("playback_id") and int(resumed.get("resumes"))==int(held.get("resumes"))+1,"native resume same playback")
    step(studio,0.4)
    check(actor.get_node("WaterFX/Wake").visible,"wake")
    step(studio,5.0)
    var completed:Dictionary=studio.call("_m06_web_snapshot")
    check(completed.get("completed_id")==held.get("playback_id") and not completed.get("playing") and not completed.get("paused"),"completion receipt persists after transient phase")
    click(studio,"stop")
    check(not actor.get_node("WaterFX/Wake").visible,"cleared wake")
    click(studio,"m06_attack")
    step(studio,0.4)
    check((studio.call("_m06_web_snapshot") as Dictionary).get("attack")==true,"attack pulse")
    click(studio,"stop")
    click(studio,"m06_dive")
    step(studio,0.5)
    click(studio,"stop")
    var depth:float=float(actor.get_meta("m06_studio_depth"))
    var body:Node3D=actor.get_node("Body")
    var mid:Transform3D=body.transform
    check(depth>0.0 and depth<1.0 and body.position.y<0.0,"partial dive retained")
    click(studio,"m06_lod6")
    await process_frame
    await process_frame
    actor=studio.get("model_root")
    body=actor.get_node("Body")
    check(body.transform.is_equal_approx(mid) and actor.get_meta("m06_faction")==7,"LOD preserves dive and faction")
    click(studio,"m06_surface")
    step(studio,2.0)
    check(body.transform.is_equal_approx(Transform3D.IDENTITY),"surface ends at rest")
    click(studio,"damage_2")
    check(actor.get_node("Body/Damage/Smoke").visible and not actor.get_node("Body/Damage/Fire").visible,"D2 smoke")
    click(studio,"damage_3")
    check(actor.get_node("Body/Damage/Fire").visible,"D3 fire")
    click(studio,"damage_4")
    step(studio,1.0)
    click(studio,"stop")
    mid=body.transform
    click(studio,"m06_attack")
    check(body.transform.is_equal_approx(mid) and studio.get("_m06_tween")==null,"wreck rejects attack")
    click(studio,"m06_lod13")
    await process_frame
    await process_frame
    actor=studio.get("model_root")
    body=actor.get_node("Body")
    check(body.transform.is_equal_approx(mid),"wreck depth retained")
    click(studio,"damage_0")
    check(body.transform.is_equal_approx(Transform3D.IDENTITY),"D0 restored")
    click(studio,"m06_impact")
    step(studio,0.4)
    check(actor.get_node("Body/Damage/Impact").visible,"impact visible")
    var old:WeakRef=weakref(actor)
    picker.select(Models.ROLES.find("missile_boat"))
    picker.item_selected.emit(picker.selected)
    await process_frame
    await process_frame
    check(old.get_ref()==null and studio.get("_m06_tween")==null,"role exit releases actor and tween")
    check(studio.get("preview")==viewport and (studio.call("_m06_web_snapshot") as Dictionary).is_empty(),"no second viewer or stale receipt")
    studio.free()
    if failures==0:
        print("PASS M06 SHARED STUDIO")
    quit(0 if failures==0 else 1)
