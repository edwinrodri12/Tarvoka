extends "res://tests/test_guard_grip_review.gd"
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const Pack=preload("res://scripts/ui/InfantryGuardPackFinish.gd")
const PACK_OUT="res://build/qa/guard-pack-finish"

func _state(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var p: MeshInstance3D=item as MeshInstance3D
        rows[str(model.get_path_to(p))]={"mesh":p.mesh.get_instance_id() if p.mesh!=null else 0,"material":p.material_override.get_instance_id() if p.material_override!=null else 0,"transform":p.transform,"visible":p.visible,"parent":p.get_parent().get_instance_id()}
    return rows

func _measure(body: PackedVector3Array,part: MeshInstance3D,triangles: int,vertices: int,samples: int,outset: float)->Dictionary:
    var faces: PackedVector3Array=part.mesh.get_faces()
    var edges: Dictionary={}
    var directions: Dictionary={}
    var unique: Dictionary={}
    var cap_counts: Array[int]=[0,0]
    var cap_min: Array[float]=[INF,INF]
    var cap_max: Array[float]=[-INF,-INF]
    check(faces.size()==triangles*3,"exact mesh triangles")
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
            var delta: float=v.z-Pack.surface_z(body,Vector2(v.x,v.y))
            check(absf(delta-outset)<0.0001 or absf(delta+Pack.INSET)<0.0001,"real surface vertex seating")
            front=front and delta>outset-0.0002
            back=back and delta<-Pack.INSET+0.0002
        if front or back:
            var cap: int=0 if front else 1
            for a in range(5):
                for b in range(5-a):
                    var p: Vector3=(faces[i]*float(a)+faces[i+1]*float(b)+faces[i+2]*float(4-a-b))/4.0
                    var gap: float=p.z-Pack.surface_z(body,Vector2(p.x,p.y))
                    gap=gap if front else -gap
                    cap_min[cap]=minf(cap_min[cap],gap)
                    cap_max[cap]=maxf(cap_max[cap],gap)
                    cap_counts[cap]+=1
    check(unique.size()==vertices and edges.size()==triangles*3/2,"exact manifold topology")
    for key in edges:
        check(edges[key]==2 and directions[key]==0,"paired consistently oriented edges")
    for cap in range(2):
        check(cap_counts[cap]==samples and cap_min[cap]>0.003 and cap_max[cap]<0.022,"seated closed cap samples")
    return {"triangles":triangles,"vertices":unique.size(),"edges":edges.size(),"cap_counts":cap_counts,"cap_min":cap_min,"cap_max":cap_max}

func _capture(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"missing raster")
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png(PACK_OUT+"/"+label+".png")==OK,"actual render "+label)
    return image.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PACK_OUT))==OK,"output")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("line",faction,true,8)
        root.add_child(model)
        check(not Pack.apply(model),"ordinary model unchanged")
        if not Grip.apply(model) or not Shoulder.apply(model) or not Boot.apply(model) or not Trim.apply(model):
            check(false,"prerequisites")
            model.free()
            continue
        var pack: MeshInstance3D=model.find_child(Pack.BODY,true,false) as MeshInstance3D
        var panel: MeshInstance3D=model.find_child(Pack.PANEL,true,false) as MeshInstance3D
        var legacy: MeshInstance3D=model.find_child(Pack.LEGACY,true,false) as MeshInstance3D
        var clasp: MeshInstance3D=model.find_child(Pack.CLASP,true,false) as MeshInstance3D
        var original: Mesh=clasp.mesh
        clasp.mesh=null
        var incomplete: Dictionary=_state(model)
        check(not Pack.apply(model) and _state(model)==incomplete and not model.has_meta(Pack.FLAG),"atomic malformed rejection")
        clasp.mesh=original
        var before: Dictionary=_state(model)
        if not Pack.apply(model):
            check(false,"actual pack fit")
            model.free()
            continue
        var after: Dictionary=_state(model)
        check(not Pack.apply(model) and _state(model)==after and after.size()==before.size(),"duplicate rejected / same node count")
        var changes: int=0
        for key in before:
            if before[key]!=after[key]:
                changes+=1
                check(key.ends_with("/"+Pack.PANEL) or key.ends_with("/"+Pack.LEGACY) or key.ends_with("/"+Pack.CLASP),"only intended pack pieces")
                check(before[key]["material"]==after[key]["material"] and before[key]["parent"]==after[key]["parent"],"material and rig preserved")
        check(changes==3 and panel.visible and clasp.visible and not legacy.visible and panel.material_override==legacy.material_override,"same palette / no duplicate plaque")
        var body: PackedVector3Array=Pack.surface_faces(pack)
        var panel_metrics: Dictionary=_measure(body,panel,176,90,960,Pack.PANEL_OUTSET)
        var clasp_metrics: Dictionary=_measure(body,clasp,56,30,240,Pack.CLASP_OUTSET)
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for t in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",model,kind,t,heading),"actual pose")
                    var e: Dictionary=_error(model)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"physical hand contact")
                    poses+=1
        check(panel.mesh.get_faces().size()==528 and clasp.mesh.get_faces().size()==168 and not legacy.visible,"stable pack through poses")
        rows.append({"faction":faction,"poses":poses,"changed_parts":changes,"panel":panel_metrics,"clasp":clasp_metrics})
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
    check(studio.call("_studio_apply_guard_entry","insignia"),"actual shared Studio model")
    var view: SubViewport=studio.preview
    var eye: Vector3=studio.camera.global_position-studio.model_root.global_position
    studio.call("_infantry_review_look",rad_to_deg(atan2(eye.x,eye.z)),"posterior")
    var a: PackedByteArray=await _capture(view,"studio_previous")
    check(Pack.apply(studio.model_root),"isolated rear finish")
    var b: PackedByteArray=await _capture(view,"studio_pack")
    check(studio.preview==view and not a.is_empty() and a!=b,"actual rear raster change")
    studio.free()
    var file: FileAccess=FileAccess.open(PACK_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"isolated seated pack panel and clasp; no production route"},"  "))
        file.close()
    else:
        check(false,"receipt")
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD CONFORMAL PACK FINISH")
        quit(0)
