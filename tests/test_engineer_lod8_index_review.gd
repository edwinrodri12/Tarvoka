extends "res://tests/test_engineer_v17_outer_armor.gd"

const Review=preload("res://scripts/ui/InfantryEngineerLod8IndexReview.gd")
const INDEX_OUT: String="res://build/qa/engineer-lod8-index"

func _synthetic()->void:
    var arrays: Array=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([
        Vector3.ZERO,Vector3.UP,Vector3.RIGHT,
        Vector3.RIGHT,Vector3.UP,Vector3(1,1,0)])
    var normals:=PackedVector3Array()
    for i in range(6):
        normals.append(Vector3.FORWARD)
    arrays[Mesh.ARRAY_NORMAL]=normals
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var diagnostic: Dictionary={}
    var indexed_mesh: ArrayMesh=Review.indexed(mesh,diagnostic)
    print("INDEX synthetic: ",diagnostic)
    check(indexed_mesh!=null,"two-triangle fixture can be indexed")
    if indexed_mesh!=null:
        check(indexed_mesh.get_faces()==mesh.get_faces() and Review.payload(indexed_mesh)==92 and Review.payload(mesh)==120,"exact fixture faces and smaller payload")
        check(Review.indexed(indexed_mesh)==null,"already indexed resource is excluded")
    arrays[Mesh.ARRAY_COLOR]=PackedColorArray([Color.RED,Color.RED,Color.RED,Color.BLUE,Color.BLUE,Color.BLUE])
    var colored:=ArrayMesh.new()
    colored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    check(Review.indexed(colored)==null,"unsupported color channel never discarded")
    arrays[Mesh.ARRAY_COLOR]=null
    normals[3]=Vector3.UP
    arrays[Mesh.ARRAY_NORMAL]=normals
    var hard_edge:=ArrayMesh.new()
    hard_edge.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    var hard_indexed: ArrayMesh=Review.indexed(hard_edge)
    if hard_indexed!=null:
        check(hard_indexed.surface_get_array_len(0)>=5,"hard edge not welded for false savings")

func _state(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if part.mesh!=null and part.is_visible_in_tree():
            rows[str(model.get_path_to(part))]={"node":part,"mesh":part.mesh,
                "material":part.get_active_material(0),"transform":part.transform,
                "faces":part.mesh.get_faces()}
    return rows

func _capture(view: SubViewport,label: String)->Image:
    await process_frame
    await process_frame
    var photo: Image=view.get_texture().get_image()
    check(photo!=null and not photo.is_empty(),"native image "+label)
    if photo!=null and not photo.is_empty():
        check(photo.save_png(INDEX_OUT+"/"+label+".png")==OK,"archive "+label)
        photos+=1
    return photo

func _run()->void:
    _synthetic()
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(INDEX_OUT))==OK,"QA output")
    var view:=SubViewport.new()
    view.size=Vector2i(840,700)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#182a39")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#e7eff4")
    env.ambient_light_energy=0.83
    world.environment=env
    view.add_child(world)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-50,-38,0)
    sun.light_energy=2.45
    view.add_child(sun)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=3.6
    view.add_child(camera)
    camera.position=Vector3(-4.1,2.25,-2.6)
    camera.look_at(Vector3(0,1.40,0),Vector3.UP)
    camera.current=true
    var hero: Node3D=Models.build("infantry_engineer",0,true,13)
    check(hero!=null and Review.prepare(hero).is_empty(),"hero excluded")
    if hero!=null:
        hero.free()
    var other: Node3D=Models.build("line",0,true,8)
    check(other!=null and Review.prepare(other).is_empty(),"other role excluded")
    if other!=null:
        other.free()
    var records: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("infantry_engineer",faction,true,8)
        check(model!=null,"real factory")
        if model==null:
            continue
        view.add_child(model)
        Models.restore_model_pose("infantry_engineer",model)
        var before: Dictionary=_state(model)
        var plan: Dictionary=Review.prepare(model)
        var entries: Array=plan.get("entries",[])
        print("INDEX faction ",faction,": ",plan.get("reasons",{}))
        check(not entries.is_empty() and int(plan.get("before_bytes",0))>int(plan.get("after_bytes",0)),"actual unique geometry payload reduced")
        if entries.is_empty():
            model.free()
            continue
        check(int(plan.get("excluded_shield_instances",0))>0,"articulated shield exclusion exercised")
        for entry in entries:
            check(not Review.excluded_scope(entry["part"] as MeshInstance3D,model),"no indexed shield part")
        var photo_before: Image=await _capture(view,"before_f%d"%faction)
        check(Review.switch(plan,true),"atomic index candidate swap")
        var after: Dictionary=_state(model)
        check(before.size()==after.size(),"same visible hierarchy")
        for path in before:
            check(after.has(path),"same node path "+str(path))
            if not after.has(path):
                continue
            var b: Dictionary=before[path]
            var a: Dictionary=after[path]
            check(b["node"]==a["node"] and b["transform"]==a["transform"] and b["material"]==a["material"] and b["faces"]==a["faces"],"exact real face stream, material and transform "+str(path))
        var photo_after: Image=await _capture(view,"after_f%d"%faction)
        check(photo_before!=null and photo_after!=null and photo_before.get_data()==photo_after.get_data(),"exact same-camera native pixels F%d"%faction)
        for spec in [["move",0.375],["aim",0.8],["attack",0.22],["repair",0.25],["capture",0.5]]:
            check(Models.pose_model("infantry_engineer",model,str(spec[0]),float(spec[1])),"real pose "+str(spec[0]))
            for entry in entries:
                check((entry["part"] as MeshInstance3D).mesh==entry["after"],"pose retains indexed resource")
        Models.restore_model_pose("infantry_engineer",model)
        check(Review.switch(plan,false),"restore exact original resources")
        for entry in entries:
            check((entry["part"] as MeshInstance3D).mesh==entry["before"],"restored resource identity")
        var row: Dictionary=plan.duplicate()
        row.erase("entries")
        row["faction"]=faction
        row["replaced_instances"]=entries.size()
        records.append(row)
        model.free()
    check(records.size()==8 and photos==16,"complete eight-faction pixel evidence")
    var file: FileAccess=FileAccess.open(INDEX_OUT+"/native-receipt.json",FileAccess.WRITE)
    check(file!=null,"native receipt")
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"measurement":"exact encoded vertex/normal/tangent buffer and 16-bit index bytes, unique accepted source resources only; not total GPU memory or FPS","records":records},"  "))
        file.close()
    if failed>0:
        push_error("FAIL ENGINEER LOD8 LOSSLESS INDEX: %d"%failed)
        quit(1)
    else:
        print("PASS ENGINEER LOD8 LOSSLESS INDEX: 8 factions; 16 native PNG; exact face streams and pixels")
        quit(0)
