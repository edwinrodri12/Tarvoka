extends Control

# Isolated Android QA package only. Production model and controls are
# unmodified. Programmatic button signals are not physical touch input.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Controls=preload("res://scripts/ui/M03StudioControlsV1.gd")
const SIZE:=Vector2i(900,650)
const OUT:="user://m03-render-qa/"
var failures:Array[String]=[]
var hashes:Dictionary={}
var workloads:Array[Dictionary]=[]

func _ready()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->bool:
    if not ok:
        failures.append(message)
        push_error("M03_ANDROID_QA_CHECK: "+message)
    return ok

func inventory(model:Node3D)->Dictionary:
    var count:int=0
    var allocated:int=0
    var visible_count:int=0
    var visible_triangles:int=0
    for item in model.find_children("*","MeshInstance3D",true,false):
        var m:=item as MeshInstance3D
        if not check(m.mesh!=null,"allocated mesh"):
            continue
        var triangles:int=int(m.mesh.get_faces().size()/3)
        count+=1
        allocated+=triangles
        if m.is_visible_in_tree():
            visible_count+=1
            visible_triangles+=triangles
    return {"allocated_meshes":count,"allocated_triangles":allocated,"visible_meshes":visible_count,"visible_triangles":visible_triangles}

func capture(view:SubViewport,label:String,empty:bool=false)->Image:
    await get_tree().process_frame
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    if not check(image!=null and not image.is_empty() and image.get_size()==SIZE,"actual Android framebuffer "+label):
        return Image.new()
    check(image.get_format() in [Image.FORMAT_RGB8,Image.FORMAT_RGBA8],"8-bit Android framebuffer")
    var bg:Color=image.get_pixel(0,0)
    var foreground:int=0
    for y in range(0,SIZE.y,5):
        for x in range(0,SIZE.x,5):
            var p:Color=image.get_pixel(x,y)
            check(p.a>0.99,"opaque framebuffer "+label)
            if absf(p.r-bg.r)+absf(p.g-bg.g)+absf(p.b-bg.b)>0.06:
                foreground+=1
    check(foreground==0 if empty else foreground>300,"visible actual geometry or empty sunk state "+label)
    var path:String=OUT+label+".png"
    check(image.save_png(path)==OK,"save actual Android PNG "+label)
    hashes[label+".png"]=FileAccess.get_sha256(path)
    return image

func exact(a:Image,b:Image)->bool:
    return not a.is_empty() and not b.is_empty() and a.get_size()==b.get_size() and a.get_format()==b.get_format() and a.get_data()==b.get_data()

func press(panel:Control,label:String)->void:
    var button:=panel.find_child(label,true,false) as Button
    if check(button!=null and button.custom_minimum_size.y>=44,"actual preview button "+label):
        button.pressed.emit()

