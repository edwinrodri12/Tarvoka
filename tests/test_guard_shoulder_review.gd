extends "res://tests/test_guard_grip_review.gd"
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const SHOULDER_OUT="res://build/qa/guard-shoulder-review"

func _closed(mesh: ArrayMesh)->bool:
    var faces: PackedVector3Array=mesh.get_faces()
    var edges: Dictionary={}
    var directed: Dictionary={}
    for i in range(0,faces.size(),3):
        var normal: Vector3=(faces[i+1]-faces[i]).cross(faces[i+2]-faces[i])
        if normal.length_squared()<1e-12:
            return false
        for j in range(3):
            var a: String=str(faces[i+j])
            var b: String=str(faces[i+(j+1)%3])
            var key: String=a+"|"+b if a<b else b+"|"+a
            var sign: int=1 if a<b else -1
            edges[key]=int(edges.get(key,0))+1
            directed[key]=int(directed.get(key,0))+sign
    for key in edges:
        if edges[key]!=2 or directed[key]!=0:
            return false
    return edges.size()==72

func _inspect(model: Node3D)->Dictionary:
    var result: Dictionary={}
    for side in [-1,1]:
        var patch: MeshInstance3D=model.find_child("V3_IdentidadMangaMapa_%d"%side,true,false) as MeshInstance3D
        var legacy: MeshInstance3D=model.find_child("V2_FaccionParcheManga_%d"%side,true,false) as MeshInstance3D
        var sleeve: MeshInstance3D=model.find_child("V2_MangaCerrada_%d"%side,true,false) as MeshInstance3D
        var material: StandardMaterial3D=patch.material_override as StandardMaterial3D
        check(patch.visible and not legacy.visible and patch.get_parent()==sleeve.get_parent(),"actual arm-linked curved patch")
        check(material==legacy.material_override and material.albedo_color.a==1.0 and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"same opaque faction material")
        check(patch.mesh is ArrayMesh and _closed(patch.mesh),"closed consistent 48-triangle shell")
        var min_offset: float=INF
        var max_offset: float=-INF
        var vertices: Dictionary={}
        var faces: PackedVector3Array=patch.mesh.get_faces()
        for p in faces:
            vertices[p]=true
            var delta: float=(p.x-Shoulder._sleeve_x(sleeve,Vector2(p.y,p.z),side))*side
            min_offset=minf(min_offset,delta)
            max_offset=maxf(max_offset,delta)
        check(vertices.size()==26 and absf(min_offset+0.007)<0.0001 and absf(max_offset-.022)<0.0001,"sampled sleeve contact and bounded projection")
        # Check actual front triangles, not just the vertices of the bevel.
        var front_samples: int=0
        var front_min: float=INF
        var dense_min:float=INF
        var dense_samples:int=0
        for i in range(0,faces.size(),3):
            var front: bool=true
            for j in range(3):
                var p: Vector3=faces[i+j]
                front=front and (p.x-Shoulder._sleeve_x(sleeve,Vector2(p.y,p.z),side))*side>.0218
            if not front:
                continue
            for q in [Vector3(0.5,0.25,0.25),Vector3(0.25,0.5,0.25),Vector3(0.25,0.25,0.5),Vector3(1.0/3,1.0/3,1.0/3)]:
                var p: Vector3=faces[i]*q.x+faces[i+1]*q.y+faces[i+2]*q.z
                var delta: float=(p.x-Shoulder._sleeve_x(sleeve,Vector2(p.y,p.z),side))*side
                front_min=minf(front_min,delta)
                front_samples+=1
            # Include edges and vertices, not only four interior samples.
            # A thin front can look correct at the corners but clip the
            # curved sleeve between them.
            for a in range(17):
                for b in range(17-a):
                    var u:float=float(a)/16.0
                    var v:float=float(b)/16.0
                    var pos:Vector3=faces[i]*u+faces[i+1]*v+faces[i+2]*(1.0-u-v)
                    var gap:float=(pos.x-Shoulder._sleeve_x(sleeve,Vector2(pos.y,pos.z),side))*side
                    dense_min=minf(dense_min,gap)
                    dense_samples+=1
        check(front_samples==32 and front_min>0.002,"front sampled above real sleeve")
        check(dense_samples==1224 and dense_min>.003,"dense front remains outside sleeve")
        result[str(side)]={"vertices":vertices.size(),"triangles":48,"min_offset":min_offset,"max_offset":max_offset,"front_samples":front_samples,"front_min":front_min,"dense_front_samples":dense_samples,"dense_front_min":dense_min,"material":material.get_instance_id()}
    return result

