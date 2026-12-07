extends "res://tests/test_guard_finish_integration.gd"
const Equipment=preload("res://scripts/ui/InfantryGuardEquipmentReview.gd")
const EQUIPMENT_OUT="res://build/qa/guard-equipment-battle"
var _map_pixel_proof: Dictionary={}

func _identity(actor: Node3D)->Dictionary:
    var result: Dictionary={}
    for item in actor.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        result[str(actor.get_path_to(part))]={"mesh":part.mesh.get_instance_id() if part.mesh!=null else 0,
            "material":part.material_override.get_instance_id() if part.material_override!=null else 0,
            "transform":part.transform,"visible":part.visible}
    return result

func _geometry(actor: Node3D)->Vector2i:
    var meshes: int=0
    var triangles: int=0
    for item in actor.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        meshes+=1
        triangles+=int(part.mesh.get_faces().size()/3)
        var material: StandardMaterial3D=part.get_active_material(0) as StandardMaterial3D
        check(material!=null and material.albedo_color.a>=0.999 and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque actual tactical mesh")
    return Vector2i(meshes,triangles)

func _ground(actor: Node3D,cells: Dictionary)->bool:
    var cell: Vector2i=actor.get_meta("cell")
    var sampler: Callable=func(x: float,z: float)->float: return Battle.height_at(cells,cell,x,z)
    var contact: Dictionary=Ground.measure(actor,Battle.world_at(cell),Battle.CELL*0.5,sampler)
    return not contact.is_empty() and absf(float(contact.get("minimum_clearance",0.0))-Ground.CONTACT_GAP)<0.001

func _rollback_probe()->void:
    var actor: Node3D=Models.build("line",0,true,8)
    root.add_child(actor)
    check(not Equipment.apply(actor),"ordinary art excluded")
    check(Grip.apply(actor) and Shoulder.apply(actor),"review baseline")
    # Deliberately fail the last helper after the first three have edited.
    var clasp: MeshInstance3D=actor.find_child("V2_CierreMochila",true,false) as MeshInstance3D
    var original: Mesh=clasp.mesh
    clasp.mesh=SphereMesh.new()
    var before: Dictionary=_identity(actor)
    check(not Equipment.apply(actor) and _identity(actor)==before,"late failure restores exact resource identities and transforms")
    for flag in Equipment.FLAGS:
        check(not actor.has_meta(flag),"no partial equipment flag")
    clasp.mesh=original
    check(Equipment.apply(actor),"valid retry after rollback")
    var installed: Dictionary=_identity(actor)
    check(not Equipment.apply(actor) and _identity(actor)==installed,"reject repeated application without edits")
    actor.free()

func _eight_factions()->int:
    var checked: int=0
    for pair in range(4):
        var fixture: Dictionary=_fixture()
        var state: Dictionary=fixture["state"]
        var cells: Dictionary=fixture["cells"]
        state["units"]=state["units"].slice(0,2)
        state["visual_factions"]={"0":Style.FACTIONS[pair*2]["key"],"1":Style.FACTIONS[pair*2+1]["key"]}
        var saved: Dictionary=fixture.duplicate(true)
        var parent:=Node3D.new()
        root.add_child(parent)
        var report: Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,true,true,true,true)
        check(report["guard_equipment_count"]==2,"actual faction equipment")
        for side in range(2):
            var actor: Node3D=parent.get_node("Unidad3D_guard_%d"%side) as Node3D
            var panel: MeshInstance3D=actor.find_child("V3_IdentidadMochilaMapa",true,false) as MeshInstance3D
            var material: StandardMaterial3D=panel.material_override as StandardMaterial3D
            var faction: int=pair*2+side
            check(actor.has_meta(Equipment.FLAG) and actor.get_meta("tarvoka_guard_visual_faction",-1)==faction and material.albedo_color.is_equal_approx(Models.faction_paint_color(faction)),"actual faction palette")
            check(_geometry(actor)==Vector2i(68,5700) and _ground(actor,cells),"exact D0 budget and real sole contact")
            checked+=1
        check(saved==fixture,"faction gameplay read-only")
        parent.free()
    return checked

func _equipment_map_capture(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"empty complete map raster")
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.get_size()==Vector2i(640,400) and image.save_png(EQUIPMENT_OUT+"/"+label+".png")==OK,"archive actual map "+label)
    return image.get_data()

