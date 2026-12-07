extends "res://tests/test_guard_equipment_battle.gd"
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const FACE_BATTLE_OUT="res://build/qa/guard-face-battle"

func _face_factions()->int:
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
        var report: Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,true,true,true,true,true)
        check(report["guard_equipment_count"]==2 and report["guard_face_count"]==2,"actual faction equipment")
        for side in range(2):
            var actor: Node3D=parent.get_node("Unidad3D_guard_%d"%side) as Node3D
            var panel: MeshInstance3D=actor.find_child("V3_IdentidadMochilaMapa",true,false) as MeshInstance3D
            var material: StandardMaterial3D=panel.material_override as StandardMaterial3D
            var faction: int=pair*2+side
            check(actor.has_meta(Equipment.FLAG) and actor.has_meta(Face.FLAG) and actor.get_meta("tarvoka_guard_visual_faction",-1)==faction and material.albedo_color.is_equal_approx(Models.faction_paint_color(faction)),"actual faction palette")
            check(_geometry(actor)==Vector2i(68,5508) and _ground(actor,cells),"exact D0 budget and real sole contact")
            checked+=1
        check(saved==fixture,"faction gameplay read-only")
        parent.free()
    return checked

func _face_map_capture(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"empty complete map raster")
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.get_size()==Vector2i(640,400) and image.save_png(FACE_BATTLE_OUT+"/"+label+".png")==OK,"archive actual map "+label)
    return image.get_data()

func _full_face_map()->int:
    var state: Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    state["units"]=[Roles.make_unit("guard_art",0,Vector2i(3,3),"line")]
    for y in range(2,5):
        for x in range(2,5):
            state["terrain"][y][x]="plain"
    state["visual_factions"]={"0":Style.FACTIONS[5]["key"],"1":Style.FACTIONS[0]["key"]}
    var saved: Dictionary=state.duplicate(true)
    var original: Node3D=Battle.build(state,"guard_art",0,true,true,true,true)
    var equipped: Node3D=Battle.build(state,"guard_art",0,true,true,true,true,true)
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
    check(a.has_meta(Equipment.FLAG) and not a.has_meta(Face.FLAG) and _geometry(a)==Vector2i(68,5700),"previous public review remains unchanged")
    check(b.has_meta(Equipment.FLAG) and b.has_meta(Face.FLAG) and b.has_meta("tarvoka_infantry_ground_contact") and _geometry(b)==Vector2i(68,5508),"actual full map equipped model")
    equipped.hide()
    var first: PackedByteArray=await _face_map_capture(view,"map_equipment")
    original.hide()
    equipped.show()
    var second: PackedByteArray=await _face_map_capture(view,"map_face")
    check(not first.is_empty() and not second.is_empty() and first!=second,"actual game map art changed")
    check(state==saved,"public build read-only")
    view.free()
    return 2

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FACE_BATTLE_OUT))==OK,"output")
    var fixture: Dictionary=_fixture()
    var saved: Dictionary=fixture.duplicate(true)
    var state: Dictionary=fixture["state"]
    var cells: Dictionary=fixture["cells"]
    var baseline:=Node3D.new()
    var candidate:=Node3D.new()
    root.add_child(baseline)
    root.add_child(candidate)
    var original: Dictionary=Battle._make_units(baseline,state,cells,"guard_0",0,false,true,true,true,true,true)
    var optimized: Dictionary=Battle._make_units(candidate,state,cells,"guard_0",0,true,true,true,true,true,true)
    check(original["guard_face_count"]==8 and optimized["guard_face_count"]==8 and optimized["guard_equipment_count"]==8 and optimized["detailed"]==8 and optimized["visible"]==9 and optimized["hidden_enemies"]==1,"factory honors cap and fog")
    check(not candidate.has_node("Unidad3D_hidden") and not candidate.has_node("Unidad3D_dead") and not candidate.get_node("Unidad3D_guard_8").has_meta(Face.FLAG),"no hidden, dead or fallback facial art")
    check(_snapshot(baseline)==_snapshot(candidate),"shared exact facial geometry")
    var old: Dictionary=_mesh_counts(baseline)
    var new: Dictionary=_mesh_counts(candidate)
    check(old["instances"]==new["instances"] and new["unique_geometry"]<old["unique_geometry"] and new["unique_materials"]==old["unique_materials"],"share geometry only")
    check(optimized["guard_primitive_unique"]+optimized["guard_array_unique"]==new["unique_geometry"],"resource counts reconcile")
    var poses: int=0
    for i in range(8):
        var a: Node3D=baseline.get_node("Unidad3D_guard_%d"%i) as Node3D
        var b: Node3D=candidate.get_node("Unidad3D_guard_%d"%i) as Node3D
        check(a.has_meta(Face.FLAG) and b.has_meta(Face.FLAG) and _finished(b) and _contact(b) and _ground(b,cells) and _geometry(b)==Vector2i(68,5508),"actual face, rest and ground")
        var ids: Dictionary={}
        for label in [Face.BROW,Face.VISOR,Face.EAR%-1,Face.EAR%1]:
            var part: MeshInstance3D=b.find_child(label,true,false) as MeshInstance3D
            check(part!=null and part.mesh is ArrayMesh,"actual face part")
            if part!=null and part.mesh!=null:
                ids[label]=part.mesh.get_instance_id()
        for stage in range(5):
            check(Family.set_damage(a,stage) and Family.set_damage(b,stage),"damage")
            check(Models.pose_model("line",a,"attack",0.375) and Models.pose_model("line",b,"attack",0.375),"attack")
            check(_snapshot(a)==_snapshot(b) and _contact(b) and _finished(b),"shared posed geometry and grip")
            for label in ids:
                var part: MeshInstance3D=b.find_child(label,true,false) as MeshInstance3D
                check(part!=null and part.mesh.get_instance_id()==ids[label],"retain face mesh during pose and damage")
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
    check(retained==0 and fixture==saved,"no retained resource or simulation edit")
    for options in [[false,true,true,true,true],[true,false,true,true,true],[true,true,false,true,true],[true,true,true,false,true],[true,true,true,true,false]]:
        var parent:=Node3D.new()
        root.add_child(parent)
        var report: Dictionary=Battle._make_units(parent,state,cells,"guard_0",0,true,options[0],options[1],options[2],options[3],options[4])
        check(report["guard_face_count"]==0,"all five explicit options required")
        if options==[true,true,true,true,false]:
            check(report["guard_equipment_count"]==8 and _geometry(parent.get_node("Unidad3D_guard_0"))==Vector2i(68,5700),"previous equipped variant remains unchanged")
        parent.free()
    var faction_checks: int=_face_factions()
    check(faction_checks==8,"all eight factions")
    var map_images: int=await _full_face_map()
    check(map_images==2,"two real public map images")
    old.erase("weak_refs")
    new.erase("weak_refs")
    var receipt: Dictionary={"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"original":old,"optimized":new,"poses":poses,"retained":retained,"faction_checks":faction_checks,"map_images":map_images,"report":optimized,"failures":failures,"scope":"opt-in facial protection in actual battle factory; no default activation"}
    var file: FileAccess=FileAccess.open(FACE_BATTLE_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    else:
        check(false,"receipt")
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD FACE BATTLE")
        quit(0)
