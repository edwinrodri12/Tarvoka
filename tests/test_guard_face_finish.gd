extends "res://tests/test_guard_armor_finish.gd"
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Equipment=preload("res://scripts/ui/InfantryGuardEquipmentReview.gd")
const FACE_OUT: String="res://build/qa/guard-face-finish"

func _closed_cup(mesh: ArrayMesh)->bool:
    var faces: PackedVector3Array=mesh.get_faces()
    if faces.size()!=480:
        return false
    var edges: Dictionary={}
    var directions: Dictionary={}
    var unique: Dictionary={}
    var center: Vector3=mesh.get_aabb().get_center()
    for i in range(0,faces.size(),3):
        var normal: Vector3=(faces[i+1]-faces[i]).cross(faces[i+2]-faces[i])
        if normal.length_squared()<1e-14 or normal.dot((faces[i]+faces[i+1]+faces[i+2])/3.0-center)>=0.0:
            return false
        for j in range(3):
            var a: String=str(faces[i+j])
            var b: String=str(faces[i+(j+1)%3])
            var edge: String=a+"|"+b if a<b else b+"|"+a
            unique[a]=true
            edges[edge]=int(edges.get(edge,0))+1
            directions[edge]=int(directions.get(edge,0))+(1 if a<b else -1)
    if unique.size()!=82 or edges.size()!=240:
        return false
    for key in edges:
        if edges[key]!=2 or directions[key]!=0:
            return false
    return true

func _capture_face(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"missing native frame")
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png(FACE_OUT+"/"+label+".png")==OK,"archive "+label)
    return image.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FACE_OUT))==OK,"output")
    check(Face.ear_cup(AABB(),1)==null and Face.ear_cup(AABB(Vector3.ZERO,Vector3.ONE),0)==null,"invalid cup geometry")
    var labels: Array[String]=[Face.BROW,Face.VISOR,Face.EAR%-1,Face.EAR%1]
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("line",faction,true,8)
        root.add_child(model)
        check(not Face.apply(model),"original excluded")
        if not Grip.apply(model) or not Shoulder.apply(model) or not Equipment.apply(model):
            check(false,"equipment prerequisite")
            model.free()
            continue
        var malformed: MeshInstance3D=model.find_child(Face.EAR%1,true,false) as MeshInstance3D
        var saved: Mesh=malformed.mesh
        malformed.mesh=BoxMesh.new()
        var incomplete: Dictionary=_state(model)
        check(not Face.apply(model) and _state(model)==incomplete and not model.has_meta(Face.FLAG),"last piece invalid: atomic failure")
        malformed.mesh=saved
        var before: Dictionary=_state(model)
        var original_triangles: int=0
        for label in labels:
            var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
            original_triangles+=int(part.mesh.get_faces().size()/3)
        if not Face.apply(model):
            check(false,"install facial protection")
            model.free()
            continue
        var after: Dictionary=_state(model)
        check(not Face.apply(model) and _state(model)==after and before.size()==after.size(),"repeat rejected and no added nodes")
        var changed: int=0
        var triangles: int=0
        var mesh_ids: Dictionary={}
        for key in before:
            if before[key]!=after[key]:
                changed+=1
                var part: MeshInstance3D=model.get_node(NodePath(key)) as MeshInstance3D
                var label: String=str(part.name)
                check(label in labels,"only existing four protective parts")
                check(part.mesh is ArrayMesh and (_closed_cup(part.mesh) if label.begins_with("V2_OrejeraMoldeada_") else _inspect(part.mesh)),"sealed oriented geometry "+label)
                for field in ["material","transform","visible","parent"]:
                    check(before[key][field]==after[key][field],"unchanged "+field)
                check(Face._same_bounds(before[key]["bounds"],after[key]["bounds"]),"same envelope")
                mesh_ids[label]=part.mesh.get_instance_id()
                triangles+=int(part.mesh.get_faces().size()/3)
        check(changed==4 and triangles==408 and triangles<=original_triangles,"four pieces; no triangle increase")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",model,kind,phase,heading),"actual pose")
                    var e: Dictionary=_error(model)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"physical grip retained")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(model,stage),"damage stage")
            for label in labels:
                var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
                check(part.mesh.get_instance_id()==mesh_ids.get(label,-1),"new mesh remains during damage")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"changed_parts":changed,"original_triangles":original_triangles,"candidate_triangles":triangles})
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
    check(studio.call("_studio_apply_guard_entry","armadura"),"actual equipped shared Studio model")
    var view: SubViewport=studio.preview
    var eye: Vector3=studio.camera.global_position-studio.model_root.global_position
    var front: float=rad_to_deg(atan2(eye.x,eye.z))+180.0
    studio.call("_infantry_review_look",front,"frontal")
    var before_front: PackedByteArray=await _capture_face(view,"front_previous")
    studio.call("_infantry_review_look",front+90.0,"lateral")
    var before_side: PackedByteArray=await _capture_face(view,"side_previous")
    check(Face.apply(studio.model_root),"actual shared Studio protection")
    studio.call("_infantry_review_look",front,"frontal")
    var after_front: PackedByteArray=await _capture_face(view,"front_candidate")
    studio.call("_infantry_review_look",front+90.0,"lateral")
    var after_side: PackedByteArray=await _capture_face(view,"side_candidate")
    check(studio.preview==view and not before_front.is_empty() and before_front!=after_front and not before_side.is_empty() and before_side!=after_side,"two real same-view before/after differences")
    studio.free()
    var file: FileAccess=FileAccess.open(FACE_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"isolated Guard facial protection sculpture; no public route"},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD FACE FINISH")
        quit(0)
