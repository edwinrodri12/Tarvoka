extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A03LoiteringArtV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
var failures:int=0
var cases:int=0

func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    cases+=1
    if not ok:
        failures+=1
        push_error("A03 SHARED: "+label)

func unit(id:String,cell:Vector2i,hp:int,faction:int)->Dictionary:
    return {"id":id,"role":"loitering","domain":"air","target_domains":["ground"],"pos":cell,"hp":hp,"faction":faction}

func tactical()->void:
    var cells:Dictionary={}
    for y in range(8):
        for x in range(10):
            cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
    var fleet:Array=[]
    for i in range(32):
        fleet.append(unit("a03_%d"%i,Vector2i(i%8,floori(float(i)/8.0)),2 if i%2==0 else 1,i%2))
    for i in range(8):
        var hidden:=Vector2i(i,7)
        cells[hidden]["visible"]=false
        fleet.append(unit("hidden_%d"%i,hidden,2,1))
        fleet.append(unit("dead_%d"%i,Vector2i(i,6),0,0))
    var state:Dictionary={"units":fleet}
    var prior:Dictionary=state.duplicate(true)
    var board:=Node3D.new()
    root.add_child(board)
    var counts:Dictionary=Terrain._make_units(board,state,cells,"a03_0",0)
    check(counts.get("a03_visible")==32 and counts.get("a03_lod8")==8,"public fleet and capped detailed slots")
    var mesh_pool:Dictionary={}
    var paints:Dictionary={}
    var total:int=0
    for i in range(32):
        var actor:=board.get_node_or_null("Unidad3D_a03_%d"%i) as Node3D
        check(Art.has_model(actor),"native tactical actor")
        if not Art.has_model(actor):
            continue
        var lod:int=8 if i<8 else 6
        check(actor.get_meta("a03_lod")==lod and actor.get_meta("a03_stage")== (0 if i%2==0 else 3),"tactical detail and living damage")
        check(actor.get_meta("visual_layer")=="air" and actor.position.y>=2.45 and actor.scale.is_equal_approx(Vector3.ONE*0.42),"aerial representation")
        check(actor.get_meta("selected")== (i==0),"selection metadata")
        var triangles:int=0
        for child in actor.get_node("Airframe").get_children():
            var part:=child as MeshInstance3D
            mesh_pool[part.mesh]=true
            triangles+=int(part.mesh.get_faces().size()/3)
            var mat:=part.material_override as StandardMaterial3D
            check(mat.albedo_texture==null and mat.roughness_texture==null,"no hero texture in tactical fleet")
        var shell:StandardMaterial3D=(actor.get_node("Airframe/Shell") as MeshInstance3D).material_override as StandardMaterial3D
        check(not paints.has(shell),"independent actor finish")
        paints[shell]=true
        check(triangles==(640 if lod==8 else 512),"exact tactical structure budget")
        total+=triangles
    check(mesh_pool.size()==12 and paints.size()==32 and total==17408,"shared meshes and bounded fleet budget")
    for i in range(8):
        check(not board.has_node("Unidad3D_hidden_%d"%i) and not board.has_node("Unidad3D_dead_%d"%i),"hidden/dead actors never allocated")
    check(state==prior,"public factory does not mutate battle state")
    board.free()

func click(studio:Control,action:String)->void:
    var inventory:Control=studio.get("studio_animation_inventory")
    for node in inventory.find_children("*","Button",true,false):
        if node.get_meta("a03_native_action","")==action:
            (node as Button).pressed.emit()
            return
    check(false,"missing action "+action)

func projected(actor:Node3D,cam:Camera3D)->Rect2:
    var low:=Vector2(INF,INF)
    var high:=Vector2(-INF,-INF)
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        for point in part.mesh.get_faces():
            var pixel:Vector2=cam.unproject_position(part.to_global(point))
            low=low.min(pixel)
            high=high.max(pixel)
    return Rect2(low,high-low)

