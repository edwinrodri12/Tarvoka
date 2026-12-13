extends SceneTree
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Pool=preload("res://scripts/ui/M03TacticalMaterialPool.gd")
const OUT:="res://build/qa/m03-tactical-material-pool/"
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
    var baseline:Array[Image]=[]
    for phase in range(3):
        pose_all(phase)
        baseline.append(await capture(view,"phase-%d-before"%phase))
        observations.append({"phase":phase,"before_draw_calls":view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)})
    pose_all(0)
    var pool:Dictionary={}
    var reused:int=0
    var eligible:int=0
    var start:int=Time.get_ticks_usec()
    for m in models:
        var report:Dictionary=Pool.share(m,pool)
        reused+=int(report["reused"])
        eligible+=int(report["eligible"])
    var sharing_us:int=Time.get_ticks_usec()-start
    var after:Dictionary=materials()
    check(after["physical"]<before["physical"] and after["all"]<before["all"] and reused>0,"actual resource reduction")
    check(fx_state()==fx_before and after["fx"]==before["fx"],"all effect resource identities preserved")
    for phase in range(3):
        pose_all(phase)
        var now:Image=await capture(view,"phase-%d-pooled"%phase)
        var equal:bool=same(baseline[phase],now)
        check(equal,"exact fleet raster after pooling phase %d"%phase)
        observations[phase]["exact_rgb"]=equal
        observations[phase]["after_draw_calls"]=view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
    var previous:Dictionary=materials()
    pool.clear()
    check(materials()==previous,"pool release cannot invalidate live model resources")
    check(fx_state()==fx_before,"animation leaves FX identity intact")
    var result:Dictionary={"scope":"36 actual tactical corvettes; CPU software renderer, not Android hardware performance","revision":models[0].get_meta("m03_art_revision"),"models":36,"lod8":8,"lod6":28,
        "before":{"all":before["all"],"physical":before["physical"],"fx":before["fx"]},"after":{"all":after["all"],"physical":after["physical"],"fx":after["fx"]},
        "eligible_instances":eligible,"reused_instances":reused,"pool_entries":int(after["physical"]),"sharing_us":sharing_us,"phases":observations,"frames":hashes}
    var f:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(f!=null,"report")
    if f!=null:
        f.store_string(JSON.stringify(result,"  "))
        f.close()
    print("M03_TACTICAL_MATERIAL_POOL ",JSON.stringify(result))
    if failures==0:
        print("PASS M03 tactical material pooling: 36 models, 3 exact raster pairs, FX isolation and resource reduction")
    quit(0 if failures==0 else 1)
