extends "res://tests/test_guard_jaw_review.gd"
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const MASK_OUT: String="res://build/qa/guard-lower-mask-review"

func _closed_plate(mesh: ArrayMesh)->bool:
    var faces: PackedVector3Array=mesh.get_faces()
    if faces.size()!=240:
        return false
    var edges: Dictionary={}
    var directions: Dictionary={}
    var unique: Dictionary={}
    var center: Vector3=mesh.get_aabb().get_center()
    for i in range(0,faces.size(),3):
        var n: Vector3=(faces[i+1]-faces[i]).cross(faces[i+2]-faces[i])
        if n.length_squared()<1e-14 or n.dot((faces[i]+faces[i+1]+faces[i+2])/3.0-center)>=0.0:
            return false
        for j in range(3):
            var a: String=str(faces[i+j])
            var b: String=str(faces[i+(j+1)%3])
            var edge: String=a+"|"+b if a<b else b+"|"+a
            unique[a]=true
            edges[edge]=int(edges.get(edge,0))+1
            directions[edge]=int(directions.get(edge,0))+(1 if a<b else -1)
    if unique.size()!=42 or edges.size()!=120:
        return false
    for key in edges:
        if edges[key]!=2 or directions[key]!=0:
            return false
    return true

func _capture_mask(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing mask render")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(MASK_OUT+"/"+label+".png")==OK,"save "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MASK_OUT))==OK,"output")
    check(Mask.plate(AABB(),1)==null and Mask.plate(AABB(Vector3.ZERO,Vector3.ONE),0)==null,"invalid geometry")
    var labels: Array[String]=[Jaw.CHEEK%-1,Jaw.CHEEK%1]
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("line",faction,true,8)
        root.add_child(model)
        check(not Mask.apply(model),"original excluded")
        if not Grip.apply(model) or not Shoulder.apply(model) or not Equipment.apply(model) or not Face.apply(model) or not Jaw.apply(model):
            check(false,"prerequisites")
            model.free()
            continue
        var malformed: MeshInstance3D=model.find_child(Jaw.CHEEK%1,true,false) as MeshInstance3D
        var saved: Mesh=malformed.mesh
        malformed.mesh=BoxMesh.new()
        var bad: Dictionary=_state(model)
        check(not Mask.apply(model) and _state(model)==bad and not model.has_meta(Mask.FLAG),"atomic invalid last cheek")
        malformed.mesh=saved
        var before: Dictionary=_state(model)
        var chin: MeshInstance3D=model.find_child(Jaw.CHIN,true,false) as MeshInstance3D
        var coat: Material=chin.material_override
        var old_triangles: int=0
        for label in labels:
            var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
            old_triangles+=int(part.mesh.get_faces().size()/3)
        if not Mask.apply(model):
            check(false,"apply lower mask")
            model.free()
            continue
        var after: Dictionary=_state(model)
        check(not Mask.apply(model) and _state(model)==after and before.size()==after.size(),"no duplicate or new nodes")
        var changed: int=0
        var triangles: int=0
        var ids: Dictionary={}
        for key in before:
            if before[key]==after[key]:
                continue
            changed+=1
            var part: MeshInstance3D=model.get_node(NodePath(key)) as MeshInstance3D
            var label: String=str(part.name)
            check(label in labels and part.mesh is ArrayMesh and _closed_plate(part.mesh),"only closed cheek plates")
            for field in ["transform","parent","visible"]:
                check(before[key][field]==after[key][field],"preserve "+field)
            check(Face._same_bounds(before[key]["bounds"],after[key]["bounds"]),"same envelope")
            var material: StandardMaterial3D=part.material_override as StandardMaterial3D
            check(material!=null and material==coat and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"reuse opaque chin armor")
            triangles+=int(part.mesh.get_faces().size()/3)
            ids[label]=part.mesh.get_instance_id()
        check(changed==2 and triangles==160 and old_triangles==240,"two replacement plates, lower geometry")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",model,kind,phase,heading),"actual pose")
                    var e: Dictionary=_error(model)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"same physical grip")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(model,stage),"damage")
            for label in labels:
                var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
                check(part.mesh.get_instance_id()==ids.get(label,-1),"mask retained during damage")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"changed_parts":changed,"original_triangles":old_triangles,"candidate_triangles":triangles})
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
    check(studio.call("_studio_apply_guard_entry","proteccion") and Jaw.apply(studio.model_root),"prior certified jaw")
    var view: SubViewport=studio.preview
    var eye: Vector3=studio.camera.global_position-studio.model_root.global_position
    var front: float=rad_to_deg(atan2(eye.x,eye.z))+180.0
    studio.call("_infantry_review_look",front,"frontal")
    var prev_front: PackedByteArray=await _capture_mask(view,"front_previous")
    var front_size: Vector2i=view.size
    var front_rect: Rect2i=_head_rect(studio.model_root,studio.camera,front_size)
    studio.call("_infantry_review_look",front+90.0,"lateral")
    var prev_side: PackedByteArray=await _capture_mask(view,"side_previous")
    var side_size: Vector2i=view.size
    var side_rect: Rect2i=_head_rect(studio.model_root,studio.camera,side_size)
    check(Mask.apply(studio.model_root),"optional mask on actual Studio")
    studio.call("_infantry_review_look",front,"frontal")
    var next_front: PackedByteArray=await _capture_mask(view,"front_candidate")
    studio.call("_infantry_review_look",front+90.0,"lateral")
    var next_side: PackedByteArray=await _capture_mask(view,"side_candidate")
    var proof: Dictionary={"front":_pixel_proof(prev_front,next_front,front_size,front_rect),"side":_pixel_proof(prev_side,next_side,side_size,side_rect)}
    check(studio.preview==view and _pixel_gate(proof["front"]) and _pixel_gate(proof["side"]),"head localized actual visual difference")
    studio.free()
    var file: FileAccess=FileAccess.open(MASK_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"pixel_proof":proof,"scope":"optional lower mask; no public route"},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD LOWER MASK REVIEW")
        quit(0)
