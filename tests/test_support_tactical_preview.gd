extends SceneTree
const Preview=preload("res://scripts/ui/SupportTacticalPreview.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const G16Mechanics=preload("res://scripts/ui/G16LogisticsMechanicsDamageV3.gd")
const OUT="res://build/qa/support-tactical-preview"
var failures: int=0
var records: Array[Dictionary]=[]

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,message: String) -> void:
    if not ok:
        failures+=1
        push_error("Support tactical preview: "+message)

func unit(id: String,role: String,cell: Vector2i,hp: int,side: int=0) -> Dictionary:
    return {"id":id,"role":role,"pos":cell,"hp":hp,"faction":side,"domain":"ground","target_domains":[]}

func _actor(scene: Node3D,id: String) -> Node3D:
    return scene.get_node_or_null("Unidad3D_"+id) as Node3D

func _is_preview(model: Node3D) -> bool:
    return model!=null and bool(model.get_meta(Preview.FLAG,false))

func verify_factory() -> void:
    for role: String in ["ew","logistics"]:
        var hp: int=int(Arsenal.profile(role)["hp"])
        for faction: int in range(8):
            for health: int in [hp,hp-2,hp-4,1]:
                var model: Node3D=Preview.build(role,faction,health,Terrain.CELL)
                check(_is_preview(model),"full finish "+role+" faction "+str(faction))
                if model==null:
                    continue
                var bounds: AABB=model.get_meta("support_preview_bounds")
                var radius: float=maxf(maxf(absf(bounds.position.x),absf(bounds.end.x)),maxf(absf(bounds.position.z),absf(bounds.end.z)))
                var stage: int=Preview.damage_stage(role,health)
                check(radius<=Terrain.CELL*Preview.FILL*0.5+0.0001,"within centered tile")
                check(model.get_meta("support_preview_damage")==stage,"damage receipt")
                check(model.get_meta("support_preview_faction")==faction,"faction receipt")
                if role=="ew":
                    check(model.get_meta("tarvoka_g15_v5_visual_damage",-1)==stage,"actual G15 damage")
                else:
                    check(G16Mechanics.stage(model)==stage,"actual G16 damage")
                records.append({"role":role,"faction":faction,"hp":health,"stage":stage,
                    "scale":model.scale.x,"radius":radius,"triangles":model.get_meta("support_preview_triangles"),
                    "mesh_nodes":model.get_meta("support_preview_mesh_nodes")})
                model.free()
    check(records.size()==64,"64 exact factory configurations")
    for role: String in ["ew","logistics"]:
        check(Preview.build(role,0,0,Terrain.CELL)==null,"dead not allocated")
        check(Preview.build(role,8,5,Terrain.CELL)==null,"invalid faction not allocated")
    check(Preview.build("line",0,5,Terrain.CELL)==null,"unrelated role not allocated")

