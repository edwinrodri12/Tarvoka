extends "res://tests/test_a08_conformal_fin_panels.gd"
const PanelFinish=preload("res://scripts/ui/A08FinPanelFinishPrototype.gd")
const FINISH_OUT:String="res://build/qa/a08-fin-panel-finish"

func finish_proof(proof:Dictionary)->void:
    check(proof.get("triangle_delta",-1)==0 and proof.get("mesh_delta",-1)==0 and proof.get("material_delta")==1 and proof.get("texture_delta")==2,"bounded material only")
    check(proof.get("size",[])==[128,128] and proof.get("decoded_texture_bytes")==174760,"two shared mipmapped atlases")
    var panels:Array=proof.get("panels",[])
    check(panels.size()==2,"exact pair")
    for p in panels:check(p["triangles"]*3==p["uv_count"] and p["opaque"],"all panel vertices mapped")

func finish_variants()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            if lod==13:check(ProfileStack.set_level(model,6),"satin predecessor")
            var base:=snapshot(model)
            check(not PanelFinish.apply(model) and snapshot(model)==base,"reject absent geometry predecessor")
            if lod<13:
                rows.append({"lod":lod,"faction":faction,"active":false})
                model.free()
                continue
            check(Fin.apply(model),"certified conformal fins")
            var before:=snapshot(model)
            var untouched:=fin_state(model)
            if not PanelFinish.apply(model):
                check(false,"fin finish preflight "+str(faction))
                model.free()
                continue
            var proof:=PanelFinish.evidence(model)
            finish_proof(proof)
            check(fin_state(model)==untouched,"all other meshes and materials unchanged")
            var active:=snapshot(model)
            for side in [-1,1]:
                var path:String="Airframe/Fin_%d/FinStripe"%side
                var part:=stripe(model,side)
                var original:Mesh=before[path][0]
                var old:Array=original.surface_get_arrays(0)
                var revised:Array=part.mesh.surface_get_arrays(0)
                for slot in range(Mesh.ARRAY_MAX):
                    if slot!=Mesh.ARRAY_TEX_UV:check(old[slot]==revised[slot],"exact unchanged non-UV buffer")
                check(part.mesh.get_aabb()==original.get_aabb() and part.mesh.get_faces()==original.get_faces(),"same geometry")
            check(not PanelFinish.apply(model) and not Fin.restore(model) and snapshot(model)==active,"duplicate and out-of-order operations rejected")
            for damage in range(5):
                check(Art.pose(model,"idle",0.0,damage) and not PanelFinish.evidence(model).is_empty(),"damage preserves finish")
            for action in ["move","attack","impact"]:
                check(Art.pose(model,action,0.35,0) and not PanelFinish.evidence(model).is_empty(),"animation preserves finish")
            check(Art.pose(model,"idle",0.0,0),"repair")
            if faction==-1:
                var right:=stripe(model,1)
                var valid:Material=right.material_override
                right.material_override=before["Airframe/Fin_1/FinStripe"][1]
                var corrupt:=snapshot(model)
                check(not PanelFinish.restore(model) and snapshot(model)==corrupt,"atomic rejection of corrupted right panel")
                right.material_override=valid
            check(PanelFinish.restore(model) and snapshot(model)==before and not model.has_meta(PanelFinish.BANK),"exact conformal predecessor restored")
            check(Fin.restore(model) and snapshot(model)==base,"exact satin predecessor restored")
            rows.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            model.free()
    return rows

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(FINISH_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence output")
    var rows:=finish_variants()
    check(rows.size()==27,"complete variant matrix")
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await select_catalog(studio,"bomber")
    check(studio.call("_a08_set_review_mode","satin"),"real Studio satin")
    var model:=studio.get("model_root") as Node3D
    studio.set_process(false)
    model.rotation_degrees.y=0.0
    await process_frame
    check(Fin.apply(model),"actual conformal fin predecessor")
    var reference:=_world_corners(model)
    var left_points:=nose_corners(stripe(model,-1))
    var right_points:=nose_corners(stripe(model,1))
    var before_state:=snapshot(model)
    var before:=await matrix_capture(studio,model,reference,"before",folder)
    var macro_before:=await fin_macro(studio,model,"before",folder)
    var candidate:Dictionary={}
    var proof:Dictionary={}
    var rects:Dictionary={}
    if PanelFinish.apply(model):
        proof=PanelFinish.evidence(model)
        finish_proof(proof)
        candidate=await matrix_capture(studio,model,reference,"candidate",folder)
        var left:=projection_rects(studio,reference,left_points,candidate["frames"])
        var right:=projection_rects(studio,reference,right_points,candidate["frames"])
        for angle in ANGLES:rects[angle]=[left[angle],right[angle]]
        var macro_candidate:=await fin_macro(studio,model,"candidate",folder)
        check(macro_before==macro_candidate and before["frames"]==candidate["frames"],"fixed cameras")
        var bm:Dictionary=before["metrics"]
        var cm:Dictionary=candidate["metrics"]
        check(bm["triangles"]==5860 and cm["triangles"]==bm["triangles"],"zero geometry growth")
        for k in ["visible_meshes","normal_mapped_meshes","transparent_meshes"]:check(bm[k]==cm[k],"unchanged "+k)
        check(cm["distinct_override_materials"]==bm["distinct_override_materials"]+1 and cm["textured_meshes"]==bm["textured_meshes"]+2 and cm["unique_texture_count"]==bm["unique_texture_count"]+2 and cm["image_payload_bytes"]==bm["image_payload_bytes"]+174760,"exact resource cost")
        check(PanelFinish.restore(model) and snapshot(model)==before_state,"exact restored Studio actor")
    else:check(false,"Studio finish rejected")
    var restored:=await matrix_capture(studio,model,reference,"restored",folder)
    var macro_restored:=await fin_macro(studio,model,"restored",folder)
    check(before==restored and macro_before==macro_restored,"exact restored metrics and cameras")
    var receipt:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(receipt!=null,"receipt")
    if receipt!=null:
        receipt.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":rows,"proof":proof,"before":before,"candidate":candidate,"restored":restored,"rects":rects,"macros":macro_before,"failures":failures},"  "))
        receipt.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 FIN PANEL FINISH")
    quit(0 if failures==0 else 1)
