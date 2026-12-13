extends "res://tests/test_a08_integral_bastion_matrix.gd"
const Latch=preload("res://scripts/ui/A08WingLatchGeometryPrototype.gd")
const LATCH_OUT:String="res://build/qa/a08-wing-latch-geometry"
const LATCH_PATHS:Array[String]=["Airframe/Wing_-1/V110_AccessCatchFront","Airframe/Wing_-1/V110_AccessCatchRear","Airframe/Wing_1/V110_AccessCatchFront","Airframe/Wing_1/V110_AccessCatchRear"]
const LATCH_MACROS:Array[String]=["left_front","left_rear","right_front","right_rear"]

func readback_fixtures()->void:
    var a:=Vector3(0,0,0)
    var b:=Vector3(1,0,0)
    var c:=Vector3(0,1,0)
    var d:=Vector3(0,0,1)
    var source:=PackedVector3Array([a,b,c,a,c,d])
    check(Latch._readback_matches(source,source),"exact face readback")
    check(Latch._readback_matches(source,PackedVector3Array([c,d,a,b,c,a])),"reordered cyclic faces")
    check(not Latch._readback_matches(source,PackedVector3Array([a,c,b,a,c,d])),"reversed winding rejected")
    check(not Latch._readback_matches(source,PackedVector3Array([a,b,c,a,b,c])),"duplicate replacing face rejected")
    check(not Latch._readback_matches(source,PackedVector3Array([a,b,c])),"missing face rejected")
    check(not Latch._readback_matches(source,PackedVector3Array([a,b,c,a,c,d+Vector3(0.0001,0,0)])),"altered position rejected")

    # Exercise the real ArrayMesh API with off-grid coordinates, not a mock.
    var off_grid:=PackedVector3Array([a+Vector3(0.000037,0,0),b,c])
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for p in off_grid:st.add_vertex(p)
    st.generate_normals()
    var mesh:=st.commit()
    check(Latch._readback_matches(off_grid,Latch._render_faces(mesh)),"actual exact surface vertices")
    check(not Latch._readback_matches(off_grid,mesh.get_faces()),"auxiliary mesh snaps off-grid coordinates")
    check(Latch._readback_matches(Latch._proxy_faces(off_grid),mesh.get_faces()),"actual snapped proxy correspondence")
    var arrays:Array=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([a,b,c,d])
    arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3])
    var indexed:=ArrayMesh.new()
    indexed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    check(Latch._readback_matches(source,Latch._render_faces(indexed)),"actual indexed surface expansion")

func latch_proof(p:Dictionary)->void:
    check(p.get("triangles_added")==256 and p.get("mesh_delta")==0 and p.get("material_delta")==0 and p.get("texture_delta")==0,"exact geometry only")
    var rows:Array=p.get("latches",[])
    check(rows.size()==4,"four actual catches")
    for i in range(rows.size()):
        var row:Dictionary=rows[i]
        check(row.get("path")==LATCH_PATHS[i] and row.get("triangles")==76 and row.get("vertices")==40 and row.get("edges")==114 and row.get("closed")==true,"closed oriented manifold")
        check(row.get("render_faces_exact")==true and row.get("triangle_proxy_exact")==true,"both native representations verified")
        check(row.get("signed_volume",0.0)< -0.000001 and row.get("support_samples")==532 and row.get("support_error",INF)<=0.001,"every surface sampled")
        check(row.get("minimum_seat",-INF)>=0.002 and row.get("minimum_floor",-INF)>=0.005 and is_equal_approx(row.get("recess_depth",0.0),0.012),"seated with actual physical recess")

func latch_variants()->Array[Dictionary]:
    var rows:Array[Dictionary]=[]
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,true)
            var base:=resource_snapshot(model)
            check(not Latch.apply(model) and resource_snapshot(model)==base,"absent integral predecessor rejected")
            if lod<13:
                rows.append({"lod":lod,"faction":faction,"active":false})
                model.free()
                continue
            check(Integral.Machined.Sculpt.Stack.set_level(model,6) and Integral.apply(model),"actual integral predecessor")
            var before:=resource_snapshot(model)
            var last:=model.get_node(LATCH_PATHS[3]) as MeshInstance3D
            var original_material:Material=last.material_override
            if faction==-1:
                last.material_override=null
                var invalid:=resource_snapshot(model)
                check(not Latch.apply(model) and resource_snapshot(model)==invalid and not model.has_meta(Latch.BANK),"fourth latch preflight atomic")
                last.material_override=original_material
            if not Latch.apply(model):
                check(false,"latch preflight rejected "+str(faction))
                model.free()
                continue
            var proof:=Latch.evidence(model)
            latch_proof(proof)
            var changed:=resource_snapshot(model)
            check(changed.size()==before.size(),"no nodes added")
            for path in before:
                var a:Array=before[path]
                var b:Array=changed[path]
                check((a[0]!=b[0])==LATCH_PATHS.has(path) and a.slice(1)==b.slice(1),"only four mesh resources "+str(path))
            check(not Latch.apply(model) and resource_snapshot(model)==changed,"duplicate no-op")
            for stage in range(5):
                check(Art.pose(model,"idle",0.0,stage) and Latch.evidence(model)==proof,"damage preserves physical latch")
            for action in ["move","attack","impact"]:
                check(Art.pose(model,action,0.35,0) and Latch.evidence(model)==proof,"actions preserve latch")
            check(Art.pose(model,"idle",0.0,0),"repair")
            if faction==-1:
                var active_mesh:Mesh=last.mesh
                last.mesh=before[LATCH_PATHS[3]][0]
                var invalid:=resource_snapshot(model)
                check(not Latch.restore(model) and resource_snapshot(model)==invalid,"stale fourth resource prevents partial restore")
                last.mesh=active_mesh
            check(Latch.restore(model) and resource_snapshot(model)==before and not model.has_meta(Latch.BANK),"exact integral resources restored")
            check(Integral.restore(model) and Integral.clean(model),"lower layers restore")
            rows.append({"lod":lod,"faction":faction,"active":true,"proof":proof})
            model.free()
    return rows

