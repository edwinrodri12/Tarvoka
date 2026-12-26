extends SceneTree
# Actual production placement candidate, with independent old-offset reference.
const Ground=preload("res://scripts/ui/InfantryGroundContact.gd")
const Battle=preload("res://scripts/ui/BattleTerrain3D.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Context=preload("res://scripts/ui/G11BattleContextV25.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Biomes=preload("res://scripts/ui/WinterBattleBiome.gd")
const OUT: String="res://build/qa/infantry-ground-contact"
var failures: int=0

func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func check(ok: bool,label: String)->void:
    if not ok:
        failures+=1
        push_error("INFANTRY GROUND CONTACT: "+label)

func _snapshot(model: Node3D)->Dictionary:
    var rows: Dictionary={}
    for node in model.find_children("*","Node3D",true,false):
        var part: Node3D=node as Node3D
        var row: Dictionary={"transform":part.transform,"visible":part.visible}
        if part is MeshInstance3D:
            var mesh: Mesh=(part as MeshInstance3D).mesh
            if mesh!=null:
                row["mesh"]=mesh.get_instance_id()
                row["faces"]=mesh.get_faces()
            var mat: Material=(part as MeshInstance3D).material_override
            row["material"]=mat.get_instance_id() if mat!=null else 0
        rows[str(model.get_path_to(part))]=row
    return rows

func _capture(view: Control,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.preview.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"actual battle frame "+label)
        return PackedByteArray()
    check(image.get_size()==Vector2i(640,400),"visual evidence dimensions")
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png(OUT+"/"+label+".png")==OK,"archive "+label)
    return image.get_data()

func _visual_probe()->Array[Dictionary]:
    var rows: Array[Dictionary]=[]
    var state: Dictionary=Context.make_state(0,Biomes.TEMPERATE)
    var units: Array[Dictionary]=[
        Roles.make_unit("contact_guard",0,Vector2i(3,3),"line"),
        Roles.make_unit("contact_engineer",0,Vector2i(5,3),"engineer")]
    state["units"]=units
    for y in range(2,5):
        for x in range(2,7):
            state["terrain"][y][x]="plain"
    var saved: Dictionary=state.duplicate(true)
    var view: Control=View.new()
    root.add_child(view)
    await process_frame
    check(view.open_from_state(state,"contact_guard",0,false),"actual real tactical view")
    if view._scene==null:
        view.free()
        return rows
    view.holder.stretch=false
    view.preview.size=Vector2i(640,400)
    view.preview.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    for unit in units:
        var id: String=unit["id"]
        var cell: Vector2i=unit["pos"]
        var actor: Node3D=view._scene.get_node_or_null("Unidad3D_"+id) as Node3D
        if actor==null:
            check(false,"real tactical actor "+id)
            continue
        var grounded: Vector3=actor.position
        var original: float=Battle.height_at(view._cells,cell)+0.43
        var snapshot: Dictionary=_snapshot(actor)
        check(bool(actor.get_meta("tarvoka_infantry_ground_contact",false)) and original-grounded.y>0.25,"visible legacy vertical offset corrected")
        view._look_at=grounded+Vector3(0,0.9,0)
        view._camera_size=4.2
        view._yaw=PI*0.75
        view._refresh_camera()
        actor.position.y=original
        var before: PackedByteArray=await _capture(view,id+"_legacy")
        actor.position=grounded
        var after: PackedByteArray=await _capture(view,id+"_grounded")
        check(not before.is_empty() and before!=after,"actual visible placement change "+id)
        check(_snapshot(actor)==snapshot,"visual proof preserves every model part")
        rows.append({"id":id,"legacy_y":original,"grounded_y":grounded.y,"rgba_bytes":after.size(),"different":before!=after})
    check(state==saved,"full tactical view read-only")
    view.close_view(false)
    await process_frame
    await process_frame
    view.free()
    return rows

