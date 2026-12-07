extends "res://tests/test_guard_face_finish.gd"
const LowerBody=preload("res://scripts/ui/InfantryGuardLowerBodyReview.gd")
const BODY_OUT: String="res://build/qa/guard-lower-body-review"

func _capture_body(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing render")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(BODY_OUT+"/"+label+".png")==OK,"actual capture "+label)
    return im.get_data()

func _body_rect(model: Node3D,camera: Camera3D,size: Vector2i)->Rect2i:
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for label in LowerBody.PIECES:
        var p: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
        if p==null or p.mesh==null:
            return Rect2i()
        for i in range(8):
            var point: Vector2=camera.unproject_position(p.to_global(p.mesh.get_aabb().get_endpoint(i)))
            if not point.is_finite():
                return Rect2i()
            lo=lo.min(point)
            hi=hi.max(point)
    var a:=Vector2i(int(floor(lo.x))-16,int(floor(lo.y))-16)
    var b:=Vector2i(int(ceil(hi.x))+17,int(ceil(hi.y))+17)
    return Rect2i(a,b-a).intersection(Rect2i(Vector2i.ZERO,size))

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BODY_OUT))==OK,"output")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var actor: Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not LowerBody.apply(actor),"unapproved base excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"certified prerequisites")
            actor.free()
            continue
        var last: MeshInstance3D=actor.find_child("Rodillera_1",true,false) as MeshInstance3D
        var saved: Mesh=last.mesh
        last.mesh=null
        var bad: Dictionary=_state(actor)
        check(not LowerBody.apply(actor) and _state(actor)==bad and not actor.has_meta(LowerBody.FLAG),"late malformed part rejected atomically")
        last.mesh=saved
        var old: Dictionary=_state(actor)
        var old_triangles: int=0
        for label in LowerBody.PIECES:
            var p: MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            old_triangles+=int(p.mesh.get_faces().size()/3)
        if not LowerBody.apply(actor):
            check(false,"apply five lower-body pieces")
            actor.free()
            continue
        var next: Dictionary=_state(actor)
        check(old.size()==next.size() and not LowerBody.apply(actor) and _state(actor)==next,"no duplicate nodes or reapplication")
        var changed: int=0
        var candidate_triangles: int=0
        var unique: Dictionary={}
        for key in old:
            if old[key]==next[key]:
                continue
            changed+=1
            var p: MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
            check(str(p.name) in LowerBody.PIECES and p.mesh is ArrayMesh and _inspect(p.mesh),"closed bevel only on intended piece")
            for field in ["material","transform","visible","parent"]:
                check(old[key][field]==next[key][field],"unchanged "+field)
            check(Face._same_bounds(old[key]["bounds"],next[key]["bounds"]),"exact envelope")
            unique[p.mesh.get_instance_id()]=true
            candidate_triangles+=int(p.mesh.get_faces().size()/3)
        check(changed==5 and unique.size()==3 and old_triangles==60 and candidate_triangles==220,"five replacements, three shared mesh resources, exact measured triangle delta")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"actual pose")
                    var e: Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"unchanged physical grip")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage stage")
            for label in LowerBody.PIECES:
                var p: MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
                check(unique.has(p.mesh.get_instance_id()),"retained geometry through damage")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"changed_parts":changed,"unique_meshes":unique.size(),"triangle_delta":candidate_triangles-old_triangles})
        actor.free()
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
    check(studio.call("_studio_apply_guard_entry","proteccion"),"actual certified Studio model")
    var view: SubViewport=studio.preview
    var eye: Vector3=studio.camera.global_position-studio.model_root.global_position
    var front: float=rad_to_deg(atan2(eye.x,eye.z))+180.0
    studio.call("_infantry_review_look",front,"frontal")
    var before_front: PackedByteArray=await _capture_body(view,"front_previous")
    var size: Vector2i=view.size
    var front_rect: Rect2i=_body_rect(studio.model_root,studio.camera,size)
    studio.call("_infantry_review_look",front+90.0,"lateral")
    var before_side: PackedByteArray=await _capture_body(view,"side_previous")
    var side_rect: Rect2i=_body_rect(studio.model_root,studio.camera,size)
    check(LowerBody.apply(studio.model_root),"actual isolated Studio candidate")
    studio.call("_infantry_review_look",front,"frontal")
    var after_front: PackedByteArray=await _capture_body(view,"front_candidate")
    studio.call("_infantry_review_look",front+90.0,"lateral")
    var after_side: PackedByteArray=await _capture_body(view,"side_candidate")
    var proof: Dictionary={"front":_pixel_proof(before_front,after_front,size,front_rect),"side":_pixel_proof(before_side,after_side,size,side_rect)}
    check(studio.preview==view and _pixel_gate(proof["front"]) and _pixel_gate(proof["side"]),"localized real lower-body render")
    studio.free()
    var file: FileAccess=FileAccess.open(BODY_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"pixel_proof":proof,"scope":"optional lower body; no public route"},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD LOWER BODY REVIEW")
        quit(0)
