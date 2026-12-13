extends SceneTree
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Pool=preload("res://scripts/ui/M03TacticalMaterialPool.gd")
const OUT:="res://build/qa/m03-tactical-palette-isolation/"
const SIZE:=Vector2i(1200,800)
var failures:int=0
var models:Array[Node3D]=[]
var hashes:Dictionary={}
var observations:Array[Dictionary]=[]

func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 tactical materials: "+label)

func materials()->Dictionary:
    var all:Dictionary={}
    var physical:Dictionary={}
    var fx:Dictionary={}
    for m in models:
        for child in m.find_children("*","MeshInstance3D",true,false):
            var part:=child as MeshInstance3D
            if part.material_override==null:
                continue
            var id:int=part.material_override.get_instance_id()
            all[id]=true
            if Pool.physical_path(str(m.get_path_to(part))):
                physical[id]=true
            else:
                fx[id]=true
    return {"all":all.size(),"physical":physical.size(),"fx":fx.size(),"fx_ids":fx.keys()}

func fx_state()->Dictionary:
    var rows:Dictionary={}
    for i in range(models.size()):
        var m:Node3D=models[i]
        for child in m.find_children("*","MeshInstance3D",true,false):
            var part:=child as MeshInstance3D
            var path:String=str(m.get_path_to(part))
            if Pool.physical_path(path) or part.material_override==null:
                continue
            rows[str(i)+":"+path]=part.material_override.get_instance_id()
    return rows

func capture(view:SubViewport,label:String)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    if image==null or image.is_empty() or image.get_size()!=SIZE:
        check(false,"actual fleet raster "+label)
        return Image.new()
    image.convert(Image.FORMAT_RGB8)
    check(image.save_png(OUT+label+".png")==OK,"save actual fleet raster")
    hashes[label+".png"]=FileAccess.get_sha256(OUT+label+".png")
    return image

func same(a:Image,b:Image)->bool:
    return not a.is_empty() and not b.is_empty() and a.get_size()==b.get_size() and a.get_data()==b.get_data()

func pose_all(phase:int)->void:
    for i in range(models.size()):
        var m:Node3D=models[i]
        check(Art.set_damage(m,i%4),"actual mixed damage")
        if phase==1:
            check(Art.pose(m,"move" if i%2==0 else "attack",0.23),"actual action pose")
            if i%3==0:
                check(Art.pose_impact(m,"explosive",0.32),"actual impact pose")
        elif phase==2:
            check(Art.set_damage(m,4,0.45) if i%5==0 else Art.set_damage(m,i%4),"actual mixed sinking")

func signature_regression()->void:
    var a:=StandardMaterial3D.new()
    var b:=StandardMaterial3D.new()
    check(Pool.signature(a)==Pool.signature(b),"identical full stored material state")
    b.roughness=0.17
    check(Pool.signature(a)!=Pool.signature(b),"roughness cannot alias")
    b.roughness=a.roughness
    b.albedo_color=Color.RED
    check(Pool.signature(a)!=Pool.signature(b),"faction color cannot alias")
    b.albedo_color=a.albedo_color
    b.uv1_triplanar=true
    check(Pool.signature(a)!=Pool.signature(b),"UV projection cannot alias")
    b.resource_local_to_scene=true
    check(Pool.signature(b).is_empty(),"local resource not shared")
    b.resource_local_to_scene=false
    b.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    check(Pool.signature(b).is_empty(),"transparent resource not shared")
    var inspect_model:Node3D=Art.build(0,13)
    var forbidden:Dictionary={}
    check(Pool.share(inspect_model,forbidden)["eligible"]==0 and forbidden.is_empty(),"inspection never pooled")
    inspect_model.free()

