extends SceneTree

# Diagnostic only: actual factory allocations, not an integration or new LOD.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const G15=preload("res://scripts/ui/G15ElectronicWarfareV1.gd")
const G15Finish=preload("res://scripts/ui/G15Detail360V11.gd")
const G16=preload("res://scripts/ui/G16ArmoredLogisticsV1.gd")
const G16Finish=preload("res://scripts/ui/G16DeployableSupplyHardwareV6.gd")
const OUT="res://build/qa/support-tactical-preflight"
const TILE: float=2.4
var failures: int=0
var records: Array[Dictionary]=[]
var captures: Array[String]=[]
var viewport: SubViewport
var camera: Camera3D

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("Support preflight: "+label)

func vector(v: Vector3) -> Array:
    return [v.x,v.y,v.z]

func mesh_nodes(node: Node,result: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        result.append(node as MeshInstance3D)
    for child in node.get_children():
        mesh_nodes(child,result)

func measure(model: Node3D) -> Dictionary:
    var meshes: Array[MeshInstance3D]=[]
    mesh_nodes(model,meshes)
    var all_tri: int=0
    var visible_tri: int=0
    var visible_count: int=0
    var visible_surfaces: int=0
    var transparent_surfaces: int=0
    var no_triangle: int=0
    var materials: Dictionary={}
    var resources: Dictionary={}
    var min_corner:=Vector3(INF,INF,INF)
    var max_corner:=Vector3(-INF,-INF,-INF)
    for mesh_node in meshes:
        var mesh: Mesh=mesh_node.mesh
        if mesh==null:
            continue
        var count: int=int(mesh.get_faces().size()/3)
        all_tri+=count
        resources[mesh.get_instance_id()]=true
        if not mesh_node.is_visible_in_tree():
            continue
        visible_tri+=count
        visible_count+=1
        if count==0:
            no_triangle+=1
        for surface in range(mesh.get_surface_count()):
            visible_surfaces+=1
            var material: Material=mesh_node.get_active_material(surface)
            if material!=null:
                materials[material.get_instance_id()]=true
                if material is BaseMaterial3D and material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
                    transparent_surfaces+=1
        var local: AABB=mesh.get_aabb()
        for index in range(8):
            var point: Vector3=mesh_node.global_transform*local.get_endpoint(index)
            min_corner=min_corner.min(point)
            max_corner=max_corner.max(point)
    var extent: Vector3=max_corner-min_corner if visible_count>0 else Vector3.ZERO
    var footprint: float=maxf(extent.x,extent.z)
    return {"allocated_mesh_nodes":meshes.size(),"visible_mesh_nodes":visible_count,"allocated_triangles":all_tri,"visible_triangles":visible_tri,"visible_surfaces":visible_surfaces,"transparent_surfaces":transparent_surfaces,"visible_nontriangle_meshes":no_triangle,"unique_mesh_resources":resources.size(),"visible_material_resources":materials.size(),"conservative_world_min":vector(min_corner) if visible_count>0 else [],"conservative_world_max":vector(max_corner) if visible_count>0 else [],"conservative_world_extent":vector(extent),"fit_factor_90pct_tile":minf(1.0,0.90*TILE/footprint) if footprint>0 else 0.0}

func snapshot(model: Node3D) -> Dictionary:
    var meshes: Array[MeshInstance3D]=[]
    mesh_nodes(model,meshes)
    var result: Dictionary={}
    for node in meshes:
        result[str(model.get_path_to(node))]=[node.global_transform,node.is_visible_in_tree()]
    return result

func capture(model: Node3D,label: String,m: Dictionary) -> void:
    var bounds_min: Array=m["conservative_world_min"]
    var bounds_max: Array=m["conservative_world_max"]
    if bounds_min.size()!=3 or bounds_max.size()!=3:
        check(false,"camera bounds "+label)
        return
    var low:=Vector3(bounds_min[0],bounds_min[1],bounds_min[2])
    var high:=Vector3(bounds_max[0],bounds_max[1],bounds_max[2])
    var center: Vector3=(low+high)*0.5
    var extent: Vector3=high-low
    camera.size=maxf(3.0,extent.length()*1.12)
    camera.position=center+Vector3(-6.0,4.1,-7.0)
    camera.look_at(center)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image: Image=viewport.get_texture().get_image()
    check(image!=null and image.get_size()==Vector2i(960,720),"actual render "+label)
    if image!=null and not image.is_empty():
        var filename: String=label+".png"
        check(image.save_png(OUT.path_join(filename))==OK,"save "+label)
        captures.append(filename)

func inspect(code: String,logical: String,art: String,faction: int,lod: int,finish: bool,representative: bool) -> void:
    var start: int=Time.get_ticks_usec()
    var model: Node3D=Models.build(art,faction,finish,lod)
    var construction_us: int=Time.get_ticks_usec()-start
    check(model!=null,"factory "+code+" faction "+str(faction)+" LOD "+str(lod))
    if model==null:
        return
    viewport.add_child(model)
    if code=="G15":
        check(G15.has_model(model) and bool(model.get_meta(G15Finish.FLAG,false)),"original G15 V11 model")
    elif code=="G16":
        check(G16.has_model(model),"original G16 model")
        check(G16Finish.has_model(model)==(finish and lod>=8),"expected G16 V6 detail")
    var idle: Dictionary=measure(model)
    check(idle["visible_mesh_nodes"]>0 and idle["visible_triangles"]>0 and idle["fit_factor_90pct_tile"]>0,"nonempty actual geometry")
    var receipt: Dictionary={"code":code,"logical_role":logical,"art_role":art,"faction":faction,"lod":lod,"finish":finish,"construction_us":construction_us,"idle":idle}
    if representative:
        var label: String="%s-lod%d"%[code.to_lower(),lod]
        await capture(model,label,idle)
        if code in ["G15","G16"]:
            var initial: Dictionary=snapshot(model)
            var moved: bool=Models.pose_model(art,model,"move",0.55,Vector2i(0,-1))
            check(moved,"authored move pose "+label)
            receipt["move"]=measure(model)
            Models.restore_model_pose(art,model)
            receipt["move_restores_transforms"]=snapshot(model)==initial
            var action: String="jam" if code=="G15" else "resupply"
            var posed: bool=Models.pose_model(art,model,action,0.75,Vector2i(0,-1))
            check(posed,"authored support pose "+label)
            receipt["action"]=measure(model)
            receipt["action_name"]=action
            await capture(model,label+"-"+action,receipt["action"])
            Models.restore_model_pose(art,model)
            receipt["support_restores_transforms"]=snapshot(model)==initial
            # Restoration mismatch is diagnostic evidence, not proof of a
            # commercial regression or a reason to mutate an approved rig.
    records.append(receipt)
    model.free()
    await process_frame

func _run() -> void:
    check(Arsenal.code("ew")=="G15" and Arsenal.code("logistics")=="G16","existing tactical identities")
    check(not Models.supports("ew") and not Models.supports("logistics"),"literal factory gap at audited baseline")
    check(Models.build("ew",0,true,8)==null and Models.build("logistics",0,true,8)==null,"no direct model returned")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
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
    for pair in [["G15","ew","ew_mobile"],["G16","logistics","logistics_mobile"]]:
        for lod in [6,8,13]:
            for faction in range(-1,8):
                await inspect(pair[0],pair[1],pair[2],faction,lod,true,faction==0)
    # Existing Android tactical factories provide context, not hard budgets.
    await inspect("G13","mobile_aa","mobile_aa",0,6,true,true)
    await inspect("G13","mobile_aa","mobile_aa",0,8,true,true)
    await inspect("G07","apc","apc",0,8,false,true)
    check(records.size()==57 and captures.size()==15,"complete measured matrix")
    var report: Dictionary={"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"diagnosis_only":true,"tile_size":TILE,"failures":failures,"records":records,"captures":captures,"limits":["Mesh faces and surface slots, not GPU frame time or measured draw calls.","Bounds are transformed mesh AABB corners, conservative.","No tactical integration, unit balance or approved art changes."]}
    var f:=FileAccess.open(OUT.path_join("receipt.json"),FileAccess.WRITE)
    if f==null:
        quit(1)
        return
    f.store_string(JSON.stringify(report,"  ")+"\n")
    f.close()
    viewport.free()
    if failures>0:
        quit(1)
        return
    print("PASS SUPPORT TACTICAL PREFLIGHT: 54 support variants, 3 baseline models, 15 actual captures, no runtime changes")
    quit(0)
