extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const BattleActions=preload("res://scripts/ui/A04BattleActionsV1.gd")
var failures:int=0
func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A04 SHARED: "+label)
func click(studio:Control,action:String)->void:
    var inventory:Control=studio.get("studio_animation_inventory")
    for node in inventory.find_children("*","Button",true,false):
        if node.get_meta("a04_native_action","")==action:
            node.pressed.emit()
            return
    check(false,"missing button "+action)
# All bounds come from actual mesh vertices projected by the common camera.
func projected(actor:Node3D,cam:Camera3D)->Rect2:
    var low:=Vector2(INF,INF)
    var high:=Vector2(-INF,-INF)
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var mesh_node:=node as MeshInstance3D
        if not mesh_node.is_visible_in_tree() or mesh_node.mesh==null:
            continue
        for point in mesh_node.mesh.get_faces():
            var pixel:Vector2=cam.unproject_position(mesh_node.to_global(point))
            low=low.min(pixel)
            high=high.max(pixel)
    return Rect2(low,high-low)
func capture(view:SubViewport,path:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var frame:Image=view.get_texture().get_image()
    check(frame!=null and not frame.is_empty() and frame.get_size()==view.size,"actual viewport raster "+path)
    if frame!=null and not frame.is_empty():
        check(frame.save_png(path)==OK,"write actual viewport PNG")
func framing(studio:Control,actor:Node3D)->void:
    var cam:Camera3D=studio.get("camera")
    var view:SubViewport=studio.get("preview")
    var holder:SubViewportContainer=studio.get("model_holder")
    var playback:RefCounted=studio.get("_a04_control")
    var old_stretch:bool=holder.stretch
    var old_size:Vector2i=view.size
    var old_yaw:float=studio.get("_yaw")
    check(is_equal_approx(old_yaw,200.0),"A04 opens at forward-quarter yaw")
    var old_zoom:float=studio.get("_zoom")
    var old_rotation:Vector3=actor.rotation_degrees
    var was_processing:bool=studio.is_processing()
    studio.set_process(false)
    holder.stretch=false
    studio.set("_zoom",1.0)
    var folder:String="res://build/qa/a04-v1/studio/"
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))==OK,"shared raster folder")
    for dimensions in [Vector2i(960,720),Vector2i(530,390),Vector2i(350,600)]:
        view.size=dimensions
        await process_frame
        await process_frame
        # Resize signal owns the update; do not call a private camera fix.
        var aspect:float=float(dimensions.x)/float(dimensions.y)
        var envelope:float=lerpf(7.1,6.7,smoothstep(0.60,1.0,aspect))
        var expected:float=maxf(5.5,envelope/maxf(0.1,aspect))*(aspect if cam.keep_aspect==Camera3D.KEEP_WIDTH else 1.0)
        check(is_equal_approx(cam.size,expected),"actual resize reframe")
        var fixed_size:float=cam.size
        for yaw in [old_yaw,-32.0,0.0,45.0,90.0,135.0,180.0,225.0,270.0,315.0]:
            actor.rotation_degrees.y=yaw
            for pose in [["idle",0.0,0],["move",0.65,0],["attack",0.65,0],["impact",0.65,0],["idle",0.8,3],["wreck",0.9,4]]:
                check(Art.pose(actor,pose[0],pose[1],pose[2]),"framing pose")
                var bounds:Rect2=projected(actor,cam)
                var area:=Vector2(dimensions)
                check(bounds.position.is_finite() and bounds.size.is_finite(),"finite camera projection")
                check(bounds.position.x>=area.x*0.02 and bounds.position.y>=area.y*0.02 and bounds.end.x<=area.x*0.98 and bounds.end.y<=area.y*0.98,"unclipped %s %s %s bounds %s"%[dimensions,yaw,pose[0],bounds])
                check(is_equal_approx(cam.size,fixed_size),"no zoom jitter")
                if yaw==old_yaw and pose[0]=="idle" and pose[2]==0 and dimensions.x>dimensions.y:
                    check(bounds.size.x>=area.x*0.48,"readable landscape coverage %s: %.3f"%[dimensions,bounds.size.x/area.x])
            # Inspection-only fall has a distinct bounded settling transform.
            for phase in [0.0,0.25,0.50,0.75,1.0]:
                check(playback.call("_pose",actor,"wreck",phase,4),"destruction inspection pose")
                var fall_bounds:Rect2=projected(actor,cam)
                var fall_area:=Vector2(dimensions)
                check(fall_bounds.position.is_finite() and fall_bounds.size.is_finite() and fall_bounds.position.x>=fall_area.x*0.02 and fall_bounds.position.y>=fall_area.y*0.02 and fall_bounds.end.x<=fall_area.x*0.98 and fall_bounds.end.y<=fall_area.y*0.98,"unclipped inspection fall %s %s %.2f %s"%[dimensions,yaw,phase,fall_bounds])
                check(is_equal_approx(cam.size,fixed_size),"fall camera stable")
        actor.rotation_degrees.y=old_yaw
        Art.pose(actor,"idle",0.0,0)
        await capture(view,folder+"%dx%d_rest.png"%[dimensions.x,dimensions.y])
        Art.pose(actor,"idle",0.6,3)
        await capture(view,folder+"%dx%d_damage.png"%[dimensions.x,dimensions.y])
        if dimensions==Vector2i(960,720):
            var fall_folder:String=folder+"fall/"
            check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(fall_folder))==OK,"fall raster folder")
            for phase in [0.0,0.5,1.0]:
                check(playback.call("_pose",actor,"wreck",phase,4),"fall capture pose")
                await capture(view,fall_folder+"fall_%d.png"%int(phase*100.0))
    Art.pose(actor,"idle",0.0,0)
    actor.rotation_degrees=old_rotation
    studio.set("_yaw",old_yaw)
    studio.set("_zoom",old_zoom)
    holder.stretch=old_stretch
    if not old_stretch:
        view.size=old_size
    await process_frame
    studio.call("_update_camera")
    studio.set_process(was_processing)

