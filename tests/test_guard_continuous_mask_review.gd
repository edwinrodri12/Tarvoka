extends "res://tests/test_guard_rounded_mask_review.gd"
const Continuous=preload("res://scripts/ui/InfantryGuardContinuousMaskReview.gd")
const CONT_OUT:String="res://build/qa/guard-continuous-mask-review"

# Cross-section at actual world-scaled mesh coordinates under visor.
func _visor_contact(actor:Node3D)->Dictionary:
    var chin:MeshInstance3D=actor.find_child(Jaw.CHIN,true,false) as MeshInstance3D
    var visor:MeshInstance3D=actor.find_child(Face.VISOR,true,false) as MeshInstance3D
    var a:PackedVector3Array=_head_faces(chin)
    var b:PackedVector3Array=_head_faces(visor)
    var upper:float=-INF
    var lower:float=INF
    for p in a:upper=maxf(upper,p.y)
    for p in b:lower=minf(lower,p.y)
    var overlap:float=upper-lower
    if overlap<.002 or overlap>.009:return {}
    var areas:Array[float]=[]
    for i in range(1,4):
        var y:float=lerpf(lower,upper,float(i)/4.0)
        var pa:PackedVector2Array=_section(a,y)
        var pb:PackedVector2Array=_section(b,y)
        if pa.size()<3 or pb.size()<3:return {}
        var area:float=0.0
        for poly in Geometry2D.intersect_polygons(pa,pb):area+=_polygon_area(poly)
        if not is_finite(area) or area<.001:return {}
        areas.append(area)
    return {"overlap_height":overlap,"areas":areas}

func _cont_capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing continuous mask frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(CONT_OUT+"/"+label+".png")==OK,"continuous mask capture "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CONT_OUT))==OK,"output")
    check(Continuous.plate(null)==null,"null plate rejected")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Continuous.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Jaw.apply(actor) or not Mask.apply(actor):
            check(false,"baseline prerequisites")
            actor.free()
            continue
        check(not Continuous.select(actor,true),"rounded prerequisite")
        if not Rounded.select(actor,true) or not HeadComparison.select(actor,true):
            check(false,"rounded and curved visor prerequisites")
            actor.free()
            continue
        var old:Dictionary=_state(actor)
        var triangles:int=_visible_triangles(actor)
        var chin:MeshInstance3D=actor.find_child(Jaw.CHIN,true,false) as MeshInstance3D
        var original:Mesh=chin.mesh
        var visor:MeshInstance3D=actor.find_child(Face.VISOR,true,false) as MeshInstance3D
        visor.hide()
        var invalid:Dictionary=_state(actor)
        check(not Continuous.select(actor,true) and _state(actor)==invalid and not actor.has_meta(Continuous.BANK),"late hidden visor atomic")
        visor.show()
        if not Continuous.select(actor,true):
            check(false,"continuous mask")
            actor.free()
            continue
        var candidate:Dictionary=_state(actor)
        var path:String=str(actor.get_path_to(chin))
        var changed:int=0
        for key in old:
            if old[key]==candidate[key]:continue
            changed+=1
            check(key==path,"only central chin mesh changed")
            for field in ["material","transform","parent","visible"]:
                check(old[key][field]==candidate[key][field],"unchanged "+field)
        check(changed==1 and old.size()==candidate.size() and _visible_triangles(actor)==triangles+148,"bounded central plate geometry")
        var topology:Dictionary=_rounded_topology(chin.mesh as ArrayMesh,192,98,288)
        check(not topology.is_empty(),"closed continuous central plate")
        var contact:Dictionary=_contact_proof(actor)
        var visor_contact:Dictionary=_visor_contact(actor)
        check(not contact.is_empty() and not visor_contact.is_empty(),"both cheek contacts and shallow visor interface")
        check(not Rounded.select(actor,false) and not SurfaceReview.select(actor,true) and _state(actor)==candidate,"incompatible selections atomic")
        check(Continuous.select(actor,false) and chin.mesh==original and _state(actor)==old,"cold restore")
        check(Continuous.select(actor,true) and _state(actor)==candidate,"warm exact reuse")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"grip preserved")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            check(chin.mesh.get_instance_id()==candidate[path]["mesh"],"damage keeps central plate")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"triangle_delta":148,"topology":topology,"cheek_contact":contact,"visor_contact":visor_contact})
        actor.free()
    root.size=Vector2i(1280,720)
    var packed:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        quit(1)
        return
    var studio:Control=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native mask")
    studio.call("_infantry_review_focus",true)
    var actor:Node3D=studio.model_root
    var view:SubViewport=studio.preview
    check(Rounded.select(actor,true) and HeadComparison.select(actor,true) and LowerBody.select(actor,true) and MaskShellReview.select(actor,true),"baseline finishes")
    var views:Dictionary={}
    for spec in [[180.0,"front"],[225.0,"oblique"],[270.0,"side"]]:
        var label:String=spec[1]
        studio.call("_infantry_review_look",spec[0],label)
        var original:Dictionary=_state(actor)
        var camera:Transform3D=studio.camera.global_transform
        var zoom:float=studio.camera.size
        var before:PackedByteArray=await _cont_capture(view,label+"_baseline")
        var region:Rect2i=_head_rect(actor,studio.camera,view.size)
        check(Continuous.select(actor,true),"continuous shape "+label)
        var after:PackedByteArray=await _cont_capture(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"actual local shape difference "+label)
        check(Continuous.select(actor,false) and _state(actor)==original,"exact original resources "+label)
        var restored:PackedByteArray=await _cont_capture(view,label+"_restored")
        check(restored==before and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom,"exact raster and framing "+label)
        views[label]=proof
    studio.free()
    var f:FileAccess=FileAccess.open(CONT_OUT+"/receipt.json",FileAccess.WRITE)
    if f==null:
        check(false,"receipt")
    else:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"scope":"isolated reversible central face plate, not production"},"  "))
        f.close()
    if failures==0:print("PASS GUARD CONTINUOUS MASK REVIEW")
    quit(0 if failures==0 else 1)