func framing(studio:Control,actor:Node3D)->void:
    var cam:Camera3D=studio.get("camera")
    var view:SubViewport=studio.get("preview")
    var holder:SubViewportContainer=studio.get("model_holder")
    var stretch:bool=holder.stretch
    var old_size:Vector2i=view.size
    var old_yaw:float=studio.get("_yaw")
    holder.stretch=false
    studio.set("_zoom",1.0)
    for dimensions in [Vector2i(960,720),Vector2i(530,390),Vector2i(350,600)]:
        view.size=dimensions
        await process_frame
        await process_frame
        var aspect:float=float(dimensions.x)/float(dimensions.y)
        var expected:float=maxf(3.9,4.3/aspect)*(aspect if cam.keep_aspect==Camera3D.KEEP_WIDTH else 1.0)
        check(is_equal_approx(cam.size,expected),"resize signal camera fit")
        for yaw in [0.0,45.0,90.0,135.0,180.0,225.0,270.0,315.0]:
            actor.rotation_degrees.y=yaw
            for pose in [["idle",0.0,0],["move",0.5,0],["idle",0.5,3],["destroy",0.12,4],["destroy",0.5,4]]:
                check(Art.pose(actor,pose[0],pose[1],pose[2]),"projection pose")
                var rect:Rect2=projected(actor,cam)
                var area:=Vector2(dimensions)
                check(rect.position.is_finite() and rect.size.is_finite() and rect.position.x>=area.x*0.02 and rect.position.y>=area.y*0.02 and rect.end.x<=area.x*0.98 and rect.end.y<=area.y*0.98,"actual visible vertices unclipped")
                check(is_equal_approx(cam.size,expected),"stable camera across animation")
        actor.rotation_degrees.y=old_yaw
        Art.pose(actor,"idle",0.0,0)
    holder.stretch=stretch
    if not stretch:
        view.size=old_size
    await process_frame
    studio.call("_update_camera")

func action_button(studio:Control,key:String)->Button:
    var inventory:Control=studio.get("studio_animation_inventory")
    for node in inventory.find_children("*","Button",true,false):
        var button:=node as Button
        if str(button.get_meta("a03_native_action",""))==key:
            return button
    return null

