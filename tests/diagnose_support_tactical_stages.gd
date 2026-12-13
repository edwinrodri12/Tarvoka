extends "res://tests/diagnose_support_tactical_art.gd"

# Isolated diagnostic of authored layer prefixes. Never used by production.
# No stage is an approved replacement for either studio model.
const EW2=preload("res://scripts/ui/G15ChassisAndMastFinishV2.gd")
const EW3=preload("res://scripts/ui/G15ShelterCabFinishV3.gd")
const EW4=preload("res://scripts/ui/G15AntennaMechanicsV4.gd")
const EW5=preload("res://scripts/ui/G15AntennaFinishDamageV5.gd")
const EW6=preload("res://scripts/ui/G15ArmoredExteriorV6.gd")
const EW7=preload("res://scripts/ui/G15MechanicalExteriorV7.gd")
const EW8=preload("res://scripts/ui/G15ContinuitySuspensionV8.gd")
const LOG2=preload("res://scripts/ui/G16LogisticsExteriorV2.gd")
const LOG3=preload("res://scripts/ui/G16LogisticsMechanicsDamageV3.gd")
const LOG4=preload("res://scripts/ui/G16LogisticsSculptDamageV4.gd")

func _stage_model(code: String,stage: int,faction: int) -> Node3D:
    # Full controls go through the untouched production factory.
    if code=="G15" and stage==11:
        return Models.build("ew_mobile",faction,true,6)
    if code=="G16" and stage==6:
        return Models.build("logistics_mobile",faction,true,8)
    var model:=Node3D.new()
    var paint: Color=Models.faction_paint_color(faction)
    var ok: bool=false
    if code=="G15":
        model.name="Modelo3D_ew_mobile"
        ok=G15.build(model,paint,false)
        if ok and stage>=2:
            ok=EW2.apply(model)
        if ok and stage>=3:
            ok=EW3.apply(model)
        if ok and stage>=4:
            ok=EW4.apply(model,paint)
        if ok and stage>=5:
            ok=EW5.apply(model,paint)
        if ok and stage>=6:
            ok=EW6.apply(model,paint)
        if ok and stage>=7:
            ok=EW7.apply(model,paint)
        if ok and stage>=8:
            ok=EW8.apply(model,paint)
    elif code=="G16":
        model.name="Modelo3D_logistics_mobile"
        ok=G16.build(model,paint,false)
        if ok and stage>=2:
            ok=LOG2.apply(model,paint)
        if ok and stage>=3:
            ok=LOG3.apply(model,paint)
        if ok and stage>=4:
            ok=LOG4.apply(model,paint)
    if not ok:
        model.free()
        return null
    model.scale=Vector3.ONE*0.83
    model.position.y=0.0
    return model

func _inspect_stage(code: String,stage: int,faction: int) -> void:
    var started: int=Time.get_ticks_usec()
    var model: Node3D=_stage_model(code,stage,faction)
    var construction: int=Time.get_ticks_usec()-started
    var label: String="stage-%s-v%02d"%[code.to_lower(),stage]
    check(model!=null,"authored prefix "+label+" faction "+str(faction))
    if model==null:
        return
    viewport.add_child(model)
    var art: String="ew_mobile" if code=="G15" else "logistics_mobile"
    var initial: Dictionary=snapshot(model)
    var idle: Dictionary=measure(model)
    check(idle["visible_triangles"]>0 and idle["visible_mesh_nodes"]>0,"visible "+label)
    var record: Dictionary={"code":code,"stage":stage,"faction":faction,"full_factory":(code=="G15" and stage==11) or (code=="G16" and stage==6),"construction_us":construction,"idle":idle,"poses":{}}
    if faction==0:
        await capture(model,label+"-idle",idle)
    var service: String="jam" if code=="G15" else "resupply"
    var damage: String="damage" if code=="G15" else "hit"
    for kind in ["move",service,damage]:
        var amount: float=0.55 if kind=="move" else 0.75
        var posed: bool=Models.pose_model(art,model,kind,amount,Vector2i(0,-1))
        check(posed,"pose available "+label+" "+kind)
        var state: Dictionary=measure(model)
        check(state["visible_mesh_nodes"]>0 and state["visible_triangles"]>0,"nonempty "+label+" "+kind)
        if faction==0 and kind!="move":
            await capture(model,label+"-"+kind,state)
        Models.restore_model_pose(art,model)
        record["poses"][kind]={"geometry":state,"restored":snapshot(model)==initial}
    records.append(record)
    model.free()
    await process_frame

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"stage output")
    viewport=SubViewport.new()
    viewport.size=Vector2i(960,720)
    viewport.own_world_3d=true
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var world:=WorldEnvironment.new()
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#25333e")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#c9d8e0")
    environment.ambient_light_energy=0.9
    world.environment=environment
    viewport.add_child(world)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-42,-28,0)
    sun.light_energy=2.1
    viewport.add_child(sun)
    camera=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.near=0.5
    camera.far=24.0
    viewport.add_child(camera)
    camera.current=true
    for stage in [1,4,5,8,11]:
        for faction in range(-1,8):
            await _inspect_stage("G15",stage,faction)
    for stage in [1,3,4,6]:
        for faction in range(-1,8):
            await _inspect_stage("G16",stage,faction)
    check(records.size()==81 and captures.size()==27,"complete stage matrix")
    var receipt: Dictionary={"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"diagnosis_only":true,"failures":failures,"records":records,"captures":captures,"limits":["Authored layer prefixes are experiments, not approved tactical models.","Mesh counts and conservative bounds are not GPU timings.","Restoration covers mesh transforms and visibility, not every material property or effect.","No gameplay, production art, viewer or tactical integration changes."]}
    var file:=FileAccess.open(OUT.path_join("stages.json"),FileAccess.WRITE)
    if file==null:
        quit(1)
        return
    file.store_string(JSON.stringify(receipt,"  ")+"\n")
    file.close()
    viewport.free()
    if failures>0:
        quit(1)
        return
    print("PASS SUPPORT TACTICAL STAGE SWEEP: 81 layer variants, 243 pose observations, 27 captures")
    quit(0)
