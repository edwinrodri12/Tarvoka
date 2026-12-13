extends "res://tests/test_guard_uniform_textile_review.gd"
const Badge=preload("res://scripts/ui/InfantryGuardKneeBadgeReview.gd")
const BadgeSoles=preload("res://scripts/ui/InfantryGuardSoleSurfaceReview.gd")
const BADGE_OUT:String="res://build/qa/guard-knee-badge"

func _badge_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(BADGE_OUT+"/"+label+".png")==OK,"badge capture")
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BADGE_OUT))==OK,"output")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Badge.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not LegBevel.select(actor,true):
            check(false,"certified base");actor.free();continue
        var base:Dictionary=_state(actor)
        var triangles:int=_visible_triangles(actor)
        if not Legs.select(actor,true) or not Uniform.select(actor,true) or not BadgeSoles.select(actor,true):
            check(false,"existing layers");actor.free();continue
        var layers:Dictionary=_state(actor)
        if not Badge.select(actor,true):
            check(false,"seated badges");actor.free();continue
        var combined:Dictionary=_state(actor)
        var metrics:Array[Dictionary]=[]
        for label in Badge.PIECES:
            var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            var key:String=str(actor.get_path_to(p))
            var canonical:Dictionary=Badge.canonical(actor,p)
            var seat:Dictionary=Badge._placement(actor,p,canonical["mesh"],canonical["transform"])
            check(not seat.is_empty() and p.transform==seat["target"],"actual seated plane")
            check(p.mesh.get_faces().size()==132 and p.material_override.get_instance_id()==layers[key]["material"],"material and triangles unchanged")
            check(seat["old_gap"]>=.001 and seat["overlap"]>=.00599 and seat["protrusion"]<=.02,"embedded shallow plate")
            metrics.append({"old_gap":seat["old_gap"],"overlap":seat["overlap"],"protrusion":seat["protrusion"],"shift":seat["shift"]})
        var count:int=0
        for key in layers:
            if layers[key]==combined[key]:continue
            count+=1
            var p:MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
            check(str(p.name) in Badge.PIECES,"only badges")
        check(count==2 and layers.size()==combined.size() and _visible_triangles(actor)==triangles,"same node and triangle count")
        check(BadgeSoles.select(actor,false) and Legs.select(actor,false) and Uniform.select(actor,false),"restore neighboring layers with seated badges")
        check(Uniform.select(actor,true) and BadgeSoles.select(actor,true) and Legs.select(actor,true) and _state(actor)==combined,"reapply independent layers")
        check(Badge.select(actor,false) and _state(actor)==layers,"exact original badges")
        check(Badge.select(actor,true) and _state(actor)==combined,"warm candidate")
        var last:MeshInstance3D=actor.find_child(Badge.PIECES[1],true,false) as MeshInstance3D
        var correct:Transform3D=last.transform
        last.position.z-=.001
        var invalid:Dictionary=_state(actor)
        check(not Badge.select(actor,false) and not Legs.select(actor,false) and not Uniform.select(actor,false) and not BadgeSoles.select(actor,false) and _state(actor)==invalid,"bad live badge cannot bypass dependent checks")
        last.transform=correct
        check(Badge.select(actor,false) and BadgeSoles.select(actor,false) and Uniform.select(actor,false) and Legs.select(actor,false) and _state(actor)==base,"full exact restore")
        check(Badge.select(actor,true) and Legs.select(actor,true) and Uniform.select(actor,true) and BadgeSoles.select(actor,true) and _state(actor)==combined,"badge-first activation order")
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
            for label in Badge.PIECES:
                var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
                var key:String=str(actor.get_path_to(p))
                check(p.mesh.get_instance_id()==combined[key]["mesh"] and p.material_override.get_instance_id()==combined[key]["material"],"badge resources retained")
        rows.append({"faction":faction,"parts":2,"poses":poses,"damage":5,"triangle_delta":0,"seats":metrics})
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
    check(_leg_press(studio,"Biselado inferior · comparar") and _leg_press(studio,"Piernas PBR") and _leg_press(studio,"Uniforme PBR"),"existing live options")
    await process_frame
    await process_frame
    studio.set_process(false)
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var center:Vector3=Vector3.ZERO
    for label in Badge.PIECES:
        var p:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
        center+=p.to_global(p.mesh.get_aabb().get_center())
    center*=.5
    var views:Dictionary={}
    for spec in [[Vector3(0,.10,-1),"front"],[Vector3(.9,.10,-.4),"oblique"],[Vector3(-.9,.10,-.4),"opposite"]]:
        var label:String=spec[1]
        var direction:Vector3=(actor.global_transform.basis*(spec[0] as Vector3)).normalized()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=.65
        camera.near=.05
        camera.far=100.0
        camera.global_position=center+direction*6.0
        camera.look_at(center,Vector3.UP)
        var region:=Rect2i()
        for name in Badge.PIECES:
            var p:MeshInstance3D=actor.find_child(name,true,false) as MeshInstance3D
            var rect:Rect2i=_pack_rect(p,camera,view.size)
            region=rect if not region.has_area() else region.merge(rect)
        var baseline:Dictionary=_state(actor)
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var before:PackedByteArray=await _badge_frame(view,label+"_original")
        check(_leg_press(studio,"Insignias ajustadas") and actor.has_meta(Badge.FLAG),"native badge control")
        for name in Badge.PIECES:
            var p:MeshInstance3D=actor.find_child(name,true,false) as MeshInstance3D
            region=region.merge(_pack_rect(p,camera,view.size))
        var after:PackedByteArray=await _badge_frame(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized badge raster")
        check(_leg_press(studio,"Insignias ajustadas") and not actor.has_meta(Badge.FLAG) and _state(actor)==baseline,"native restore")
        check(studio.model_root==actor and studio.preview==view and camera.global_transform==pose and camera.size==zoom,"same actor and camera")
        var restored:PackedByteArray=await _badge_frame(view,label+"_restored")
        check(restored==before,"exact raster restore")
        views[label]=proof
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("knee_badge",{}).get("label_fits")==true,"mobile label fits")
    check(_leg_press(studio,"Insignias ajustadas") and actor.has_meta(Badge.FLAG),"mobile activation")
    check(_leg_press(studio,"Insignias ajustadas") and not actor.has_meta(Badge.FLAG),"mobile restore")
    studio.free()
    var file:FileAccess=FileAccess.open(BADGE_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true},"  "))
        file.close()
    if failures==0:print("PASS GUARD KNEE BADGE SEAT")
    quit(0 if failures==0 else 1)
