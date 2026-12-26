extends SceneTree
# Real public battle factory A/B. Reuse immutable geometry only; material
# identities, node transforms, damage visibility and tactical state stay local.
const Battle=preload("res://scripts/ui/BattleTerrain3D.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Family=preload("res://scripts/ui/InfantryFamilyV1.gd")
const OUT: String="res://build/qa/guard-primitive-sharing"
var failures: int=0

func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func check(ok: bool,message: String)->void:
    if not ok:
        failures+=1
        push_error("GUARD PRIMITIVE QA: "+message)

func _fixture()->Dictionary:
    var cells: Dictionary={}
    var units: Array[Dictionary]=[]
    for i in range(9):
        var cell:=Vector2i(i%3,i/3)
        cells[cell]={"kind":"plain","visible":true,"seen":true,"details":true}
        units.append({"id":"guard_%d"%i,"role":"line","faction":i%2,"hp":10,"pos":cell})
    var hidden:=Vector2i(0,3)
    var dead:=Vector2i(1,3)
    cells[hidden]={"kind":"plain","visible":false,"seen":true,"details":false}
    cells[dead]={"kind":"plain","visible":true,"seen":true,"details":true}
    units.append({"id":"hidden","role":"line","faction":1,"hp":10,"pos":hidden})
    units.append({"id":"dead","role":"line","faction":0,"hp":0,"pos":dead})
    return {"state":{"units":units},"cells":cells}

func _snapshot(parent: Node3D)->Dictionary:
    var rows: Dictionary={}
    for item in parent.find_children("*","Node3D",true,false):
        var node: Node3D=item as Node3D
        var row: Dictionary={"transform":node.transform,"visible":node.visible}
        if node.has_meta("cell"):
            row["cell"]=node.get_meta("cell")
            row["selected"]=node.get_meta("selected",false)
            row["faction"]=node.get_meta("faction",-1)
        if node is MeshInstance3D:
            var part: MeshInstance3D=node as MeshInstance3D
            if part.mesh!=null:
                row["bounds"]=part.mesh.get_aabb()
                row["surfaces"]=[]
                for i in range(part.mesh.get_surface_count()):
                    var mat: StandardMaterial3D=part.get_active_material(i) as StandardMaterial3D
                    row["surfaces"].append({"arrays":part.mesh.surface_get_arrays(i),
                        "material":null if mat==null else [mat.albedo_color,mat.metallic,mat.roughness,mat.transparency]})
        var path: String=str(parent.get_path_to(node))
        # The untouched ninth fallback receives a process-global anonymous
        # Godot name. Compare its real indexed child slot, not the auto ID.
        if str(node.get_parent().name)=="Unidad3D_guard_8" and str(node.name).begins_with("@MeshInstance3D@"):
            check(node is MeshInstance3D and node.get_parent().get_child_count()==1,"exact anonymous fallback contract")
            path="Unidad3D_guard_8/fallback_%d"%node.get_index()
        check(not rows.has(path),"unique snapshot path "+path)
        rows[path]=row
    return rows

func _mesh_counts(parent: Node3D)->Dictionary:
    var geometry: Dictionary={}
    var materials: Dictionary={}
    var instances: int=0
    var refs: Array[WeakRef]=[]
    for i in range(8):
        var actor: Node3D=parent.get_node("Unidad3D_guard_%d"%i) as Node3D
        for item in actor.find_children("*","MeshInstance3D",true,false):
            var part: MeshInstance3D=item as MeshInstance3D
            if not part.mesh is PrimitiveMesh:
                continue
            instances+=1
            var mesh: Mesh=part.mesh
            var id: int=mesh.get_instance_id()
            if not geometry.has(id):
                geometry[id]=true
                refs.append(weakref(mesh))
            var mat: Material=part.material_override
            if mat!=null:
                materials[mat.get_instance_id()]=true
    return {"instances":instances,"unique_geometry":geometry.size(),
        "unique_materials":materials.size(),"weak_refs":refs}

func _capture(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"empty actual frame "+label)
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.get_size()==Vector2i(640,400),"raster size")
    check(image.save_png(OUT+"/"+label+".png")==OK,"archive "+label)
    return image.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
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
    cam.size=12.0
    view.add_child(cam)
    cam.position=Vector3(10,9,-10)
    cam.look_at(Vector3(Battle.CELL,0.8,Battle.CELL))
    cam.current=true
    var fixture: Dictionary=_fixture()
    var state: Dictionary=fixture["state"]
    var cells: Dictionary=fixture["cells"]
    var saved: Dictionary=fixture.duplicate(true)
    var baseline:=Node3D.new()
    var candidate:=Node3D.new()
    view.add_child(baseline)
    view.add_child(candidate)
    var started: int=Time.get_ticks_usec()
    var original: Dictionary=Battle._make_units(baseline,state,cells,"guard_0",0,false)
    var original_us: int=Time.get_ticks_usec()-started
    started=Time.get_ticks_usec()
    var optimized: Dictionary=Battle._make_units(candidate,state,cells,"guard_0",0)
    var optimized_us: int=Time.get_ticks_usec()-started
    check(original["visible"]==9 and optimized["visible"]==9 and optimized["detailed"]==8 and optimized["hidden_enemies"]==1,"actual public renderer budget and fog")
    check(not candidate.has_node("Unidad3D_hidden") and not candidate.has_node("Unidad3D_dead"),"hidden and dead excluded")
    check(_snapshot(baseline)==_snapshot(candidate),"all baseline/candidate geometry, transforms and materials equal")
    var old: Dictionary=_mesh_counts(baseline)
    var new: Dictionary=_mesh_counts(candidate)
    check(old["instances"]==new["instances"] and old["unique_geometry"]==old["instances"],"baseline individual primitive resources")
    check(new["unique_geometry"]<old["unique_geometry"] and new["unique_materials"]==old["unique_materials"] and new["unique_materials"]==new["instances"],"only geometry shared")
    check(optimized["guard_primitive_instances"]==new["instances"] and optimized["guard_primitive_unique"]==new["unique_geometry"] and optimized["guard_primitive_reused"]==new["instances"]-new["unique_geometry"],"resource report reconciles actual identities")
    # Independent same-scene actor identities and animation.
    var a: Node3D=baseline.get_node("Unidad3D_guard_0") as Node3D
    var b: Node3D=candidate.get_node("Unidad3D_guard_0") as Node3D
    var other: Node3D=candidate.get_node("Unidad3D_guard_1") as Node3D
    var other_before: Dictionary=_snapshot(other)
    var isolation: int=0
    var comparisons: int=0
    var pristine: PackedByteArray=PackedByteArray()
    for stage in range(5):
        check(Family.set_damage(a,stage) and Family.set_damage(b,stage),"damage D%d"%stage)
        check(Models.pose_model("line",a,"move",0.375) and Models.pose_model("line",b,"move",0.375),"actual Guard movement")
        check(_snapshot(baseline)==_snapshot(candidate),"same exact posed model D%d"%stage)
        check(_snapshot(other)==other_before and Family.damage_stage(other)==0,"other actor independent")
        isolation+=1
        if stage in [0,3]:
            baseline.show()
            candidate.hide()
            var first: PackedByteArray=await _capture(view,"d%d_baseline"%stage)
            baseline.hide()
            candidate.show()
            var second: PackedByteArray=await _capture(view,"d%d_shared"%stage)
            check(not first.is_empty() and first==second,"exact native frame D%d"%stage)
            if stage==0:
                pristine=first
            else:
                check(not pristine.is_empty() and pristine!=first,"D3 marks visibly change front raster")
            if first==second and not first.is_empty():
                comparisons+=1
    var material_a: StandardMaterial3D=b.find_child("FaccionPecho",true,false).material_override as StandardMaterial3D
    var material_b: StandardMaterial3D=other.find_child("FaccionPecho",true,false).material_override as StandardMaterial3D
    check(material_a!=material_b,"faction material ownership")
    var color: Color=material_a.albedo_color
    material_a.albedo_color=Color.MAGENTA
    check(_snapshot(other)==other_before,"material mutation isolated")
    material_a.albedo_color=color
    material_a=null
    material_b=null
    check(fixture==saved,"read-only gameplay state and visibility")
    var refs: Array=new["weak_refs"]
    baseline.free()
    candidate.free()
    await process_frame
    await process_frame
    var retained: int=0
    for ref in refs:
        if ref.get_ref()!=null:
            retained+=1
    check(retained==0,"no pool retained after map free")
    view.free()
    old.erase("weak_refs")
    new.erase("weak_refs")
    var receipt: Dictionary={"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),
        "original":old,"optimized":new,"original_factory_us":original_us,"optimized_factory_us":optimized_us,
        "report":optimized,"exact_raster_comparisons":comparisons,"damage_isolation_checks":isolation,
        "retained_geometry":retained,"scope":"primitive mesh resource identities, not total memory, draw calls or phone FPS"}
    var file: FileAccess=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    else:
        check(false,"write receipt")
    print("GUARD PRIMITIVE SHARING ",JSON.stringify(receipt))
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD PRIMITIVE SHARING: actual public map, exact geometry and pixels, independent actors")
        quit(0)