func _project_actor(actor: Node3D,cam: Camera3D,size: Vector2i)->Rect2i:
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for item in actor.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        for corner in range(8):
            var world: Vector3=part.to_global(part.mesh.get_aabb().get_endpoint(corner))
            if cam.is_position_behind(world):
                return Rect2i()
            var point: Vector2=cam.unproject_position(world)
            if not point.is_finite():
                return Rect2i()
            lo=lo.min(point)
            hi=hi.max(point)
    if not lo.is_finite() or not hi.is_finite():
        return Rect2i()
    # Small padding covers raster edge sampling, not an arbitrary screen region.
    var a:=Vector2i(int(floor(lo.x))-4,int(floor(lo.y))-4)
    var b:=Vector2i(int(ceil(hi.x))+5,int(ceil(hi.y))+5)
    return Rect2i(a,b-a).intersection(Rect2i(Vector2i.ZERO,size))

func _map_raster(before: PackedByteArray,after: PackedByteArray,size: Vector2i,allowed: Rect2i)->Dictionary:
    if size.x<=0 or size.y<=0 or before.size()!=size.x*size.y*4 or after.size()!=before.size() or not allowed.has_area():
        return {}
    var count: int=0
    var outside: int=0
    var lo:=size
    var hi:=Vector2i(-1,-1)
    for y in range(size.y):
        for x in range(size.x):
            var i: int=(y*size.x+x)*4
            if before[i]==after[i] and before[i+1]==after[i+1] and before[i+2]==after[i+2] and before[i+3]==after[i+3]:
                continue
            var point:=Vector2i(x,y)
            count+=1
            if not allowed.has_point(point):
                outside+=1
            lo=lo.min(point)
            hi=hi.max(point)
    return {"changed_pixels":count,"outside_actor":outside,"changed_bbox":[lo.x,lo.y,hi.x+1,hi.y+1],
        "actor_bbox":[allowed.position.x,allowed.position.y,allowed.end.x,allowed.end.y],"width":size.x,"height":size.y}

func _map_gate(proof: Dictionary)->bool:
    return not proof.is_empty() and proof.get("changed_pixels",0)>=64 and proof.get("outside_actor",-1)==0

func _map_gate_negative_controls()->void:
    var size:=Vector2i(16,16)
    var allowed:=Rect2i(4,4,8,8)
    var blank:=PackedByteArray()
    blank.resize(16*16*4)
    var positive: PackedByteArray=blank.duplicate()
    for y in range(4,12):
        for x in range(4,12):
            positive[(y*16+x)*4]=255
    check(_map_gate(_map_raster(blank,positive,size,allowed)),"localized map positive control")
    check(not _map_gate(_map_raster(blank,blank,size,allowed)),"identical map rejected")
    check(not _map_gate(_map_raster(blank,positive,Vector2i(15,16),allowed)),"invalid raster size rejected")
    positive[0]=255
    check(not _map_gate(_map_raster(blank,positive,size,allowed)),"outside actor change rejected")