func _run()->void:
    var records: Array[Dictionary]=[]
    var fan: PackedVector3Array=Ground._fan_points(Vector3(-0.8,0.4,-0.6),Vector3(0.8,0.4,-0.6),Vector3(0,0.4,0.8),Vector3.ZERO,1.2)
    check(fan.has(Vector3(0,0.4,0)) and fan.size()>1,"terrain center and radial intersections included")
    for faction in range(8):
        var cells: Dictionary={}
        for y in range(5):
            for x in range(8):
                var kind: String="plain"
                if x>=5 and y>=2:
                    kind="mountain"
                elif x>=5 and y==0:
                    kind="road"
                cells[Vector2i(x,y)]={"kind":kind,"visible":true,"seen":true,"details":true}
        var units: Array[Dictionary]=[
            {"id":"line_flat","role":"line","faction":0,"hp":10,"pos":Vector2i(1,1)},
            {"id":"engineer_flat","role":"engineer","faction":0,"hp":7,"pos":Vector2i(2,1)},
            {"id":"line_slope","role":"line","faction":0,"hp":10,"pos":Vector2i(5,1)},
            {"id":"engineer_slope","role":"engineer","faction":0,"hp":7,"pos":Vector2i(6,1)}]
        var state: Dictionary={"units":units,"visual_factions":{"0":Style.FACTIONS[faction]["key"],"1":Style.FACTIONS[(faction+5)%8]["key"]}}
        var saved: Dictionary=state.duplicate(true)
        var saved_cells: Dictionary=cells.duplicate(true)
        var scene:=Node3D.new()
        root.add_child(scene)
        var report: Dictionary=Battle._make_units(scene,state,cells,"line_flat",0)
        check(report["detailed"]==4 and report["visible"]==4,"real four-unit factory")
        for unit in units:
            var id: String=unit["id"]
            var cell: Vector2i=unit["pos"]
            var model: Node3D=scene.get_node_or_null("Unidad3D_"+id) as Node3D
            if model==null:
                check(false,"missing real "+id)
                continue
            var origin: Vector3=Battle.world_at(cell)
            var sampler: Callable=func(x: float,z: float)->float: return Battle.height_at(cells,cell,x,z)
            var snapshot: Dictionary=_snapshot(model)
            var automatic_pos: Vector3=model.position
            var automatic: Dictionary=Ground.measure(model,origin,Battle.CELL*0.5,sampler)
            check(bool(model.get_meta("tarvoka_infantry_ground_contact",false)) and not automatic.is_empty(),"actual factory applies ground contact")
            if automatic.is_empty():
                continue
            check(absf(float(automatic["minimum_clearance"])-Ground.CONTACT_GAP)<0.001,"automatic sole contact")
            model.position.y=Battle.height_at(cells,cell)+0.43
            var before_pos: Vector3=model.position
            var before_basis: Basis=model.basis
            var initial: Dictionary=Ground.measure(model,origin,Battle.CELL*0.5,sampler)
            check(not initial.is_empty(),"actual sole measurement "+id)
            if initial.is_empty():
                continue
            # Measure real initial vertical error rather than assuming it
            # from the factory's generic +0.43 ground placement.
            var result: Dictionary=Ground.align_rest(model,origin,Battle.CELL*0.5,sampler)
            check(not result.is_empty(),"ground contact candidate "+id)
            if result.is_empty():
                continue
            var after: Dictionary=result["after"]
            check(model.position.is_equal_approx(automatic_pos),"actual factory equals independent legacy-offset correction")
            check(absf(float(after["minimum_clearance"])-Ground.CONTACT_GAP)<0.001,"actual lowest vertex contacts surface")
            check(_snapshot(model)==snapshot and model.basis==before_basis and model.position.x==before_pos.x and model.position.z==before_pos.z,"only root vertical placement changed")
            for foot in after["feet"]:
                check(float(foot["minimum_clearance"])>=Ground.CONTACT_GAP-0.001,"no boot penetration")
            var first_position: Vector3=model.position
            var repeat: Dictionary=Ground.align_rest(model,origin,Battle.CELL*0.5,sampler)
            check(not repeat.is_empty() and absf(float(repeat["correction"]))<0.001 and model.position.is_equal_approx(first_position),"repeat alignment is stable")
            var bad: Callable=func(_x: float,_z: float)->float: return NAN
            check(Ground.align_rest(model,origin,Battle.CELL*0.5,bad).is_empty() and model.position.is_equal_approx(first_position),"invalid terrain cannot move actor")
            records.append({"faction":faction,"id":id,"initial":initial,"result":result})
        check(state==saved and cells==saved_cells,"authoritative state unchanged")
        scene.free()
    check(records.size()==32,"32 measured real models")
    var hero: Node3D=Models.build("infantry_engineer",0,true,13)
    if hero!=null:
        root.add_child(hero)
        var start: Vector3=hero.position
        var flat: Callable=func(_x: float,_z: float)->float: return 0.0
        check(Ground.align_rest(hero,Vector3.ZERO,1.2,flat).is_empty() and hero.position==start,"hero not modified")
        hero.free()
    else:
        check(false,"hero rejection fixture")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    var visuals: Array[Dictionary]=await _visual_probe()
    check(visuals.size()==2,"both real tactical close views archived")
    var file: FileAccess=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"records":records,"visuals":visuals,"scope":"actual factory placement candidate; sole vertex and terrain fan extrema, not integrated main"},"  "))
        file.close()
    else:
        check(false,"receipt")
    if failures>0:
        quit(1)
    else:
        print("PASS INFANTRY GROUND CONTACT: 32 actual models, no penetration, no geometry or gameplay mutation")
        quit(0)
