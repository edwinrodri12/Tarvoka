extends "res://tests/test_a08_forward_profile_prototype.gd"
const Fin=preload("res://scripts/ui/A08ConformalFinPanelsPrototype.gd")
const FIN_OUT:String="res://build/qa/a08-conformal-fin-panels"

func stripe(model:Node3D,side:int)->MeshInstance3D:
    return model.get_node("Airframe/Fin_%d/FinStripe"%side) as MeshInstance3D

func fin_state(model:Node3D)->Dictionary:
    var state:=snapshot(model)
    for side in [-1,1]:state.erase("Airframe/Fin_%d/FinStripe"%side)
    return state

func fin_proof(proof:Dictionary)->void:
    check(proof.get("triangles_added",0)>0 and proof.get("triangles_added",9999)<=Fin.MAX_EXTRA_TRIANGLES and proof.get("mesh_delta",-1)==0 and proof.get("material_delta",-1)==0,"bounded geometry-only refinement")
    var panels:Array=proof.get("panels",[])
    check(panels.size()==2,"two original stabilizers")
    for panel in panels:
        check(panel.get("sides",[]).size()==2,"two closed surface panels on each fin")
        for side in panel["sides"]:
            check(absf(side["coverage"]-Fin._outline_area())<=0.000002 and side["samples"]>0 and side["support_error"]<=0.00001 and side["boundary"]>=6,"exact clipped support and boundary")

func fin_variants()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            if lod==13:check(ProfileStack.set_level(model,6),"satin predecessor")
            var before:=snapshot(model)
            if lod<13:
                check(not Fin.apply(model) and snapshot(model)==before,"tactical isolation")
                rows.append({"lod":lod,"faction":faction,"active":false})
                model.free()
                continue
            var untouched:=fin_state(model)
            var left:=stripe(model,-1)
            var right:=stripe(model,1)
            var left_mesh:Mesh=left.mesh
            var right_mesh:Mesh=right.mesh
            var left_material:Material=left.material_override
            var right_material:Material=right.material_override
            if not Fin.apply(model):
                check(false,"actual stabilizer preflight "+str(faction))
                model.free()
                continue
            var proof:=Fin.evidence(model)
            fin_proof(proof)
            check(fin_state(model)==untouched and left.mesh!=left_mesh and right.mesh!=right_mesh and left.material_override==left_material and right.material_override==right_material,"only two intended mesh resources changed")
            var left_candidate:Mesh=left.mesh
            var right_candidate:Mesh=right.mesh
            check(not Fin.apply(model) and left.mesh==left_candidate and right.mesh==right_candidate,"duplicate apply no mutation")
            for damage in range(5):
                check(Art.pose(model,"idle",0.0,damage) and left.mesh==left_candidate and right.mesh==right_candidate and left.visible and right.visible,"damage keeps stabilizer panels")
            for action in ["move","attack","impact"]:
                check(Art.pose(model,action,0.35,0) and left.mesh==left_candidate and right.mesh==right_candidate,"animation preserves geometry")
            check(Art.pose(model,"idle",0.0,0),"repair")
            if faction==-1:
                right.mesh=right_mesh
                check(not Fin.restore(model) and left.mesh==left_candidate and model.has_meta(Fin.BANK),"late corruption rejects entire restoration atomically")
                right.mesh=right_candidate
            check(Fin.restore(model) and snapshot(model)==before and not model.has_meta(Fin.BANK),"exact restored actor")
            check(not Fin.restore(model),"duplicate restore rejected")
            if faction==0:
                check(Profile.apply(model),"certified nose composition")
                var combined_nose:Mesh=(model.get_node("Airframe/NoseCap") as MeshInstance3D).mesh
                check(Fin.apply(model) and Fin.restore(model) and (model.get_node("Airframe/NoseCap") as MeshInstance3D).mesh==combined_nose,"independent composition leaves nose active")
                check(Profile.restore(model) and snapshot(model)==before,"combined exact restoration")
            rows.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            model.free()
    return rows

func fin_macro(studio:Control,model:Node3D,tag:String,folder:String)->Dictionary:
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var original:Environment=camera.environment
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#253743")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.76
    camera.environment=env
    var lamps:Dictionary={}
    for node in viewport.find_children("*","Light3D",true,false):
        var lamp:=node as Light3D
        lamps[lamp]=lamp.visible
        lamp.hide()
    var key:=DirectionalLight3D.new()
    key.light_energy=1.2
    key.rotation_degrees=Vector3(-52,-35,0)
    viewport.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.light_energy=0.38
    fill.rotation_degrees=Vector3(-22,145,0)
    viewport.add_child(fill)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.keep_aspect=Camera3D.KEEP_HEIGHT
    camera.near=0.5
    camera.far=24.0
    camera.size=0.78
    var records:Dictionary={}
    for side in [-1,1]:
        var fin:=model.get_node("Airframe/Fin_%d"%side) as Node3D
        var center:Vector3=fin.to_global(Vector3(0,0.25,0.21))
        for angle in ["outer","inner"]:
            var direction:=Vector3(float(side)*(1.0 if angle=="outer" else -1.0),0.22,0.18)
            camera.global_position=center+direction.normalized()*8.0
            camera.look_at(center,Vector3.UP)
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var image:Image=viewport.get_texture().get_image()
            var label:String="%d_%s"%[side,angle]
            check(image!=null and not image.is_empty(),"fin macro")
            if image!=null and not image.is_empty():
                check(image.save_png(folder+"/%s_macro_%s.png"%[tag,label])==OK,"saved fin macro")
            records[label]={"camera":str(camera.global_transform),"size":camera.size}
    key.free()
    fill.free()
    camera.environment=original
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return records

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(FIN_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence output")
    var rows:=fin_variants()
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
    var reference:=_world_corners(model)
    var left_points:=nose_corners(stripe(model,-1))
    var right_points:=nose_corners(stripe(model,1))
    var before_state:=snapshot(model)
    var before:=await matrix_capture(studio,model,reference,"before",folder)
    var macro_before:=await fin_macro(studio,model,"before",folder)
    var candidate:Dictionary={}
    var proof:Dictionary={}
    var rects:Dictionary={}
    if Fin.apply(model):
        proof=Fin.evidence(model)
        fin_proof(proof)
        left_points.append_array(nose_corners(stripe(model,-1)))
        right_points.append_array(nose_corners(stripe(model,1)))
        candidate=await matrix_capture(studio,model,reference,"candidate",folder)
        var left:=projection_rects(studio,reference,left_points,candidate["frames"])
        var right:=projection_rects(studio,reference,right_points,candidate["frames"])
        for angle in ANGLES:rects[angle]=[left[angle],right[angle]]
        var macro_candidate:=await fin_macro(studio,model,"candidate",folder)
        check(macro_before==macro_candidate and before["frames"]==candidate["frames"],"fixed camera")
        var bm:Dictionary=before["metrics"]
        var cm:Dictionary=candidate["metrics"]
        check(bm["triangles"]==5756 and cm["triangles"]-bm["triangles"]==proof["triangles_added"],"exact mesh budget")
        for k in bm:
            if k!="triangles":check(bm[k]==cm[k],"unchanged resource metric "+k)
        check(Fin.restore(model) and snapshot(model)==before_state,"exact restored Studio actor")
    else:check(false,"Studio prototype rejected")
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
    if failures==0:print("PASS A08 CONFORMAL FIN PROTOTYPE")
    quit(0 if failures==0 else 1)