func _full_equipment_map()->int:
    var state: Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    state["units"]=[Roles.make_unit("guard_art",0,Vector2i(3,3),"line")]
    for y in range(2,5):
        for x in range(2,5):
            state["terrain"][y][x]="plain"
    state["visual_factions"]={"0":Style.FACTIONS[5]["key"],"1":Style.FACTIONS[0]["key"]}
    var saved: Dictionary=state.duplicate(true)
    var original: Node3D=Battle.build(state,"guard_art",0)
    var equipped: Node3D=Battle.build(state,"guard_art",0,true,true,true,true)
    if original==null or equipped==null:
        check(false,"actual public terrain build")
        if original!=null: original.free()
        if equipped!=null: equipped.free()
        return 0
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
    cam.size=4.2
    view.add_child(cam)
    var focus: Vector3=Battle.world_at(Vector2i(3,3))+Vector3(0,1.0,0)
    cam.position=focus+Vector3(2,2.5,-5)
    cam.look_at(focus)
    cam.current=true
    view.add_child(original)
    view.add_child(equipped)
    var a: Node3D=original.get_node_or_null("Unidad3D_guard_art") as Node3D
    var b: Node3D=equipped.get_node_or_null("Unidad3D_guard_art") as Node3D
    if a==null or b==null:
        check(false,"actual full map Guard")
        view.free()
        return 0
    check(not a.has_meta(Equipment.FLAG) and not a.has_meta("tarvoka_infantry_sculpt_finish_v2"),"ordinary public build remains unchanged")
    check(b.has_meta(Equipment.FLAG) and b.has_meta("tarvoka_infantry_ground_contact") and _geometry(b)==Vector2i(68,5700),"actual full map equipped model")
    equipped.hide()
    var original_rect: Rect2i=_project_actor(a,cam,view.size)
    var first: PackedByteArray=await _equipment_map_capture(view,"map_original")
    original.hide()
    equipped.show()
    var equipped_rect: Rect2i=_project_actor(b,cam,view.size)
    var second: PackedByteArray=await _equipment_map_capture(view,"map_equipment")
    check(original_rect.has_area() and equipped_rect.has_area(),"actual projected actor envelopes")
    _map_pixel_proof=_map_raster(first,second,view.size,original_rect.merge(equipped_rect))
    check(_map_gate(_map_pixel_proof),"actual localized map art change "+str(_map_pixel_proof))
    check(state==saved,"public build read-only")
    view.free()
    return 2

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EQUIPMENT_OUT))==OK,"output")
    _rollback_probe()
    _map_gate_negative_controls()
    var fixture: Dictionary=_fixture()
    var saved: Dictionary=fixture.duplicate(true)
    var state: Dictionary=fixture["state"]
    var cells: Dictionary=fixture["cells"]
    var baseline:=Node3D.new()
    var candidate:=Node3D.new()
    root.add_child(baseline)
    root.add_child(candidate)
    var started: int=Time.get_ticks_usec()
    var original: Dictionary=Battle._make_units(baseline,state,cells,"guard_0",0,false,true,true,true,true)
    var original_us: int=Time.get_ticks_usec()-started
    started=Time.get_ticks_usec()
    var optimized: Dictionary=Battle._make_units(candidate,state,cells,"guard_0",0,true,true,true,true,true)
    var optimized_us: int=Time.get_ticks_usec()-started
    check(original["guard_equipment_count"]==8 and optimized["guard_equipment_count"]==8 and optimized["detailed"]==8 and optimized["visible"]==9 and optimized["hidden_enemies"]==1,"actual detailed cap, fallback and fog")
    check(not candidate.has_node("Unidad3D_hidden") and not candidate.has_node("Unidad3D_dead") and not candidate.get_node("Unidad3D_guard_8").has_meta(Equipment.FLAG),"hidden dead and fallback excluded")
    check(_snapshot(baseline)==_snapshot(candidate),"exact same geometry with sharing")
    var old: Dictionary=_mesh_counts(baseline)
    var new: Dictionary=_mesh_counts(candidate)
    check(old["instances"]==new["instances"] and new["unique_geometry"]<old["unique_geometry"] and new["unique_materials"]==old["unique_materials"],"only exact geometry shared")
    check(optimized["guard_primitive_unique"]+optimized["guard_array_unique"]==new["unique_geometry"],"resource counter reconciles")
    var poses: int=0
    for i in range(8):
        var a: Node3D=baseline.get_node("Unidad3D_guard_%d"%i) as Node3D
        var b: Node3D=candidate.get_node("Unidad3D_guard_%d"%i) as Node3D
        check(b.has_meta(Equipment.FLAG) and _finished(b) and _contact(b) and _ground(b,cells) and _geometry(b)==Vector2i(68,5700),"actual equipment, rest pose and ground")
        for stage in range(5):
            check(Family.set_damage(a,stage) and Family.set_damage(b,stage),"persistent damage")
            check(Models.pose_model("line",a,"attack",0.375) and Models.pose_model("line",b,"attack",0.375),"actual attack animation")
            check(_contact(b) and _finished(b) and b.has_meta(Equipment.FLAG) and _snapshot(a)==_snapshot(b),"exact shared posed actor")
            poses+=1
    var refs: Array=new["weak_refs"]
    baseline.free()
    candidate.free()
    await process_frame
    await process_frame
    var retained: int=0
    for ref in refs:
        if ref.get_ref()!=null:
            retained+=1
    check(retained==0 and fixture==saved,"no retained mesh / no simulation edit")
    for options in [[false,true,true,true],[true,false,true,true],[true,true,false,true],[true,true,true,false]]:
        var parent:=Node3D.new()
        root.add_child(parent)
        var report: Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,options[0],options[1],options[2],options[3])
        check(report["guard_equipment_count"]==0,"all explicit opt-in flags required")
        parent.free()
    var faction_checks: int=_eight_factions()
    check(faction_checks==8,"all eight actual factions")
    var map_images: int=await _full_equipment_map()
    check(map_images==2,"two real full map images")
    old.erase("weak_refs")
    new.erase("weak_refs")
    var receipt: Dictionary={"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"original":old,"optimized":new,"original_factory_us":original_us,"optimized_factory_us":optimized_us,"poses":poses,"retained":retained,"faction_checks":faction_checks,"map_images":map_images,"map_pixel_proof":_map_pixel_proof,"report":optimized,"failures":failures,"scope":"actual battle factory optional art, exact geometry identities; not physical Android FPS"}
    var file: FileAccess=FileAccess.open(EQUIPMENT_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    else:
        check(false,"receipt")
    print("GUARD EQUIPMENT BATTLE ",JSON.stringify(receipt))
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD EQUIPMENT BATTLE")
        quit(0)