func unit(id:String,cell:Vector2i,hp:int,faction:int=0)->Dictionary:
    return {"id":id,"role":"ucav","domain":"air","target_domains":["ground","naval"],"pos":cell,"hp":hp,"faction":faction}
# Allocation regression on the public tactical factory, not an FPS benchmark.
func fleet_budget()->void:
    var cells:Dictionary={}
    for y in range(8):
        for x in range(10):
            cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
    var fleet:Array=[]
    for i in range(32):
        var cell:=Vector2i(i%8,floori(float(i)/8.0))
        fleet.append(unit("stress_%d"%i,cell,[8,6,3,1][i%4],i%2))
    for i in range(8):
        var cell:=Vector2i(i,7)
        cells[cell]={"kind":"plain","seen":true,"visible":false}
        fleet.append(unit("hidden_stress_%d"%i,cell,8,1))
        fleet.append(unit("dead_stress_%d"%i,Vector2i(i,6),0,0))
    var state:Dictionary={"units":fleet}
    var prior:Dictionary=state.duplicate(true)
    var board:=Node3D.new()
    root.add_child(board)
    var counts:Dictionary=Terrain._make_units(board,state,cells,"",0)
    check(counts.get("a04_visible")==32 and counts.get("a04_lod8")==8,"32 public drones, eight detailed slots")
    var meshes:Dictionary={}
    var materials:Dictionary={}
    var triangles:int=0
    for i in range(32):
        var actor:=board.get_node_or_null("Unidad3D_stress_%d"%i) as Node3D
        check(Art.has_model(actor),"stress actor %d"%i)
        if not Art.has_model(actor):
            continue
        var lod:int=int(actor.get_meta("a04_lod"))
        check(lod==(8 if i<8 else 6),"stress tactical LOD")
        var model_triangles:int=0
        var shell:StandardMaterial3D
        for node in actor.get_node("Airframe").get_children():
            if not node is MeshInstance3D:
                continue
            var part:=node as MeshInstance3D
            meshes[part.mesh]=true
            model_triangles+=int(part.mesh.get_faces().size()/3)
            if str(part.name)=="body":
                shell=part.get_surface_override_material(0) as StandardMaterial3D
        check(model_triangles==(640 if lod==8 else 520),"stress per-actor geometry budget")
        check(shell!=null and shell.albedo_texture==null and shell.roughness_texture==null,"no hero textures in tactical fleet")
        if shell!=null:
            check(not materials.has(shell),"actor-local damage material")
            materials[shell]=true
        triangles+=model_triangles
        check(actor.find_children("Identity*","MeshInstance3D",true,false).is_empty(),"no inspection decals in tactical fleet")
    for i in range(8):
        check(not board.has_node("Unidad3D_hidden_stress_%d"%i) and not board.has_node("Unidad3D_dead_stress_%d"%i),"stress fog and dead actors not allocated")
    check(meshes.size()==12 and materials.size()==32,"12 shared tactical meshes and 32 independent shell materials")
    check(triangles==17600,"32 drone main-mesh triangle budget")
    # Actual damaged actor smoke updates: at most eight per cadence,
    # then round-robin reaches all sixteen. No new nodes or meshes.
    board.set_meta("visual_only",true)
    board.set_meta("viewer",0)
    board.set_meta("public_cells",cells)
    var actions:=BattleActions.new()
    actions.name=BattleActions.DRIVER
    board.add_child(actions)
    actions.set_process(false)
    var ambient:Array=actions.get("_ambient")
    check(ambient.size()==16,"sixteen damaged public actors enter ambient queue")
    var initial:Dictionary={}
    for entry in ambient:
        var puff:=entry.get_node("Airframe/Effects/Puff0") as MeshInstance3D
        initial[entry.get_instance_id()]=puff.position
    actions.advance_ambient(0.125)
    var first:Dictionary={}
    for entry in ambient:
        var puff:=entry.get_node("Airframe/Effects/Puff0") as MeshInstance3D
        if puff.position!=initial[entry.get_instance_id()]:
            first[entry.get_instance_id()]=true
    check(first.size()==8,"first smoke cadence updates eight actors")
    actions.advance_ambient(0.125)
    var changed:int=0
    for entry in ambient:
        var puff:=entry.get_node("Airframe/Effects/Puff0") as MeshInstance3D
        if puff.position!=initial[entry.get_instance_id()]:
            changed+=1
    check(changed==16,"round-robin reaches all damaged public actors")
    var enemy:=board.get_node_or_null("Unidad3D_stress_3") as Node3D
    var friendly:=board.get_node_or_null("Unidad3D_stress_2") as Node3D
    check(enemy!=null and friendly!=null,"ambient visibility fixture")
    if enemy!=null and friendly!=null:
        cells[Vector2i(3,0)]["visible"]=false
        cells[Vector2i(2,0)]["visible"]=false
        actions.advance_ambient(0.125)
        actions.advance_ambient(0.125)
        check(not enemy.visible and friendly.visible,"ambient hides only enemy on projection loss")
        check((actions.get("_ambient") as Array).size()==14,"nonpublic smoke actors retired")
    check(state==prior,"stress factory and ambient leave authoritative state untouched")
    board.free()