func _run()->void:
    signature_regression()
    var path:String=ProjectSettings.globalize_path(OUT)
    check(DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)==OK,"output directory")
    var view:=SubViewport.new()
    view.size=SIZE
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263a48")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.75
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=23
    view.add_child(camera)
    camera.position=Vector3(24,30,26)
    camera.look_at(Vector3(8,0,8))
    camera.current=true
    for i in range(36):
        var m:Node3D=Art.build(i%9-1,8 if i<8 else 6)
        m.position=Vector3((i%6)*3.0,0,int(i/6)*3.5)
        m.scale=Vector3.ONE*0.60
        view.add_child(m)
        models.append(m)
    var before:Dictionary=materials()
    var fx_before:Dictionary=fx_state()
    var original:Dictionary={}
    var categories:Dictionary={}
    # Choose one actual representative path per material from a LOD6
    # model. The same authored path locates the equivalent material in
    # each other model. No hardcoded color or guessed material role.
    var seed:Node3D=models[8]
    var seed_ids:Dictionary={}
    for child in seed.find_children("*","MeshInstance3D",true,false):
        var part:=child as MeshInstance3D
        var p:String=str(seed.get_path_to(part))
        if Pool.physical_path(p) and part.material_override!=null:
            var id:int=part.material_override.get_instance_id()
            if not seed_ids.has(id):
                seed_ids[id]=true
                categories[p]=true
    for m in models:
        for child in m.find_children("*","MeshInstance3D",true,false):
            var part:=child as MeshInstance3D
            if Pool.physical_path(str(m.get_path_to(part))) and part.material_override!=null:
                original[part]=part.material_override
    check(categories.size()==8,"actual eight physical material categories")
    var baseline:Array[Image]=[]
    for phase in range(3):
        pose_all(phase)
        baseline.append(await capture(view,"baseline-%d"%phase))
    # Repeating the exact unpooled pose must itself be stable. Otherwise
    # a change cannot be attributed to material sharing.
    for phase in range(3):
        pose_all(phase)
        check(same(baseline[phase],await capture(view,"unpooled-repeat-%d"%phase)),"unpooled deterministic control phase %d"%phase)
    var safe:Array[String]=[]
    var category_rows:Array[Dictionary]=[]
    var index:int=0
    for category in categories:
        for part in original:
            (part as MeshInstance3D).material_override=original[part]
        var pool:Dictionary={}
        var selected_paths:Array[String]=[str(category)]
        var reused:int=0
        for m in models:
            reused+=int(Pool.share(m,pool,selected_paths)["reused"])
        var current:Dictionary=materials()
        var equal_all:bool=true
        var phase_equal:Array[bool]=[]
        for phase in range(3):
            pose_all(phase)
            var equal:bool=same(baseline[phase],await capture(view,"category-%02d-phase-%d"%[index,phase]))
            phase_equal.append(equal)
            equal_all=equal_all and equal
        if equal_all and reused>0 and current["physical"]<before["physical"]:
            safe.append(str(category))
        check(fx_state()==fx_before,"individual category preserves FX resources")
        category_rows.append({"index":index,"path":category,"reused":reused,"physical":current["physical"],"exact_phases":phase_equal,"safe":equal_all and reused>0 and current["physical"]<before["physical"]})
        index+=1
    for part in original:
        (part as MeshInstance3D).material_override=original[part]
    var combined:Dictionary={}
    var combined_reuse:int=0
    var start_us:int=Time.get_ticks_usec()
    # An empty allowlist means unrestricted sharing in the helper;
    # explicitly skip the call if no isolated material passed.
    if not safe.is_empty():
        for m in models:
            combined_reuse+=int(Pool.share(m,combined,safe)["reused"])
    var elapsed:int=Time.get_ticks_usec()-start_us
    var after:Dictionary=materials()
    var combined_equal:Array[bool]=[]
    for phase in range(3):
        pose_all(phase)
        combined_equal.append(same(baseline[phase],await capture(view,"combined-%d"%phase)))
    var all_equal:bool=not combined_equal.has(false)
    check(fx_state()==fx_before,"combined candidate preserves FX resources")
    var result:Dictionary={"scope":"palette isolation diagnosis; no production or hardware performance approval","revision":models[0].get_meta("m03_art_revision"),"models":36,
        "categories":category_rows,"safe_individual_paths":safe,"combined_exact_phases":combined_equal,"combined_reuse":combined_reuse,"combined_sharing_us":elapsed,
        "before":{"all":before["all"],"physical":before["physical"],"fx":before["fx"]},"after":{"all":after["all"],"physical":after["physical"],"fx":after["fx"]},
        "candidate_pass":all_equal and combined_reuse>0 and after["physical"]<before["physical"],"frames":hashes}
    var f:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(f!=null,"report")
    if f!=null:
        f.store_string(JSON.stringify(result,"  "))
        f.close()
    print("M03_PALETTE_ISOLATION ",JSON.stringify(result))
    if failures==0:
        print("PASS M03 palette isolation diagnosis: deterministic controls, eight categories and combined candidate measured")
    quit(0 if failures==0 else 1)
