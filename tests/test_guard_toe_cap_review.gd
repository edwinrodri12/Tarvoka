extends "res://tests/test_guard_boot_upper_review.gd"
const ToeCap=preload("res://scripts/ui/InfantryGuardToeCapReview.gd")
const TOE_OUT:String="res://build/qa/guard-toe-cap"

func _toe_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(TOE_OUT+"/"+label+".png")==OK,"toe capture")
    return im.get_data()

# Sample the visible toe in a true front orthographic projection of both
# actual meshes. An upper surface in front of the toe hides that sample.
func _toe_profile(actor:Node3D,part:MeshInstance3D)->Dictionary:
    var original:Dictionary=ToeCap.canonical(actor,part)
    if original.is_empty():return {}
    var fit:Dictionary=ToeCap._fit(actor,part,original["mesh"],original["transform"])
    if fit.is_empty():return {}
    var side:int=-1 if str(part.name).ends_with("_-1") else 1
    var upper:MeshInstance3D=actor.find_child("V2_BotaMoldeada_%d"%side,true,false) as MeshInstance3D
    if not is_instance_valid(upper):return {}
    var floor_y:float=fit["floor"]
    var center:float=0.0
    var highest:float=0.0
    for column in range(-10,11):
        var x:float=fit["width"]*float(column)/10.0
        var exposed:float=0.0
        for sample in range(108,-1,-1):
            var y:float=floor_y+float(sample)*.001
            var front:float=ToeCap._front(part.mesh,part.transform,y,x)
            var boot:float=ToeCap._front(upper.mesh,upper.transform,y,x)
            if is_finite(front) and front<boot-.00001:
                exposed=y-floor_y
                break
        if column==0:center=exposed
        highest=maxf(highest,exposed)
    return {"center":center,"highest":highest,"side_peak":highest-center}

