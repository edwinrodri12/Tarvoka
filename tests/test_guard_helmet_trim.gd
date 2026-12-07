extends "res://tests/test_guard_grip_review.gd"
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const TRIM_OUT="res://build/qa/guard-helmet-trim"

func _measure(model: Node3D)->Dictionary:
    var helmet: MeshInstance3D=model.find_child(Boot.HELMET,true,false) as MeshInstance3D
    var patch: MeshInstance3D=model.find_child("V3_IdentidadFrenteCascoMapa",true,false) as MeshInstance3D
    var legacy: MeshInstance3D=model.find_child("V2_FaccionCasco",true,false) as MeshInstance3D
    var faces: PackedVector3Array=patch.mesh.get_faces()
    var edges: Dictionary={}
    var directions: Dictionary={}
    var unique: Dictionary={}
    var minimum: float=INF
    var maximum: float=-INF
    var samples: int=0
    var back_samples: int=0
    var back_minimum: float=INF
    var back_maximum: float=-INF
    check(patch.visible and not legacy.visible and patch.get_parent()==helmet.get_parent() and patch.material_override==legacy.material_override,"existing physical faction material and head rig")
    check(faces.size()==528,"176 closed triangles")
    for i in range(0,faces.size(),3):
        check((faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).length_squared()>1e-14,"nondegenerate face")
        var front: bool=true
        var back: bool=true
        for j in range(3):
            var v: Vector3=faces[i+j]
            var a: String=str(v)
            var b: String=str(faces[i+(j+1)%3])
            var key: String=a+"|"+b if a<b else b+"|"+a
            edges[key]=int(edges.get(key,0))+1
            directions[key]=int(directions.get(key,0))+(1 if a<b else -1)
            unique[a]=true
            var delta: float=Trim.surface_z(helmet,Vector2(v.x,v.y))-v.z
            check(absf(delta-Trim.OUTSET)<0.0001 or absf(delta+Trim.INSET)<0.0001,"actual helmet shell seating")
            front=front and delta>0.0138
            back=back and delta<-0.0058
        if front:
            for a in range(5):
                for b in range(5-a):
                    var p: Vector3=(faces[i]*float(a)+faces[i+1]*float(b)+faces[i+2]*float(4-a-b))/4.0
                    var gap: float=Trim.surface_z(helmet,Vector2(p.x,p.y))-p.z
                    minimum=minf(minimum,gap)
                    maximum=maxf(maximum,gap)
                    samples+=1
        if back:
            for a in range(5):
                for b in range(5-a):
                    var p: Vector3=(faces[i]*float(a)+faces[i+1]*float(b)+faces[i+2]*float(4-a-b))/4.0
                    var depth: float=p.z-Trim.surface_z(helmet,Vector2(p.x,p.y))
                    back_minimum=minf(back_minimum,depth)
                    back_maximum=maxf(back_maximum,depth)
                    back_samples+=1
    check(back_samples==960 and back_minimum>0.003 and back_maximum<0.022,"rear cap seated inside actual helmet")
    check(unique.size()==90 and edges.size()==264,"manifold vertex and edge counts")
    for key in edges:
        check(edges[key]==2 and directions[key]==0,"paired and consistently oriented edges")
    check(samples==960 and minimum>0.003 and maximum<0.022,"sampled visible band never intersects helmet")
    return {"triangles":176,"vertices":unique.size(),"edges":edges.size(),"samples":samples,"min_gap":minimum,"max_gap":maximum,"back_samples":back_samples,"back_min":back_minimum,"back_max":back_maximum}

func _trim_capture(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"missing raster")
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png(TRIM_OUT+"/"+label+".png")==OK,"save "+label)
    return image.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TRIM_OUT))==OK,"output")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("line",faction,true,8)
        root.add_child(model)
        check(not Trim.apply(model),"original unchanged")
        if not Grip.apply(model) or not Shoulder.apply(model) or not Boot.apply(model):
            check(false,"prerequisites")
            model.free()
            continue
        var prior: Dictionary=_resources(model)
        var patch: MeshInstance3D=model.find_child("V3_IdentidadFrenteCascoMapa",true,false) as MeshInstance3D
        var legacy: MeshInstance3D=model.find_child("V2_FaccionCasco",true,false) as MeshInstance3D
        var old: Material=legacy.material_override
        legacy.material_override=null
        var incomplete: Dictionary=_resources(model)
        check(not Trim.apply(model) and _resources(model)==incomplete and legacy.visible and not model.has_meta(Trim.FLAG),"transactional mismatch rejection")
        legacy.material_override=old
        if not Trim.apply(model):
            check(false,"fit actual helmet")
            model.free()
            continue
        var after: Dictionary=_resources(model)
        check(not Trim.apply(model) and _resources(model)==after,"reject duplicate")
        check(prior.size()==after.size(),"no new nodes")
        for key in prior:
            if key!="V3_IdentidadFrenteCascoMapa":
                check(prior[key]==after[key],"unchanged unrelated geometry and materials")
            else:
                check(prior[key]["material"]==after[key]["material"],"same faction paint")
        var metrics: Dictionary=_measure(model)
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for t in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",model,kind,t,heading),"real pose")
                    var e: Dictionary=_error(model)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"physical grip preserved")
                    poses+=1
        check(_resources(model)==after,"stable geometry in movement")
        metrics["faction"]=faction
        metrics["poses"]=poses
        rows.append(metrics)
        model.free()
    root.size=Vector2i(1280,720)
    var scene: PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio: Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_studio_apply_guard_entry","detalle"),"real detail variant")
    var view: SubViewport=studio.preview
    var eye: Vector3=studio.camera.global_position-studio.model_root.global_position
    studio.call("_infantry_review_look",rad_to_deg(atan2(eye.x,eye.z))+180.0,"frontal")
    var a: PackedByteArray=await _trim_capture(view,"studio_previous")
    check(Trim.apply(studio.model_root),"native trim in same viewport")
    var b: PackedByteArray=await _trim_capture(view,"studio_trim")
    check(studio.preview==view and not a.is_empty() and a!=b,"actual front raster difference")
    studio.free()
    var file: FileAccess=FileAccess.open(TRIM_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"isolated conformal helmet trim; no production route"}, "  "))
        file.close()
    else:
        check(false,"receipt")
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD CONFORMAL HELMET TRIM")
        quit(0)