func verify_public_allocation() -> Dictionary:
    var cells: Dictionary={}
    for x in range(10):
        for y in range(3):
            cells[Vector2i(x,y)]={"kind":"plain","seen":true,"visible":true}
    cells[Vector2i(8,1)]={"kind":"plain","seen":true,"visible":false}
    cells[Vector2i(9,1)]={"kind":"unknown","seen":false,"visible":false}
    var units: Array=[]
    for i in range(6):
        units.append(unit("s%d"%i,"ew" if i%2==0 else "logistics",Vector2i(i,1),3,0 if i<4 else 1))
    units.append(unit("hidden","ew",Vector2i(8,1),7,1))
    units.append(unit("unseen","logistics",Vector2i(9,1),8,0))
    units.append(unit("dead","ew",Vector2i(7,1),0,1))
    var state: Dictionary={"units":units,"visual_factions":{"0":Style.FACTIONS[6]["key"],"1":Style.FACTIONS[7]["key"]}}
    var original: Dictionary=state.duplicate(true)
    var cells_before: Dictionary=cells.duplicate(true)
    var legacy:=Node3D.new()
    var legacy_counts: Dictionary=Terrain._make_units(legacy,state,cells,"s0",0)
    check(not legacy_counts.has("support_preview_models"),"default counters unchanged")
    for i in range(6):
        var model: Node3D=_actor(legacy,"s%d"%i)
        check(model!=null and not _is_preview(model) and model.get_child(0) is MeshInstance3D,"legacy fallback retained")
    legacy.free()
    var scene:=Node3D.new()
    var counts: Dictionary=Terrain._make_units(scene,state,cells,"s0",0,true,false,false,false,false,false,true)
    check(counts.get("support_preview_models")==4 and counts.get("support_preview_deferred")==2 and counts.get("support_preview_failed")==0,"bounded shared support budget")
    check(counts["visible"]==6 and counts["hidden_enemies"]==1,"public visibility counts")
    for i in range(6):
        var model: Node3D=_actor(scene,"s%d"%i)
        check(model!=null and _is_preview(model)==(i<4),"explicit allocation or deferred fallback")
        if _is_preview(model):
            var bounds: AABB=model.get_meta("support_preview_bounds")
            check(model.get_meta("support_preview_faction")==6,"selected real art faction")
            check(is_equal_approx(model.position.y+bounds.position.y,float(model.get_meta("support_preview_ground_y"))+Preview.GROUND_CLEARANCE),"flat conservative ground contact")
            check(bool(model.get_meta("selected"))==(i==0),"selection parity")
    for id: String in ["hidden","unseen","dead"]:
        check(_actor(scene,id)==null,"not allocated: "+id)
    check(state==original and cells==cells_before,"no mutation of state or public terrain")
    scene.free()
    return counts

func capture_real_map() -> bool:
    var terrain: Array=[]
    for y in range(8):
        var row: Array=[]
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    var state: Dictionary={"terrain":terrain,"units":[unit("g15","ew",Vector2i(4,4),7),unit("g16","logistics",Vector2i(5,4),8)],"sites":[],"faction":0}
    var original: Dictionary=state.duplicate(true)
    var scene: Node3D=Terrain.build(state,"g15",0,false,false,false,false,false,true)
    check(scene!=null,"full public terrain build")
    if scene==null:
        return false
    check(_is_preview(_actor(scene,"g15")) and _is_preview(_actor(scene,"g16")),"full map uses opt-in route")
    check(state==original,"full map read only")
    var viewport:=SubViewport.new()
    viewport.size=Vector2i(960,720)
    viewport.own_world_3d=true
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    viewport.add_child(scene)
    var world:=WorldEnvironment.new()
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#25333e")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color.WHITE
    environment.ambient_light_energy=0.8
    world.environment=environment
    viewport.add_child(world)
    var sun:=DirectionalLight3D.new()
    sun.rotation_degrees=Vector3(-45,-30,0)
    sun.light_energy=1.8
    viewport.add_child(sun)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=6.6
    viewport.add_child(camera)
    camera.current=true
    var center: Vector3=(Terrain.world_at(Vector2i(4,4))+Terrain.world_at(Vector2i(5,4)))*0.5
    camera.position=center+Vector3(-5,5,6)
    camera.look_at(center+Vector3(0,0.7,0))
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image: Image=viewport.get_texture().get_image()
    var ok: bool=image!=null and image.get_size()==Vector2i(960,720) and image.save_png(OUT.path_join("support-map.png"))==OK
    check(ok,"actual full map screenshot")
    viewport.free()
    return ok

func _run() -> void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output path")
    verify_factory()
    var counters: Dictionary=verify_public_allocation()
    var captured: bool=await capture_real_map()
    var file:=FileAccess.open(OUT.path_join("receipt.json"),FileAccess.WRITE)
    if file==null:
        quit(1)
        return
    file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"failures":failures,"records":records,"public_counters":counters,"captured":captured,"preview_only":true,"production_enabled":false,"limits":["Four full-finish models maximum, existing fallback beyond cap.","Conservative slope clearance, not wheel-ground alignment.","No live animation, gameplay changes, FPS, Android or art approval."]},"  ")+"\n")
    file.close()
    if failures>0:
        quit(1)
        return
    print("PASS SUPPORT TACTICAL PREVIEW: 64 factory configurations, bounded public allocation and real map")
    quit(0)
