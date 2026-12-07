extends "res://tests/test_guard_grip_review.gd"
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const ARMOR_OUT="res://build/qa/guard-armor-finish"

func _inspect(mesh: ArrayMesh)->bool:
    var faces: PackedVector3Array=mesh.get_faces()
    if faces.size()!=132:
        return false
    var edges: Dictionary={}
    var directions: Dictionary={}
    var unique: Dictionary={}
    var bounds: AABB=mesh.get_aabb()
    for i in range(0,faces.size(),3):
        var normal: Vector3=(faces[i+1]-faces[i]).cross(faces[i+2]-faces[i])
        if normal.length_squared()<1e-14 or normal.dot((faces[i]+faces[i+1]+faces[i+2])/3.0-bounds.get_center())>=0.0:
            return false
        for j in range(3):
            var a: String=str(faces[i+j])
            var b: String=str(faces[i+(j+1)%3])
            var edge: String=a+"|"+b if a<b else b+"|"+a
            unique[a]=true
            edges[edge]=int(edges.get(edge,0))+1
            directions[edge]=int(directions.get(edge,0))+(1 if a<b else -1)
    if unique.size()!=24 or edges.size()!=66:
        return false
    for key in edges:
        if edges[key]!=2 or directions[key]!=0:
            return false
    return true

func _state(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var p: MeshInstance3D=item as MeshInstance3D
        if p.mesh!=null:
            rows[str(model.get_path_to(p))]={"mesh":p.mesh.get_instance_id(),"material":p.material_override.get_instance_id() if p.material_override!=null else 0,"bounds":p.mesh.get_aabb(),"transform":p.transform,"visible":p.visible,"parent":p.get_parent().get_instance_id()}
    return rows

func _capture_armor(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing render")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(ARMOR_OUT+"/"+label+".png")==OK,"actual render "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ARMOR_OUT))==OK,"output")
    check(Armor.molded_box(Vector3.ZERO,0.01)==null and Armor.molded_box(Vector3.ONE,NAN)==null and Armor.molded_box(Vector3.ONE,0.5)==null,"reject invalid geometry")
    var receipts: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("line",faction,true,8)
        root.add_child(model)
        check(not Armor.apply(model),"original excluded")
        if not Grip.apply(model) or not Shoulder.apply(model) or not Boot.apply(model) or not Trim.apply(model):
            check(false,"prerequisites")
            model.free()
            continue
        var malformed: MeshInstance3D=model.find_child("V3_IdentidadRodillaMapa_1",true,false) as MeshInstance3D
        var prior_mesh: Mesh=malformed.mesh
        malformed.mesh=null
        var incomplete: Dictionary=_state(model)
        check(not Armor.apply(model) and _state(model)==incomplete and not model.has_meta(Armor.FLAG),"atomic failure")
        malformed.mesh=prior_mesh
        var before: Dictionary=_state(model)
        if not Armor.apply(model):
            check(false,"install molded armor")
            model.free()
            continue
        var after: Dictionary=_state(model)
        check(not Armor.apply(model) and _state(model)==after and before.size()==after.size(),"duplicate rejected / no new nodes")
        var changes: int=0
        for key in before:
            if before[key]!=after[key]:
                changes+=1
                var p: MeshInstance3D=model.get_node(NodePath(key)) as MeshInstance3D
                check(str(p.name).begins_with("Hombrera_") or str(p.name).begins_with("V3_IdentidadRodillaMapa_"),"only intended armor")
                check(p.mesh is ArrayMesh and _inspect(p.mesh),"44 closed correctly oriented triangles")
                for field in ["material","transform","visible","parent"]:
                    check(before[key][field]==after[key][field],"unchanged "+field)
                var old: AABB=before[key]["bounds"]
                var now: AABB=after[key]["bounds"]
                check(old.position.is_equal_approx(now.position) and old.size.is_equal_approx(now.size),"exact same outer envelope")
        check(changes==4,"exact four parts")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",model,kind,phase,heading),"actual pose")
                    var error: Dictionary=_error(model)
                    check(error.get("wrist",1.0)<1e-5 and error.get("elbow",1.0)<1e-5,"same physical hand contact")
                    poses+=1
        receipts.append({"faction":faction,"poses":poses,"changed_parts":changes,"triangles_per_part":44})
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
    check(studio.call("_studio_apply_guard_entry","insignia"),"actual preceding Studio variant")
    var view: SubViewport=studio.preview
    var eye: Vector3=studio.camera.global_position-studio.model_root.global_position
    studio.call("_infantry_review_look",rad_to_deg(atan2(eye.x,eye.z))+180.0,"frontal")
    var before_image: PackedByteArray=await _capture_armor(view,"studio_previous")
    check(Armor.apply(studio.model_root),"actual shared Studio model")
    var after_image: PackedByteArray=await _capture_armor(view,"studio_armor")
    check(studio.preview==view and not before_image.is_empty() and before_image!=after_image,"real visible geometry change")
    studio.free()
    var file: FileAccess=FileAccess.open(ARMOR_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":receipts,"failures":failures,"scope":"isolated shoulder and knee armor chamfer review; no public route"},"  "))
        file.close()
    else:
        check(false,"receipt")
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD MOLDED ARMOR FINISH")
        quit(0)