func _image(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"missing frame")
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.get_size()==Vector2i(640,400) and image.save_png(SHOULDER_OUT+"/"+label+".png")==OK,"archive "+label)
    return image.get_data()

func _run()->void:
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("line",faction,true,8)
        root.add_child(model)
        check(not Shoulder.apply(model),"original variant untouched")
        check(Grip.apply(model),"physical rig")
        var before: Dictionary=_resources(model)
        check(Shoulder.apply(model),"curved sleeves "+str(faction))
        if not model.has_meta(Shoulder.FLAG):
            model.free()
            continue
        check(not Shoulder.apply(model),"duplicate rejected")
        var info: Dictionary=_inspect(model)
        var after: Dictionary=_resources(model)
        check(before.size()==after.size(),"same physical part count")
        for key in before:
            check(before[key]["material"]==after[key]["material"],"all materials unchanged")
            if key not in ["V3_IdentidadMangaMapa_-1","V3_IdentidadMangaMapa_1"]:
                check(before[key]==after[key],"unrelated meshes unchanged")
        var count: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",model,kind,phase,heading),"actual pose")
                    var e: Dictionary=_error(model)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"grip unchanged")
                    count+=1
        check(_resources(model)==after and _inspect(model)==info,"stable shell through animation")
        rows.append({"faction":faction,"poses":count,"shells":info})
        model.free()
    var hero: Node3D=Models.build("line",0,true,13)
    check(not Shoulder.apply(hero),"hero unchanged")
    hero.free()
    check(rows.size()==8,"eight factions")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOULDER_OUT))==OK,"output")
    var view:=SubViewport.new()
    view.size=Vector2i(640,400)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263f50")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#dce8ef")
    env.ambient_light_energy=0.55
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-56,-36,0)
    light.light_energy=1.0
    view.add_child(light)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=3.6
    view.add_child(cam)
    cam.current=true
    var baseline: Node3D=Models.build("line",0,true,8)
    var candidate: Node3D=Models.build("line",0,true,8)
    view.add_child(baseline)
    view.add_child(candidate)
    check(Grip.apply(baseline) and Grip.apply(candidate) and Shoulder.apply(baseline) and Shoulder.apply(candidate),"visual models")
    # Compare against the preceding certified curved shell, not a box
    # that was replaced months earlier. Preserve pose and faction paint.
    for side in [-1,1]:
        var sleeve:MeshInstance3D=baseline.find_child("V2_MangaCerrada_%d"%side,true,false) as MeshInstance3D
        var patch:MeshInstance3D=baseline.find_child("V3_IdentidadMangaMapa_%d"%side,true,false) as MeshInstance3D
        var previous:ArrayMesh=Shoulder._shell(sleeve,side,1.0,.031)
        check(previous!=null and _closed(previous),"previous closed curved shoulder")
        if previous!=null:patch.mesh=previous
    for side in [-1,1]:
        var target:=Vector3(0,0.92,0)
        cam.position=target+Vector3(side*5.0,0.9,-2.4)
        cam.look_at(target)
        check(Models.pose_model("line",baseline,"idle",0.0) and Models.pose_model("line",candidate,"idle",0.0),"visual pose")
        baseline.show()
        candidate.hide()
        var a: PackedByteArray=await _image(view,"side_%d_original"%side)
        baseline.hide()
        candidate.show()
        var b: PackedByteArray=await _image(view,"side_%d_curved"%side)
        check(not a.is_empty() and a!=b,"actual visible curved plate")
    view.free()
    var file: FileAccess=FileAccess.open(SHOULDER_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"isolated low-profile shoulder versus prior curved shell; no default activation"},"  "))
        file.close()
    else:
        check(false,"receipt")
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD CURVED SHOULDER REVIEW")
        quit(0)
