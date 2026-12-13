extends SceneTree
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const OUT:="res://build/qa/m03-fast-palette/"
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
            if physical_path(str(m.get_path_to(part))):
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
            if physical_path(path) or part.material_override==null:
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

func physical_path(path:String)->bool:
    return path.begins_with("Buque/") and not path.begins_with("Buque/Dano/") and not path.begins_with("Buque/Impacto/") and not path.begins_with("Buque/TorreProa/DestelloProa/")

func make_fleet(pooled:bool,parent:Node3D=null)->Dictionary:
    var pool:Dictionary={}
    var out:Array[Node3D]=[]
    var start:int=Time.get_ticks_usec()
    for i in range(36):
        var m:Node3D=Art.build(i%9-1,8 if i<8 else 6,false,pool if pooled else null)
        m.position=Vector3((i%6)*3.0,0,int(i/6)*3.5)
        m.scale=Vector3.ONE*0.60
        out.append(m)
    var elapsed:int=Time.get_ticks_usec()-start
    if parent!=null:
        for m in out:parent.add_child(m)
    return {"nodes":out,"pool":pool,"us":elapsed}

func free_fleet(nodes:Array)->void:
    for m in nodes:m.free()

func median(values:Array[int])->float:
    var ordered:Array[int]=values.duplicate()
    ordered.sort()
    return (float(ordered[ordered.size()/2-1])+float(ordered[ordered.size()/2]))*0.5

func material_state(mat:Material)->Dictionary:
    var data:Dictionary={}
    for p in mat.get_property_list():
        if int(p["usage"])&PROPERTY_USAGE_STORAGE and str(p["name"]) not in ["resource_name","resource_path","resource_scene_unique_id","script"]:
            data[p["name"]]=mat.get(p["name"])
    return data

func compare_models(a:Array,b:Array)->void:
    for i in range(a.size()):
        var left:Node3D=a[i]
        var right:Node3D=b[i]
        for child in left.find_children("*","MeshInstance3D",true,false):
            var x:=child as MeshInstance3D
            var y:=right.get_node(left.get_path_to(x)) as MeshInstance3D
            check(y!=null and x.mesh==y.mesh and x.transform==y.transform,"factory exact mesh and transform")
            if x.material_override!=null and y.material_override!=null:
                check(material_state(x.material_override)==material_state(y.material_override),"all stored material properties identical")

func scope_guard()->void:
    var pool:Dictionary={}
    var a:Node3D=Art.build(0,8,false,pool)
    var b:Node3D=Art.build(0,6,false,pool)
    var c:Node3D=Art.build(1,8,false,pool)
    var isolated:Node3D=Art.build(0,8,false,{})
    var inspection:Node3D=Art.build(0,13,false,pool)
    check(a.get_node("Buque/Casco").material_override==b.get_node("Buque/Casco").material_override,"cross LOD hull")
    check(a.get_node("Buque/Superestructura").material_override==c.get_node("Buque/Superestructura").material_override,"neutral steel reuse")
    check(a.get_node("Buque/PanelFaccion_-1").material_override!=c.get_node("Buque/PanelFaccion_-1").material_override,"faction isolation")
    check(a.get_node("Buque/Casco").material_override!=isolated.get_node("Buque/Casco").material_override,"independent scene pool")
    check(a.get_node("Buque/Casco").material_override!=inspection.get_node("Buque/Casco").get_surface_override_material(0),"inspection isolated")
    check(a.get_node("Buque/Dano/Fuego/Llama_0").material_override!=b.get_node("Buque/Dano/Fuego/Llama_0").material_override,"FX never shared")
    for n in [a,b,c,isolated,inspection]:n.free()

func _run()->void:
    scope_guard()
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
    var before_times:Array[int]=[]
    var after_times:Array[int]=[]
    # Alternate order, warm immutable geometry first, no frame/draw cost.
    for round in range(12):
        for mode in ([false,true] if round%2==0 else [true,false]):
            var row:Dictionary=make_fleet(mode)
            if mode:after_times.append(row["us"])
            else:before_times.append(row["us"])
            free_fleet(row["nodes"])
    var original:Dictionary=make_fleet(false,view)
    models.assign(original["nodes"])
    var before:Dictionary=materials()
    var baseline:Array[Image]=[]
    for angle in range(2):
        camera.position=Vector3(24,30,26) if angle==0 else Vector3(-16,28,26)
        camera.look_at(Vector3(8,0,8))
        for phase in range(3):
            pose_all(phase)
            baseline.append(await capture(view,"baseline-%d-%d"%[angle,phase]))
    var pooled:Dictionary=make_fleet(true)
    # Return baseline models to D0 before comparing untouched authored state.
    for m in models:Art.set_damage(m,0)
    compare_models(models,pooled["nodes"])
    free_fleet(models)
    models.clear()
    # Repeat independent ordinary factory build before testing fast palette.
    var repeat:Dictionary=make_fleet(false,view)
    models.assign(repeat["nodes"])
    var repeated_exact:Array[bool]=[]
    for angle in range(2):
        camera.position=Vector3(24,30,26) if angle==0 else Vector3(-16,28,26)
        camera.look_at(Vector3(8,0,8))
        for phase in range(3):
            pose_all(phase)
            repeated_exact.append(same(baseline[angle*3+phase],await capture(view,"repeat-%d-%d"%[angle,phase])))
    free_fleet(models)
    models.clear()
    models.assign(pooled["nodes"])
    for m in models:view.add_child(m)
    var after:Dictionary=materials()
    var fx_before:Dictionary=fx_state()
    var pooled_exact:Array[bool]=[]
    for angle in range(2):
        camera.position=Vector3(24,30,26) if angle==0 else Vector3(-16,28,26)
        camera.look_at(Vector3(8,0,8))
        for phase in range(3):
            pose_all(phase)
            pooled_exact.append(same(baseline[angle*3+phase],await capture(view,"pooled-%d-%d"%[angle,phase])))
    var final_counts:Dictionary=materials()
    pooled["pool"].clear()
    check(materials()==final_counts and fx_state()==fx_before,"local pool release and FX isolation")
    check(after["physical"]<before["physical"] and after["fx"]==before["fx"],"actual resources reduced, FX counts unchanged")
    var result:Dictionary={"scope":"opt-in experimental factory palette; software renderer, not Android hardware","revision":"1.39","models":36,
        "ordinary_us":before_times,"palette_us":after_times,"ordinary_median_us":median(before_times),"palette_median_us":median(after_times),
        "ordinary":{"all":before["all"],"physical":before["physical"],"fx":before["fx"]},"palette":{"all":after["all"],"physical":after["physical"],"fx":after["fx"]},
        "unpooled_repeat_exact":repeated_exact,"palette_exact":pooled_exact,
        "candidate_pass":not repeated_exact.has(false) and not pooled_exact.has(false),"frames":hashes}
    var f:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(f!=null,"report")
    if f!=null:
        f.store_string(JSON.stringify(result,"  "))
        f.close()
    print("M03_FAST_PALETTE ",JSON.stringify(result))
    if failures==0:
        print("PASS M03 fast palette measurement: 36 models, 12 build pairs, 18 captures; candidate pass recorded separately")
    quit(0 if failures==0 else 1)