func _run()->void:
    tactical()
    root.size=Vector2i(1280,720)
    var studio:Control=(load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene).instantiate()
    root.add_child(studio)
    await process_frame
    await process_frame
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find("loitering")
    check(Models.ROLES.find("ucav")==26 and Models.ROLES.find("transport_heli")==27 and index==28 and index<picker.item_count and picker.get_item_text(index).contains("A03"),"stable A04/A06 indices and appended A03 selector")
    for alias in ["a03","loitering","municion_merodeadora"]:
        check(studio.call("_studio_role_from_link_key",alias)=="loitering","fixed link alias")
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    var actor:=studio.get("model_root") as Node3D
    check(Art.has_model(actor),"actual common viewport actor")
    if not Art.has_model(actor):
        studio.free()
        quit(1)
        return
    studio.set_process(false)
    check(actor.get_meta("a03_lod")==13 and is_equal_approx(float(studio.get("_yaw")),200.0),"hero default")
    await framing(studio,actor)
    var controller=studio.get("_a03_control")
    var original_move:=action_button(studio,"a03_move")
    check(original_move!=null and not original_move.disabled and original_move.text=="Vuelo","ready flight control")
    click(studio,"a03_move")
    check(original_move.text=="Pausar vuelo","active flight label")
    controller.advance(0.6)
    click(studio,"a03_move")
    var paused:Dictionary=controller.snapshot()
    var transform:Transform3D=(actor.get_node("Airframe") as Node3D).transform
    check(paused.get("paused")==true and is_equal_approx(float(paused.get("progress")),0.25),"actual button pause")
    check(original_move.text=="Continuar vuelo","paused flight label")
    click(studio,"a03_lod8")
    actor=studio.get("model_root") as Node3D
    check(actor.get_meta("a03_lod")==8 and controller.snapshot().get("playback_id")==paused.get("playback_id") and controller.snapshot().get("paused")==true,"actual LOD replacement retains phase")
    check((actor.get_node("Airframe") as Node3D).transform.is_equal_approx(transform),"same visual pose")
    check(action_button(studio,"a03_move")==original_move and original_move.text=="Continuar vuelo","LOD keeps the same paused control")
    for faction in range(8):
        studio.call("_on_faction",faction)
        check(studio.get("model_root")==actor and actor.get_meta("a03_faction")==faction and controller.snapshot().get("paused")==true,"in-place repaint")
    click(studio,"a03_move")
    controller.advance(100.0)
    check(controller.snapshot().get("completed_id")==paused.get("playback_id"),"natural completion")
    click(studio,"a03_impact")
    controller.advance(0.5)
    click(studio,"stop")
    check(not controller.snapshot().get("playing"),"stop through real button")
    for stage in range(5):
        click(studio,"damage_%d"%stage)
        check(actor.get_meta("a03_stage")==stage,"native damage control")
    var before_blocked:Dictionary=controller.snapshot()
    check(original_move.disabled and action_button(studio,"a03_impact").disabled and not action_button(studio,"a03_destroy").disabled,"retired actor action availability")
    check(not controller.trigger("move") and controller.snapshot()==before_blocked,"retired actor cannot move")
    click(studio,"a03_destroy")
    check(controller.snapshot().get("playing")==true and (actor.get_node("Airframe") as Node3D).visible,"destruction replay initial phase")
    controller.advance(0.9)
    click(studio,"a03_destroy")
    click(studio,"a03_lod6")
    actor=studio.get("model_root") as Node3D
    check(controller.snapshot().get("paused")==true and not (actor.get_node("Airframe") as Node3D).visible,"destruction pause across LOD")
    click(studio,"a03_destroy")
    controller.advance(100.0)
    click(studio,"damage_0")
    check((actor.get_node("Airframe") as Node3D).visible and actor.get_meta("a03_stage")==0,"explicit repair")
    check(not original_move.disabled and not action_button(studio,"a03_impact").disabled and original_move.text=="Vuelo","repair restores action availability")
    # Actual Studio process callback uses the controller's ambient clock.
    click(studio,"damage_3")
    studio.call("_process",0.6)
    check(is_equal_approx(float(controller.snapshot().ambient_phase),0.25),"Studio drives one ambient clock")
    var puff:=actor.get_node("Effects/Puff_0") as MeshInstance3D
    var ambient_pose:Transform3D=puff.transform
    click(studio,"a03_lod13")
    actor=studio.get("model_root") as Node3D
    puff=actor.get_node("Effects/Puff_0") as MeshInstance3D
    check(actor.get_meta("a03_lod")==13 and puff.transform.is_equal_approx(ambient_pose) and is_equal_approx(float(controller.snapshot().ambient_phase),0.25),"actual Studio ambient pose survives LOD")
    click(studio,"damage_0")
    click(studio,"a03_move")
    studio.call("_process",100.0)
    check(controller.snapshot().playing and is_equal_approx(float(controller.snapshot().progress),0.5),"slow Studio frame cannot skip playback")
    studio.call("_process",100.0)
    check(not controller.snapshot().playing,"second Studio frame completes playback")
    check(original_move.text=="Vuelo","natural completion restores flight label")
    # Shared selector ownership: A03 -> A06 -> A03 while motion is active.
    click(studio,"a03_move")
    controller.advance(0.3)
    check(controller.snapshot().get("playing")==true,"A03 motion before transport handoff")
    var old_a03:WeakRef=weakref(actor)
    var shared_viewport:SubViewport=studio.get("preview")
    var a06_index:int=Models.ROLES.find("transport_heli")
    picker.select(a06_index)
    picker.item_selected.emit(a06_index)
    await process_frame
    var transport_actor:=studio.get("model_root") as Node3D
    check(is_instance_valid(transport_actor) and transport_actor.has_meta("tarvoka_a06_transport_v1"),"native transport on common selector")
    check(controller.snapshot().get("actor_id")==0 and bool(studio.get("_a06_camera_owned")),"A03 playback released; A06 owns camera")
    await process_frame
    check(old_a03.get_ref()==null,"old A03 actor retired")
    studio.call("_studio_run_animation","a06_load")
    check(studio.get("_a06_tween")!=null,"A06 ramp motion before handoff")
    var old_a06:WeakRef=weakref(transport_actor)
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    actor=studio.get("model_root") as Node3D
    check(Art.has_model(actor) and actor.get_meta("a03_lod")==13 and actor.get_meta("a03_stage")==0,"A03 restored with intact hero defaults")
    check(not bool(studio.get("_a06_camera_owned")) and studio.get("_a06_tween")==null and (studio.get("_a06_camera_saved") as Dictionary).is_empty(),"A06 camera and motion released")
    check((studio.call("_a06_entry_evidence") as Dictionary).is_empty() and (studio.call("_a06_web_controls_snapshot") as Dictionary).is_empty(),"no stale transport receipts")
    check(studio.get("preview")==shared_viewport and studio.get("role_picker")==picker,"single shared selector and viewport")
    await process_frame
    check(old_a06.get_ref()==null,"old transport actor retired")
    picker.select(25)
    picker.item_selected.emit(25)
    await process_frame
    check(controller.snapshot().get("actor_id")==0 and studio.get("_role")=="submarine","role change clears playback, existing selector preserved")
    studio.free()
    if failures==0:
        print("PASS A03 SHARED STUDIO AND TACTICAL: "+str(cases)+" checks")
    quit(0 if failures==0 else 1)
