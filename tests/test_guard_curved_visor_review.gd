extends "res://tests/test_guard_lower_mask_review.gd"
const Curved=preload("res://scripts/ui/InfantryGuardCurvedVisorReview.gd")
const VISOR_OUT: String="res://build/qa/guard-curved-visor-review"

func _closed_visor(mesh: ArrayMesh)->bool:
    var faces: PackedVector3Array=mesh.get_faces()
    if faces.size()!=336:
        return false
    var unique: Dictionary={}
    var edges: Dictionary={}
    var directions: Dictionary={}
    var center: Vector3=mesh.get_aabb().get_center()
    for i in range(0,faces.size(),3):
        var n: Vector3=(faces[i+1]-faces[i]).cross(faces[i+2]-faces[i])
        if n.length_squared()<1e-14 or n.dot((faces[i]+faces[i+1]+faces[i+2])/3.0-center)>=0.0:
            return false
        for j in range(3):
            var a: String=str(faces[i+j])
            var b: String=str(faces[i+(j+1)%3])
            var key: String=a+"|"+b if a<b else b+"|"+a
            unique[a]=true
            edges[key]=int(edges.get(key,0))+1
            directions[key]=int(directions.get(key,0))+(1 if a<b else -1)
    if unique.size()!=58 or edges.size()!=168:
        return false
    for key in edges:
        if edges[key]!=2 or directions[key]!=0:
            return false
    var arrays: Array=mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    if vertices.size()!=normals.size() or vertices.is_empty():
        return false
    var shared: Dictionary={}
    for i in range(vertices.size()):
        var n: Vector3=normals[i]
        if not n.is_finite() or absf(n.length()-1.0)>1e-4:
            return false
        if shared.has(vertices[i]) and not n.is_equal_approx(shared[vertices[i]]):
            return false
        shared[vertices[i]]=n
    return shared.size()==58

func _visible_triangles(actor: Node3D)->int:
    var total: int=0
    for item in actor.find_children("*","MeshInstance3D",true,false):
        var p: MeshInstance3D=item as MeshInstance3D
        if p.mesh!=null and p.is_visible_in_tree():
            total+=int(p.mesh.get_faces().size()/3)
    return total

func _capture_visor(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing render")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(VISOR_OUT+"/"+label+".png")==OK,"actual capture "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(VISOR_OUT))==OK,"output")
    check(Curved.curved(AABB())==null,"empty mesh rejected")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var actor: Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Curved.apply(actor),"base excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Jaw.apply(actor) or not Mask.apply(actor):
            check(false,"prerequisites")
            actor.free()
            continue
        var reflection: MeshInstance3D=actor.find_child(Curved.REFLECTION,true,false) as MeshInstance3D
        reflection.hide()
        var bad: Dictionary=_state(actor)
        check(not Curved.apply(actor) and _state(actor)==bad and not actor.has_meta(Curved.FLAG),"late malformed reflection atomic")
        reflection.show()
        var before: Dictionary=_state(actor)
        var old: int=_visible_triangles(actor)
        if not Curved.apply(actor):
            check(false,"apply curved visor")
            actor.free()
            continue
        var after: Dictionary=_state(actor)
        check(before.size()==after.size() and not Curved.apply(actor) and _state(actor)==after,"no duplicate nodes or application")
        var changes: int=0
        var meshes: int=0
        for key in before:
            if before[key]==after[key]:
                continue
            changes+=1
            var p: MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
            for field in ["material","transform","parent"]:
                check(before[key][field]==after[key][field],"preserve "+field)
            check(Face._same_bounds(before[key]["bounds"],after[key]["bounds"]),"exact envelope")
            if str(p.name)==Curved.REFLECTION:
                check(not p.visible and before[key]["mesh"]==after[key]["mesh"],"only fake reflection hidden")
            else:
                check(str(p.name) in [Face.BROW,Face.VISOR] and p.mesh is ArrayMesh and _closed_visor(p.mesh),"closed smooth visor")
                check(before[key]["visible"]==after[key]["visible"],"preserve surface visibility")
                meshes+=1
        var delta: int=_visible_triangles(actor)-old
        check(changes==3 and meshes==2 and delta==124,"two surfaces and one highlight; exact triangle budget")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"actual pose")
                    var e: Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"same grip")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage stage")
            for label in [Face.BROW,Face.VISOR,Curved.REFLECTION]:
                var part: MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
                check(part.mesh.get_instance_id()==after[str(actor.get_path_to(part))]["mesh"],"mesh retained")
            check(not reflection.visible,"artificial highlight remains hidden")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"changed_parts":changes,"triangle_delta":delta})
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
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual mask baseline")
    studio.call("_infantry_review_focus",true)
    var actor: Node3D=studio.model_root
    var view: SubViewport=studio.preview
    var camera_size: float=studio.camera.size
    var transform: Transform3D=studio.camera.global_transform
    check(studio._guard_face_focus,"actual native close-up")
    var before_front: PackedByteArray=await _capture_visor(view,"front_previous")
    var size: Vector2i=view.size
    var front_rect: Rect2i=_head_rect(actor,studio.camera,size)
    studio.call("_infantry_review_look",225.0,"oblique")
    var before_side: PackedByteArray=await _capture_visor(view,"side_previous")
    var side_rect: Rect2i=_head_rect(actor,studio.camera,size)
    check(Curved.apply(actor),"actual Studio candidate")
    studio.call("_infantry_review_look",180.0,"frontal")
    var after_front: PackedByteArray=await _capture_visor(view,"front_candidate")
    studio.call("_infantry_review_look",225.0,"oblique")
    var after_side: PackedByteArray=await _capture_visor(view,"side_candidate")
    var proof: Dictionary={"front":_pixel_proof(before_front,after_front,size,front_rect),"side":_pixel_proof(before_side,after_side,size,side_rect)}
    check(studio.preview==view and studio.model_root==actor and _pixel_gate(proof["front"]) and _pixel_gate(proof["side"]),"localized actual close-up differences")
    studio.call("_infantry_review_look",180.0,"frontal")
    check(is_equal_approx(studio.camera.size,camera_size) and studio.camera.global_transform.is_equal_approx(transform),"unchanged frontal framing")
    studio.free()
    var file: FileAccess=FileAccess.open(VISOR_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"pixel_proof":proof,"scope":"optional curved visor; no public route"},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD CURVED VISOR REVIEW")
        quit(0)
