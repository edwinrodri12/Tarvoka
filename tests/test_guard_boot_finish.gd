extends "res://tests/test_guard_grip_review.gd"

const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Finish=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Ground=preload("res://scripts/ui/InfantryGroundContact.gd")
const FINISH_OUT="res://build/qa/guard-boot-finish"

func _closed(mesh: ArrayMesh)->bool:
    var faces: PackedVector3Array=mesh.get_faces()
    if faces.size()!=192:
        return false
    var edges: Dictionary={}
    var balance: Dictionary={}
    var vertices: Dictionary={}
    for i in range(0,faces.size(),3):
        if (faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).length_squared()<1e-12:
            return false
        for j in range(3):
            var a: String=str(faces[i+j])
            var b: String=str(faces[i+(j+1)%3])
            var key: String=a+"|"+b if a<b else b+"|"+a
            edges[key]=int(edges.get(key,0))+1
            balance[key]=int(balance.get(key,0))+(1 if a<b else -1)
            vertices[a]=true
    if vertices.size()!=34 or edges.size()!=96:
        return false
    for key in edges:
        if edges[key]!=2 or balance[key]!=0:
            return false
    return true

func _snapshot(model: Node3D)->Dictionary:
    var out: Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null:
            continue
        var key: String=str(model.get_path_to(part))
        var material: StandardMaterial3D=part.material_override as StandardMaterial3D
        out[key]={"mesh":part.mesh.get_instance_id(),"faces":part.mesh.get_faces(),"transform":part.transform,
            "visible":part.visible,"material":material.get_instance_id() if material!=null else 0,
            "pbr":[material.albedo_color,material.metallic,material.roughness,material.metallic_specular,material.transparency] if material!=null else []}
    return out

func _capture_finish(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing image")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(FINISH_OUT+"/"+label+".png")==OK,"save "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FINISH_OUT))==OK,"output")
    check(Finish.sole_mesh(Vector3.ZERO)==null and Finish.sole_mesh(Vector3(NAN,1,1))==null,"invalid dimensions rejected")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("line",faction,true,8)
        root.add_child(model)
        check(not Finish.apply(model),"ordinary model unchanged")
        if not Grip.apply(model) or not Shoulder.apply(model):
            check(false,"candidate prerequisites")
            model.free()
            continue
        var helmet: MeshInstance3D=model.find_child(Finish.HELMET,true,false) as MeshInstance3D
        var material: StandardMaterial3D=helmet.material_override as StandardMaterial3D
        var old_pbr: Array=[material.albedo_color,material.metallic,material.roughness,material.metallic_specular]
        var old:=_snapshot(model)
        var right: MeshInstance3D=model.find_child("V2_Suela_1",true,false) as MeshInstance3D
        var old_mesh: Mesh=right.mesh
        # Reject a malformed second foot without touching the first foot or helmet.
        right.mesh=null
        var incomplete:=_snapshot(model)
        check(not Finish.apply(model) and _snapshot(model)==incomplete and not model.has_meta(Finish.FLAG),"transactional rejection")
        right.mesh=old_mesh
        check(_snapshot(model)==old,"fixture restored")
        if not Finish.apply(model):
            check(false,"refine both soles and helmet")
            model.free()
            continue
        var candidate:=_snapshot(model)
        check(not Finish.apply(model) and _snapshot(model)==candidate,"duplicate rejected")
        check(candidate.size()==old.size(),"same mesh instance count")
        var changes: int=0
        for key in old:
            if candidate[key]!=old[key]:
                changes+=1
                check(key.ends_with("/"+Finish.HELMET) or key.ends_with("/V2_Suela_-1") or key.ends_with("/V2_Suela_1"),"no unrelated change "+str(key))
                check(candidate[key]["transform"]==old[key]["transform"] and candidate[key]["visible"]==old[key]["visible"],"same rig placement")
        check(changes==3,"only two soles and one material changed")
        var refined: StandardMaterial3D=helmet.material_override as StandardMaterial3D
        check(refined!=material and refined.albedo_color==old_pbr[0] and [material.albedo_color,material.metallic,material.roughness,material.metallic_specular]==old_pbr,"isolated helmet coat")
        check(is_equal_approx(refined.roughness,0.70) and is_equal_approx(refined.metallic,0.06) and is_equal_approx(refined.metallic_specular,0.30) and refined.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque matte material")
        for side in [-1,1]:
            var sole: MeshInstance3D=model.find_child("V2_Suela_%d"%side,true,false) as MeshInstance3D
            var b: AABB=sole.mesh.get_aabb()
            check(sole.mesh is ArrayMesh and _closed(sole.mesh),"closed 64-triangle sole")
            check(b.size.is_equal_approx(Vector3(0.25,0.075,0.45)) and is_equal_approx(b.position.y,-0.0375),"original sole envelope and contact plane")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for t in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",model,kind,t,heading),"actual pose")
                    var e: Dictionary=_error(model)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"physical contacts unchanged")
                    poses+=1
        Models.restore_model_pose("line",model)
        var sample: Callable=func(x: float,z: float)->float: return 0.07*x+0.03*z
        var contact: Dictionary=Ground.measure(model,Vector3.ZERO,8.0,sample)
        check(not contact.is_empty(),"actual refined sole terrain measurement")
        if not contact.is_empty():
            var before: float=float(contact["minimum_clearance"])
            model.position.y+=Ground.CONTACT_GAP-before
            var after: Dictionary=Ground.measure(model,Vector3.ZERO,8.0,sample)
            check(not after.is_empty() and absf(float(after.get("minimum_clearance",1.0))-Ground.CONTACT_GAP)<0.001,"actual refined sole contact")
        rows.append({"faction":faction,"poses":poses,"changed_parts":changes,"sole_triangles":64,"helmet_roughness":refined.roughness})
        model.free()
    for role in ["line","infantry_engineer"]:
        var rejected: Node3D=Models.build(role,0,true,13 if role=="line" else 8)
        check(not Finish.apply(rejected),"hero and specialist excluded")
        rejected.free()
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
    check(studio.call("_studio_apply_guard_entry","acabado"),"actual existing shared Studio candidate")
    var view: SubViewport=studio.preview
    var camera_before: Transform3D=studio.camera.global_transform
    var before_image: PackedByteArray=await _capture_finish(view,"studio_previous")
    check(Finish.apply(studio.model_root),"isolated preview refinement in same Studio")
    var after_image: PackedByteArray=await _capture_finish(view,"studio_candidate")
    check(studio.preview==view and studio.camera.global_transform==camera_before and not before_image.is_empty() and before_image!=after_image,"real raster difference with same camera")
    studio.free()
    var file: FileAccess=FileAccess.open(FINISH_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"isolated art review; no production route or default activation"},"  "))
        file.close()
    else:
        check(false,"receipt")
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD BOOT AND HELMET FINISH")
        quit(0)