func latch_points(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for i in range(LATCH_PATHS.size()):
        var part:=model.get_node(LATCH_PATHS[i]) as MeshInstance3D
        var points:=PackedVector3Array()
        for j in range(8):points.append(part.to_global(part.get_aabb().get_endpoint(j)))
        result[PARTS[i]]=points
    return result

func latch_macros(studio:Control,model:Node3D,tag:String,folder:String)->Dictionary:
    var camera:=studio.get("camera") as Camera3D
    var viewport:=studio.get("preview") as SubViewport
    var old:Environment=camera.environment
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
    camera.size=0.20
    var records:Dictionary={}
    for i in range(LATCH_PATHS.size()):
        var side:int=-1 if i<2 else 1
        var z:float=-0.13 if i%2==0 else 0.19
        var wing:=model.get_node("Airframe/Wing_%d"%side) as Node3D
        var support:=wing.get_node("AccessCover") as MeshInstance3D
        var x:float=float(side)*0.53
        var h:float=Latch._height(support,x,z)
        var center:Vector3=wing.to_global(Vector3(x,h+0.006,z))
        var direction:=Vector3(float(side)*0.50,1,-0.40).normalized()
        camera.global_position=center+direction*8.0
        camera.look_at(center,Vector3.UP)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=viewport.get_texture().get_image()
        check(image!=null and not image.is_empty(),"actual latch macro")
        if image!=null and not image.is_empty():check(image.save_png(folder+"/%s_macro_%s.png"%[tag,LATCH_MACROS[i]])==OK,"macro saved")
        records[LATCH_MACROS[i]]={"camera":str(camera.global_transform),"size":camera.size}
    key.free()
    fill.free()
    camera.environment=old
    for lamp in lamps:
        if is_instance_valid(lamp):lamp.visible=lamps[lamp]
    return records

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(LATCH_OUT)
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
    readback_fixtures()
    var variants:=latch_variants()
    check(variants.size()==27,"all variants")
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    await select_catalog(studio,"bomber")
    check(studio.call("_a08_set_review_mode","satin"),"actual satin predecessor")
    var model:=studio.get("model_root") as Node3D
    studio.set_process(false)
    model.rotation_degrees.y=0.0
    await process_frame
    check(Integral.apply(model),"actual integral predecessor")
    var reference:=_world_corners(model)
    var points:=latch_points(model)
    var original:=resource_snapshot(model)
    var before:=await matrix_capture(studio,model,reference,"before",folder)
    var macro_before:=await latch_macros(studio,model,"before",folder)
    var candidate:Dictionary={}
    var proof:Dictionary={}
    var rects:Dictionary={}
    if Latch.apply(model):
        proof=Latch.evidence(model)
        latch_proof(proof)
        var after_points:=latch_points(model)
        for path in PARTS:
            var combined:PackedVector3Array=points[path]
            combined.append_array(after_points[path])
            points[path]=combined
        candidate=await matrix_capture(studio,model,reference,"candidate",folder)
        rects=regions(studio,reference,points,candidate["frames"])
        var macro_candidate:=await latch_macros(studio,model,"candidate",folder)
        check(before["frames"]==candidate["frames"] and macro_before==macro_candidate,"fixed camera")
        var bm:Dictionary=before["metrics"]
        var cm:Dictionary=candidate["metrics"]
        check(bm["triangles"]==6500 and cm["triangles"]==6756,"exact 256 geometry delta")
        for k in bm:
            if k!="triangles":check(bm[k]==cm[k],"unchanged inventory "+str(k))
        check(Latch.restore(model) and resource_snapshot(model)==original,"exact Studio restore")
    else:check(false,"actual Studio latches rejected")
    var restored:=await matrix_capture(studio,model,reference,"restored",folder)
    var macro_restored:=await latch_macros(studio,model,"restored",folder)
    check(restored==before and macro_before==macro_restored,"exact restored cameras and metrics")
    var f:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    check(f!=null,"receipt")
    if f!=null:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"variants":variants,"proof":proof,"before":before,"candidate":candidate,"restored":restored,"rects":rects,"macros":macro_before,"failures":failures},"  "))
        f.close()
    studio.queue_free()
    await process_frame
    if failures==0:print("PASS A08 WING LATCH GEOMETRY")
    quit(0 if failures==0 else 1)