func _profile_gate(proof:Dictionary)->bool:
    return not proof.is_empty() and proof.get("center",0.0)>=.097 and proof.get("side_peak",1.0)<=.0071

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TOE_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not ToeCap.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not UpperBoot.select(actor,true) or not BadgeSoles.select(actor,true):
            check(false,"boot base");actor.free();continue
        var base:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        if not ToeCap.select(actor,true):
            check(false,"toe cap");actor.free();continue
        var active:Dictionary=_state(actor)
        var keys:Array[String]=[]
        var fits:Array[Dictionary]=[]
        var delta:int=0
        var profiles:Dictionary={}
        for label in ToeCap.PIECES:
            var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            var key:String=str(actor.get_path_to(p))
            keys.append(key)
            var old:Dictionary=ToeCap.canonical(actor,p)
            check(not old.is_empty() and UpperBoot._closed(p.mesh as ArrayMesh),"closed molded cap")
            var fit:Dictionary=ToeCap._fit(actor,p,old["mesh"],old["transform"])
            check(not fit.is_empty(),"valid seating")
            var box:AABB=p.transform*p.mesh.get_aabb()
            check(box.position.z>=fit["sole_box"].position.z and box.position.y<fit["sole_box"].end.y and box.position.y>=fit["sole_box"].position.y,"inside sole envelope and embedded")
            delta+=160-int(old["mesh"].get_faces().size()/3)
            fits.append({"overhang":fit["old_overhang"],"clearance":fit["clearance"],"sole_overlap":fit["sole_overlap"],"upper_overlap":fit["back"]-fit["original_front"]})
        var changed:int=0
        for key in base:
            if base[key]==active[key]:continue
            changed+=1
            check(key in keys and base[key]["transform"]==active[key]["transform"] and base[key]["material"]==active[key]["material"],"only toe geometry")
        check(changed==2 and _visible_triangles(actor)==budget+delta and delta<=0,"non-increasing geometry budget")
        if faction==0:
            for label in ToeCap.PIECES:
                var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
                var proof:Dictionary=_toe_profile(actor,part)
                check(_profile_gate(proof),"rounded upper continuous visible toe profile "+label+" "+str(proof))
                profiles[label+"_rounded"]=proof
        check(BadgeSoles.select(actor,false) and UpperBoot.select(actor,false),"adjacent layers independently restored")
        if faction==0:
            for label in ToeCap.PIECES:
                var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
                var proof:Dictionary=_toe_profile(actor,part)
                check(_profile_gate(proof),"original upper continuous visible toe profile "+label+" "+str(proof))
                profiles[label+"_original"]=proof
        check(ToeCap.select(actor,false) and ToeCap.select(actor,true),"toe supported by original boot")
        check(UpperBoot.select(actor,true) and BadgeSoles.select(actor,true) and _state(actor)==active,"exact warm combined restore")
        check(ToeCap.select(actor,false) and _state(actor)==base,"exact toe restore")
        check(ToeCap.select(actor,true) and _state(actor)==active,"warm toe")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"contact")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            for key in keys:
                var part:MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
                check(part.mesh.get_instance_id()==active[key]["mesh"] and part.material_override.get_instance_id()==active[key]["material"],"retained")
        rows.append({"faction":faction,"parts":2,"poses":poses,"damage":5,"triangle_delta":delta,"fits":fits,"profiles":profiles,"texture_bytes":0})
        actor.free()
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:quit(1);return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native studio")
    var actor:Node3D=studio.model_root
    check(_leg_press(studio,"Suelas PBR") and _leg_press(studio,"Botas curvas PBR"),"native boot layers")
    await process_frame
    await process_frame
    studio.set_process(false)
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var center:Vector3=Vector3.ZERO
    for label in ToeCap.PIECES:
        var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        center+=p.to_global(p.mesh.get_aabb().get_center())
    center*=.5
    var views:Dictionary={}
    for spec in [[Vector3(0,.18,-1),"front"],[Vector3(.9,.18,-.4),"oblique"],[Vector3(-.9,.18,-.4),"opposite"]]:
        var label:String=spec[1]
        var direction:Vector3=(actor.global_transform.basis*(spec[0] as Vector3)).normalized()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=.6
        camera.near=.05
        camera.far=100.0
        camera.global_position=center+direction*6.0
        camera.look_at(center,Vector3.UP)
        var region:=Rect2i()
        for name in ToeCap.PIECES:
            var p:MeshInstance3D=actor.find_child(name,true,false) as MeshInstance3D
            var rect:Rect2i=_pack_rect(p,camera,view.size)
            region=rect if not region.has_area() else region.merge(rect)
        var base:Dictionary=_state(actor)
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var before:PackedByteArray=await _toe_frame(view,label+"_original")
        check(_leg_press(studio,"Punteras ajustadas") and actor.has_meta(ToeCap.FLAG),"native toe")
        for name in ToeCap.PIECES:
            var p:MeshInstance3D=actor.find_child(name,true,false) as MeshInstance3D
            region=region.merge(_pack_rect(p,camera,view.size))
        var after:PackedByteArray=await _toe_frame(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized toe raster")
        check(_leg_press(studio,"Punteras ajustadas") and not actor.has_meta(ToeCap.FLAG) and _state(actor)==base,"native restore")
        check(studio.model_root==actor and studio.preview==view and camera.global_transform==pose and camera.size==zoom,"same actor and camera")
        var restored:PackedByteArray=await _toe_frame(view,label+"_restored")
        check(restored==before,"exact raster")
        views[label]=proof
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("toe_cap",{}).get("label_fits")==true,"mobile label")
    check(_leg_press(studio,"Punteras ajustadas") and actor.has_meta(ToeCap.FLAG),"mobile activation")
    check(_leg_press(studio,"Punteras ajustadas") and not actor.has_meta(ToeCap.FLAG),"mobile restore")
    studio.free()
    var file:FileAccess=FileAccess.open(TOE_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true},"  "))
        file.close()
    if failures==0:print("PASS GUARD TOE CAP")
    quit(0 if failures==0 else 1)
