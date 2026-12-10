extends "res://tests/test_a08_forward_profile_prototype.gd"
const Seam=preload("res://scripts/ui/A08NoseSeamPrototype.gd")
const SEAM_OUT:String="res://build/qa/a08-nose-seam"

func seam_proof(proof:Dictionary)->void:
    check(proof.get("triangles_added",0)>0 and proof.get("triangles_added",9999)<=Seam.MAX_EXTRA_TRIANGLES and proof.get("preserved_triangles",0)>=400 and proof.get("mesh_delta",-1)==0 and proof.get("material_delta",-1)==0,"bounded closed transition")
    var radial:Dictionary=proof.get("radial",{})
    var support:Dictionary=proof.get("support",{})
    check(radial.get("samples",0)==1728 and radial.get("min_outer",-INF)>=0.002 and radial.get("min_inner",-INF)>=0.002 and radial.get("crossing_spread",INF)<=0.006,"single narrow crossing of skin")
    check(support.get("support_samples",0)==168 and support.get("support_error",INF)<=0.00001 and support.get("query_error",INF)<=0.0002 and support.get("minimum_seat",-INF)>=0.003 and support.get("minimum_raise",-INF)>=0.015,"all original service supports unchanged")

func seam_variants()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            if lod==13:check(ProfileStack.set_level(model,6),"actual satin predecessor")
            var base:=snapshot(model)
            check(not Seam.apply(model) and snapshot(model)==base,"reject absent rounded predecessor")
            if lod<13:
                rows.append({"lod":lod,"faction":faction,"active":false})
                model.free()
                continue
            check(Profile.apply(model),"certified rounded cap")
            var nose:=model.get_node("Airframe/NoseCap") as MeshInstance3D
            var original:Mesh=nose.mesh
            var original_state:=snapshot(model)
            var other:=snapshot(model,true)
            if not Seam.apply(model):
                check(false,"seam preflight faction "+str(faction))
                model.free()
                continue
            var proof:=Seam.evidence(model)
            seam_proof(proof)
            var candidate:Mesh=nose.mesh
            check(snapshot(model,true)==other and candidate!=original,"only nose mesh changed")
            check(not Seam.apply(model) and not Profile.restore(model) and nose.mesh==candidate,"reject out-of-order restoration")
            for damage in range(5):
                check(Art.pose(model,"idle",0.0,damage) and nose.mesh==candidate and nose.visible,"damage preserves seam")
            for action in ["move","attack","impact"]:
                check(Art.pose(model,action,0.35,0) and nose.mesh==candidate,"action preserves seam")
            check(Art.pose(model,"idle",0.0,0),"repair")
            if faction==-1:
                nose.mesh=original
                check(not Seam.restore(model) and model.has_meta(Seam.BANK),"corrupt reference rejected")
                nose.mesh=candidate
            check(Seam.restore(model) and snapshot(model)==original_state,"exact rounded predecessor restored")
            check(not Seam.restore(model) and Profile.restore(model) and snapshot(model)==base,"exact satin predecessor restored")
            rows.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            model.free()
    return rows

func seam_corners(nose:MeshInstance3D)->PackedVector3Array:
    var bounds:AABB=nose.get_aabb()
    # Includes whole original aft support segment whose triangles were clipped.
    bounds.size.z=bounds.end.z+1.53
    bounds.position.z=-1.53
    var points:=PackedVector3Array()
    for i in range(8):points.append(nose.to_global(bounds.get_endpoint(i)))
    return points

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(SEAM_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"seam evidence output")
    var rows:=seam_variants()
    check(rows.size()==27,"all variants")
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await select_catalog(studio,"bomber")
    check(studio.call("_a08_set_review_mode","satin"),"real satin mode")
    var model:=studio.get("model_root") as Node3D
    studio.set_process(false)
    model.rotation_degrees.y=0.0
    await process_frame
    check(Profile.apply(model),"rounded predecessor")
    var reference:=_world_corners(model)
    var nose:=model.get_node("Airframe/NoseCap") as MeshInstance3D
    var original:=snapshot(model)
    var other:=snapshot(model,true)
    var points:=seam_corners(nose)
    var before:=await matrix_capture(studio,model,reference,"before",folder)
    var macro_before:=await macro_frames(studio,model,"before",folder)
    var candidate:Dictionary={}
    var proof:Dictionary={}
    var rects:Dictionary={}
    if Seam.apply(model):
        proof=Seam.evidence(model)
        seam_proof(proof)
        points.append_array(seam_corners(nose))
        check(snapshot(model,true)==other,"unrelated resources unchanged")
        candidate=await matrix_capture(studio,model,reference,"candidate",folder)
        rects=projection_rects(studio,reference,points,candidate["frames"])
        var macro_candidate:=await macro_frames(studio,model,"candidate",folder)
        check(before["frames"]==candidate["frames"] and macro_before==macro_candidate,"fixed cameras")
        var bm:Dictionary=before["metrics"]
        var cm:Dictionary=candidate["metrics"]
        check(bm["triangles"]==6172 and cm["triangles"]-bm["triangles"]==proof["triangles_added"],"bounded geometry")
        for k in bm:
            if k!="triangles":check(bm[k]==cm[k],"unchanged resource metric "+k)
        check(Seam.restore(model) and snapshot(model)==original,"exact rounded state restored")
    else:check(false,"actual Studio seam rejected")
    var restored:=await matrix_capture(studio,model,reference,"restored",folder)
    var macro_restored:=await macro_frames(studio,model,"restored",folder)
    check(before==restored and macro_before==macro_restored,"exact restored cameras and metrics")
    var receipt:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(receipt!=null,"receipt")
    if receipt!=null:
        receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":rows,"proof":proof,"before":before,"candidate":candidate,"restored":restored,"rects":rects,"macros":macro_before,"failures":failures},"  "))
        receipt.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 NOSE SEAM PROTOTYPE")
    quit(0 if failures==0 else 1)