func finish()->void:
    var report:Dictionary={"schema":1,"revision":"1.39","runtime_os":OS.get_name(),"android_feature":OS.has_feature("android"),"physical_phone":false,"input":"programmatic Godot button signals; no physical or adb touch claim","frame_size":[SIZE.x,SIZE.y],"engine":Engine.get_version_info(),"configured_mobile_renderer":ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"),"frames":hashes,"workloads":workloads,"failures":failures}
    var file:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    if check(file!=null,"receipt"):
        file.store_string(JSON.stringify(report,"  "))
        file.flush()
        check(file.get_error()==OK,"receipt write")
        file.close()
    print("M03_ANDROID_QA_REPORT "+JSON.stringify(report))
    print("M03_ANDROID_QA_PASS" if failures.is_empty() else "M03_ANDROID_QA_FAIL")
    get_tree().quit(0 if failures.is_empty() else 1)

func _run()->void:
    if not check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"private output directory"):
        get_tree().quit(1)
        return
    if not check(OS.get_name()=="Android" and OS.has_feature("android"),"actual Android engine required"):
        finish()
        return
    var layout:=HBoxContainer.new()
    add_child(layout)
    layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var container:=SubViewportContainer.new()
    container.custom_minimum_size=Vector2(SIZE)
    container.stretch=false
    layout.add_child(container)
    var view:=SubViewport.new()
    view.size=SIZE
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    container.add_child(view)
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
    camera.size=4.7
    view.add_child(camera)
    camera.current=true
    var focus:=Vector3(0,0.65,0)
    camera.position=focus+Vector3(4.3,3.1,-4.3)
    camera.look_at(focus)
    # All authored variants, actual Android allocation. No performance
    # timing threshold or physical-phone claim on software emulation.
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var variant:Node3D=Art.build(faction,lod)
            view.add_child(variant)
            check(variant.get_meta("m03_art_revision")=="1.39","exact art revision")
            check(int(variant.get_meta("m03_faction"))==faction and int(variant.get_meta("m03_lod"))==lod,"variant identity")
            var state:Dictionary=inventory(variant)
            check(state["allocated_triangles"]=={6:1332,8:1532,13:6496}[lod],"exact allocated triangle budget")
            state["faction"]=faction
            state["lod"]=lod
            workloads.append(state)
            variant.free()
    var model:Node3D=Art.build(0,13,true)
    view.add_child(model)
    var panel:=Controls.new()
    panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    layout.add_child(panel)
    panel.set_process(false)
    check(panel.attach_model(model),"attach actual compact inspection model")
    check(panel.faction_picker.item_count==9 and panel.lod_picker.item_count==3 and panel.damage_picker.item_count==5,"actual selector inventory")
    check(int(model.get_meta("m03_static_batch_replaced"))==76 and int(model.get_meta("m03_static_batch_created"))==12,"exact compact batch counts")
    var initial:Dictionary=inventory(model)
    check(initial["visible_meshes"]==233 and initial["visible_triangles"]==5900,"exact D0 compact budget")
    var healthy:Image=await capture(view,"healthy")
    press(panel,"NAVEGAR")
    panel._process(0.3)
    check((model.get_node("Estela") as Node3D).visible,"navigation wake")
    var moving:Image=await capture(view,"navigate")
    check(not exact(healthy,moving),"actual navigation raster")
    press(panel,"DETENER")
    var stopped:Image=await capture(view,"stopped")
    check(exact(healthy,stopped),"exact navigation restore")
    press(panel,"ATACAR")
    panel._process(0.25)
    check((model.get_node("Buque/TorreProa/DestelloProa") as Node3D).visible,"actual attack flash")
    var attack:Image=await capture(view,"attack")
    check(not exact(healthy,attack),"attack raster")
    press(panel,"DETENER")
    var ar:Image=await capture(view,"attack-restored")
    check(exact(healthy,ar),"attack restore")
    press(panel,"IMPACTO")
    panel._process(0.20)
    check((model.get_node("Buque/Impacto") as Node3D).visible,"actual bullet effect")
    var bullet:Image=await capture(view,"bullet")
    check(not exact(healthy,bullet),"bullet raster")
    press(panel,"DETENER")
    var br:Image=await capture(view,"bullet-restored")
    check(exact(healthy,br),"bullet restore")
    press(panel,"EXPLOSIÓN")
    panel._process(0.25)
    check((model.get_node("Buque/Impacto/Onda") as Node3D).visible,"actual explosive wave")
    var blast:Image=await capture(view,"explosive")
    check(not exact(healthy,blast) and not exact(bullet,blast),"explosive raster distinct")
    press(panel,"DETENER")
    var er:Image=await capture(view,"explosive-restored")
    check(exact(healthy,er),"explosive restore")
    panel.damage_picker.select(3)
    panel.damage_picker.item_selected.emit(3)
    panel._process(0.25)
    var critical:Dictionary=inventory(model)
    check(critical["visible_meshes"]==258 and critical["visible_triangles"]==6266,"exact D3 compact budget")
    await capture(view,"critical")
    press(panel,"HUNDIMIENTO")
    panel._process(12.0)
    check(int(model.get_meta("m03_damage"))==4 and (model.get_node("Buque") as Node3D).visible,"partial sink visible")
    await capture(view,"sinking")
    panel._process(12.0)
    check(not (model.get_node("Buque") as Node3D).visible,"complete sink hidden")
    await capture(view,"sunk",true)
    press(panel,"REPARAR")
    var restored:Image=await capture(view,"repaired")
    check(exact(healthy,restored),"exact full repair")
    for lod in [6,8]:
        var next:Node3D=Art.build(0,lod)
        view.add_child(next)
        check(panel.attach_model(next),"attach tactical LOD")
        model.free()
        model=next
        await capture(view,"tactical%d"%lod)
    check(hashes.size()==15 and workloads.size()==27,"complete evidence inventory")
    panel.detach_model()
    finish()