func _run()->void:
    check(Models.ROLES.find("missile_boat")==24 and Models.ROLES.find("submarine")==25 and Models.supports("ucav"),"old picker indices unchanged")
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Models.build("ucav",faction,true,lod)
            check(Art.has_model(model),"dedicated factory")
            if Art.has_model(model):
                check(Models.apply_faction_palette(model,7)==1,"factory repaint")
                check(Models.pose_model("ucav",model,"attack_ground",0.4),"visual alias")
                check(Models.pose_model("ucav",model,"hit_explosive",0.4),"impact alias")
                check(Models.pose_model("ucav",model,"destroy",0.8),"destroy alias")
                check(not Models.pose_model("ucav",model,"move",0.5),"wreck move denied")
                Models.restore_model_pose("ucav",model)
                check(int(model.get_meta("a04_damage"))==4,"restore does not repair")
                model.free()
    var cells:Dictionary={}
    for x in range(14):
        for y in range(2):
            cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
    cells[Vector2i(13,1)]={"kind":"plain","seen":true,"visible":false}
    var fleet:Array=[]
    for i in range(10):
        fleet.append(unit("a04_%d"%i,Vector2i(i,0),[8,6,3,1][mini(i,3)]))
    fleet.append(unit("hidden",Vector2i(13,1),8,1))
    fleet.append(unit("dead",Vector2i(12,1),0,1))
    var board:=Node3D.new()
    root.add_child(board)
    var state:Dictionary={"units":fleet}
    var prior:Dictionary=state.duplicate(true)
    var counters:Dictionary=Terrain._make_units(board,state,cells,"a04_0",0)
    check(counters.get("a04_visible")==10 and counters.get("a04_lod8")==8,"bounded detailed visible slots")
    for i in range(10):
        var actor:=board.get_node_or_null("Unidad3D_a04_%d"%i) as Node3D
        check(Art.has_model(actor),"dedicated tactical actor")
        if Art.has_model(actor):
            check(actor.get_meta("a04_lod")== (8 if i<8 else 6),"tactical LOD")
            check(actor.get_meta("a04_damage")==mini(i,3),"living damage stage")
            check(actor.get_meta("visual_layer")=="air" and actor.scale.is_equal_approx(Vector3.ONE*0.4),"air layer and scale")
            check(actor.get_meta("cell")==Vector2i(i,0) and actor.get_meta("selected")== (i==0),"board metadata")
    check(not board.has_node("Unidad3D_hidden") and not board.has_node("Unidad3D_dead"),"fog/dead allocation forbidden")
    check(state==prior,"no tactical state mutation")
    board.free()
    fleet_budget()
    root.size=Vector2i(1280,720)
    var studio:Control=(load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene).instantiate()
    root.add_child(studio)
    await process_frame
    await process_frame
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find("ucav")
    check(index>=0 and index<picker.item_count and picker.get_item_text(index).contains("A04"),"common selector")
    for alias in ["a04","ucav","dron_combate"]:
        check(studio.call("_studio_role_from_link_key",alias)=="ucav","allowlisted alias "+alias)
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    var actor:=studio.get("model_root") as Node3D
    check(Art.has_model(actor),"real common viewport actor")
    if not Art.has_model(actor):
        studio.free()
        quit(1)
        return
    check(actor.get_meta("a04_lod")==13,"hero default")
    var web:Dictionary=studio.call("_a04_web_snapshot")
    check(web.get("role")=="ucav" and web.get("native_viewport")==true and web.get("same_selector")==true and web.get("revision")==Art.REVISION and web.get("actor")==str(actor.get_instance_id()),"read-only Web receipt identifies native viewport")
    check(web.get("holder",[]).size()==4 and web.get("buttons",{}).size()>=12,"Web receipt includes actual control geometry")
    check(JSON.stringify(web).length()>0,"Web receipt serializable")
    await framing(studio,actor)
    studio.call("_rotate",75.0)
    studio.call("_change_zoom",1)
    studio.call("_reset_camera")
    check(is_equal_approx(float(studio.get("_yaw")),200.0) and is_equal_approx(actor.rotation_degrees.y,200.0) and is_equal_approx(float(studio.get("_zoom")),1.0),"A04 reset restores forward-quarter view")
    var controller=studio.get("_a04_control")
    var inventory:Control=studio.get("studio_animation_inventory")
    for action in ["a04_move","a04_attack","a04_impact","a04_lod6","a04_lod8","a04_lod13","damage_0","damage_1","damage_2","damage_3","damage_4","a04_wreck","stop"]:
        var found:bool=false
        for node in inventory.find_children("*","Button",true,false):
            if node.get_meta("a04_native_action","")==action:
                found=true
        check(found,"native option "+action)
    for faction in range(8):
        studio.call("_on_faction",faction)
        check(studio.get("model_root")==actor and actor.get_meta("a04_faction")==faction,"same actor paint")
    for action in ["a04_move","a04_attack","a04_impact"]:
        click(studio,action)
        controller.advance(0.31)
        click(studio,action)
        var before:Dictionary=controller.snapshot()
        var transform:Transform3D=actor.get_node("Airframe").transform
        check(before.get("paused")==true and float(before.get("progress"))>0.0,"paused actual pose")
        await process_frame
        check(controller.snapshot()==before,"paused frame stays stationary")
        var paused_web:Dictionary=studio.call("_a04_web_snapshot")
        check(paused_web.get("playback",{}).get("paused")==true and paused_web.get("playback",{}).get("progress")==before.get("progress"),"Web receipt tracks real pause")
        click(studio,"a04_lod6")
        actor=studio.get("model_root")
        var swapped:Dictionary=controller.snapshot()
        check(swapped.get("playback_id")==before.get("playback_id") and swapped.get("progress")==before.get("progress") and swapped.get("paused")==true,"LOD keeps identity and phase")
        check((actor.get_node("Airframe") as Node3D).transform.is_equal_approx(transform),"LOD keeps pose")
        var swapped_web:Dictionary=studio.call("_a04_web_snapshot")
        check(swapped_web.get("actor")==str(actor.get_instance_id()) and swapped_web.get("lod")==6 and swapped_web.get("pose")==paused_web.get("pose") and swapped_web.get("playback",{}).get("playback_id")==before.get("playback_id"),"Web receipt tracks actual LOD and preserves pose")
        studio.call("_on_faction",3)
        check(controller.snapshot()==swapped,"repaint keeps playback")
        click(studio,action)
        controller.advance(100.0)
        var done:Dictionary=controller.snapshot()
        check(done.get("completed_id")==before.get("playback_id") and not done.get("playing"),"natural completion")
        click(studio,"a04_lod13")
        actor=studio.get("model_root")
    for stage in range(5):
        click(studio,"damage_%d"%stage)
        check(actor.get_meta("a04_damage")==stage,"studio damage")
        var damage_web:Dictionary=studio.call("_a04_web_snapshot")
        check(damage_web.get("playback",{}).get("damage")==stage and damage_web.get("smoke")== (5 if stage>=2 else 0) and damage_web.get("flame")== (stage>=3),"Web receipt reflects actual visible damage")
    click(studio,"a04_attack")
    check(not controller.snapshot().get("playing"),"wreck cannot attack")
    click(studio,"a04_wreck")
    check(controller.snapshot().get("playing")==true and controller.snapshot().get("action")=="wreck","Studio destruction replay starts")
    controller.advance(0.6)
    click(studio,"a04_wreck")
    var fall:Dictionary=controller.snapshot()
    var fall_transform:Transform3D=(actor.get_node("Airframe") as Node3D).transform
    check(fall.get("paused")==true and fall.get("damage")==4,"Studio destruction pauses")
    click(studio,"a04_lod8")
    actor=studio.get("model_root")
    check((actor.get_node("Airframe") as Node3D).transform.is_equal_approx(fall_transform) and controller.snapshot().get("playback_id")==fall.get("playback_id"),"Studio destruction LOD preserves fall")
    click(studio,"a04_wreck")
    controller.advance(10.0)
    check(controller.snapshot().get("completed_id")==fall.get("playback_id") and actor.get_meta("a04_damage")==4,"Studio fall settles D4")
    click(studio,"a04_lod13")
    actor=studio.get("model_root")
    click(studio,"damage_0")
    check(actor.get_meta("a04_damage")==0,"studio repair")
    click(studio,"a04_move")
    click(studio,"stop")
    check(not controller.snapshot().get("playing"),"stop")
    picker.select(25)
    picker.item_selected.emit(25)
    await process_frame
    check(controller.snapshot().get("actor_id")==0,"role change releases control")
    check(studio.get("_role")=="submarine","old selector still works")
    check((studio.call("_a04_web_snapshot") as Dictionary).is_empty(),"Web receipt absent for other roles")
    studio.free()
    if failures==0:
        print("PASS A04 SHARED STUDIO AND TACTICAL FACTORY")
    quit(0 if failures==0 else 1)
