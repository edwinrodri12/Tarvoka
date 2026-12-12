extends Control

# Isolated Android QA package only. Production model and controls are
# unmodified. ADB delivers actual emulator touch input; no signal emission.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Controls=preload("res://scripts/ui/M03StudioControlsV1.gd")
const SIZE:=Vector2i(900,650)
const OUT:="user://m03-touch-qa/"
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
    return save_current(view,label,empty)

func save_current(view:SubViewport,label:String,empty:bool=false)->Image:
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

var events:Array[Dictionary]=[]
var pressed_labels:Array[String]=[]
var tap_receipts:Array[Dictionary]=[]
const STEPS:Array[String]=["NAVEGAR","DETENER","ATACAR","DETENER","IMPACTO","DETENER","EXPLOSIÓN","DETENER","HUNDIMIENTO","REPARAR","REINICIAR"]

func _input(event:InputEvent)->void:
    if event is InputEventScreenTouch:
        var touch:=event as InputEventScreenTouch
        events.append({"pressed":touch.pressed,"index":touch.index,"x":touch.position.x,"y":touch.position.y})

func write_receipt(path:String,data:Dictionary)->bool:
    # Publish complete JSON atomically; the adb driver polls only final names.
    var file:=FileAccess.open(path+".tmp",FileAccess.WRITE)
    if file==null:
        return false
    file.store_string(JSON.stringify(data))
    file.flush()
    var error:Error=file.get_error()
    file.close()
    if error!=OK:
        return false
    return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))==OK

func finish()->void:
    var report:Dictionary={"schema":1,"revision":"1.39","runtime_os":OS.get_name(),"android_feature":OS.has_feature("android"),"physical_phone":false,"input":"ADB emulator taps through Android and Godot input; natural Godot process clock; no manual phase stepping","frame_size":[SIZE.x,SIZE.y],"frames":hashes,"workloads":workloads,"touches":tap_receipts,"clock":clock_rows,"pressed_labels":pressed_labels,"failures":failures}
    check(write_receipt(OUT+"receipt.json",report),"receipt write")
    print("M03_ANDROID_NATURAL_PASS" if failures.is_empty() else "M03_ANDROID_NATURAL_FAIL")
    get_tree().quit(0 if failures.is_empty() else 1)

func wait_tap(panel:Control,label:String,index:int)->bool:
    var button:=panel.find_child(label,true,false) as Button
    if not check(button!=null and button.is_visible_in_tree() and not button.disabled,"visible actual button "+label):
        return false
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var rect:Rect2=button.get_global_rect()
    # Canvas-items + expand uses logical coordinates in the root viewport.
    # ADB addresses the physical Android display, not that logical canvas.
    var viewport_rect:Rect2=get_viewport().get_visible_rect()
    var window_size:Vector2i=DisplayServer.window_get_size()
    var screen_size:Vector2i=DisplayServer.screen_get_size()
    if not check(viewport_rect.has_area() and viewport_rect.has_point(rect.get_center()),"logical button center within root viewport"):
        return false
    var factor:Vector2=Vector2(window_size)/viewport_rect.size
    var screen:Vector2=(rect.get_center()-viewport_rect.position)*factor
    print("M03_ANDROID_TOUCH_REQUEST "+str(index)+" "+label+" screen="+str(screen)+" window="+str(window_size)+" display="+str(screen_size)+" viewport="+str(viewport_rect)+" scale="+str(factor))
    if not check(rect.has_area() and button.size.y>=44.0 and window_size==screen_size and factor.is_finite() and factor.x>0.0 and absf(factor.x-factor.y)<0.01 and Rect2(Vector2.ZERO,Vector2(screen_size)).has_point(screen),"actual fullscreen uniform stretch mapping"):
        return false
    var offset:int=events.size()
    var serial:int=pressed_labels.size()
    var request:Dictionary={"index":index,"label":label,"x":roundi(screen.x),"y":roundi(screen.y),"screen":[screen_size.x,screen_size.y],"bounds":[rect.position.x,rect.position.y,rect.size.x,rect.size.y],"viewport":[viewport_rect.position.x,viewport_rect.position.y,viewport_rect.size.x,viewport_rect.size.y],"scale":[factor.x,factor.y]}
    if not check(write_receipt(OUT+"step_%02d.json"%index,request),"publish step coordinates"):
        return false
    var deadline:int=Time.get_ticks_msec()+150000
    while Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
        if pressed_labels.size()>serial and events.size()>=offset+2:
            break
    await get_tree().process_frame
    var observed:Array=events.slice(offset)
    print("M03_ANDROID_TOUCH_OBSERVED "+str(index)+" "+JSON.stringify(observed)+" labels="+JSON.stringify(pressed_labels.slice(serial)))
    if not check(pressed_labels.size()==serial+1 and pressed_labels[serial]==label,"exact native button signal "+label):
        return false
    if not check(observed.size()==2,"one real touch down and up "+label):
        return false
    var down:Dictionary=observed[0]
    var up:Dictionary=observed[1]
    if not check(down["pressed"]==true and up["pressed"]==false and down["index"]==up["index"] and rect.has_point(Vector2(down["x"],down["y"])) and rect.has_point(Vector2(up["x"],up["y"])),"touch events inside actual button "+label):
        return false
    for e in observed:
        var physical:Vector2=(Vector2(e["x"],e["y"])-viewport_rect.position)*factor
        if not check(absf(physical.x-float(request["x"]))<=2.0 and absf(physical.y-float(request["y"]))<=2.0,"native event maps back to actual ADB coordinate"):
            return false
    request["events"]=observed
    tap_receipts.append(request)
    return true

# Observe the actual frame after Godot naturally processes the preview.
# Do not call panel._process or write animation phases, including for fast effects.
var watch_step:int=-1
var watch_view:SubViewport
var watch_panel:Controls
var watch_model:Node3D
var drawn:Dictionary={}
var clock_rows:Array[Dictionary]=[]

func record_draw(label:String,phase:float,empty:bool=false)->void:
    if drawn.has(label):
        return
    var row:Dictionary={"label":label,"step":watch_step,"frame":Engine.get_process_frames(),"tick_ms":Time.get_ticks_msec(),"phase":phase,"action":str(watch_panel.get("_action")),"impact":str(watch_panel.get("_impact")),"playing":bool(watch_panel.get("_playing"))}
    var image:Image=save_current(watch_view,label,empty)
    if not image.is_empty():
        drawn[label]=image
        clock_rows.append(row)

func observe_draw()->void:
    if watch_step<0 or pressed_labels.size()<=watch_step or not is_instance_valid(watch_model):
        return
    var phase:float=float(watch_panel.get("_phase"))
    var impact_phase:float=float(watch_panel.get("_impact_phase"))
    var action:String=str(watch_panel.get("_action"))
    var impact:String=str(watch_panel.get("_impact"))
    match watch_step:
        0:
            if action=="move" and phase>0.02 and (watch_model.get_node("Estela") as Node3D).is_visible_in_tree():
                record_draw("navigate",phase)
        2:
            if action=="attack" and phase>0.12 and phase<0.42 and (watch_model.get_node("Buque/TorreProa/DestelloProa") as Node3D).is_visible_in_tree():
                record_draw("attack",phase)
            if drawn.has("attack") and action=="idle" and not bool(watch_panel.get("_playing")):
                record_draw("attack-auto",phase)
        4:
            if impact=="bullet" and impact_phase>=0.08 and impact_phase<0.35 and (watch_model.get_node("Buque/Impacto") as Node3D).is_visible_in_tree():
                record_draw("bullet",impact_phase)
            if drawn.has("bullet") and impact.is_empty():
                record_draw("bullet-auto",impact_phase)
        6:
            if impact=="explosive" and impact_phase>0.05 and impact_phase<1.0 and (watch_model.get_node("Buque/Impacto/Onda") as Node3D).is_visible_in_tree():
                record_draw("explosive",impact_phase)
            if drawn.has("explosive") and impact.is_empty():
                record_draw("explosive-auto",impact_phase)
        8:
            if action=="sink" and phase>=0.15 and phase<1.0 and (watch_model.get_node("Buque") as Node3D).is_visible_in_tree():
                record_draw("sinking",phase)
            if drawn.has("sinking") and not (watch_model.get_node("Buque") as Node3D).is_visible_in_tree():
                record_draw("sunk",phase,true)

func wait_natural(names:Array)->bool:
    var deadline:int=Time.get_ticks_msec()+30000
    while Time.get_ticks_msec()<deadline:
        var complete:bool=true
        for label in names:
            complete=complete and drawn.has(label)
        if complete:
            return true
        await get_tree().process_frame
    return check(false,"missing natural drawn animation states "+str(names))

func _run()->void:
    if not check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"private output directory"):
        get_tree().quit(1)
        return
    if not check(OS.get_name()=="Android" and OS.has_feature("android"),"actual Android engine required"):
        finish()
        return
    var layout:=HBoxContainer.new()
    layout.add_theme_constant_override("separation",0)
    add_child(layout)
    layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var container:=SubViewportContainer.new()
    container.custom_minimum_size=Vector2(800,650)
    container.stretch=false
    container.clip_contents=true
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
    panel.set_process(true)
    check(panel.attach_model(model),"attach actual compact inspection model")
    check(panel.faction_picker.item_count==9 and panel.lod_picker.item_count==3 and panel.damage_picker.item_count==5,"actual selector inventory")
    check(int(model.get_meta("m03_static_batch_replaced"))==76 and int(model.get_meta("m03_static_batch_created"))==12,"exact compact batch counts")
    var initial:Dictionary=inventory(model)
    check(initial["visible_meshes"]==233 and initial["visible_triangles"]==5900,"exact D0 compact budget")
    for label in ["NAVEGAR","DETENER","ATACAR","HUNDIMIENTO","IMPACTO","EXPLOSIÓN","REPARAR","REINICIAR"]:
        var button:=panel.find_child(label,true,false) as Button
        if check(button!=null,"native button "+label):
            button.pressed.connect(func():pressed_labels.append(label))
    var healthy:Image=await capture(view,"healthy")
    watch_view=view
    watch_panel=panel
    watch_model=model
    RenderingServer.frame_post_draw.connect(observe_draw)
    for i in range(STEPS.size()):
        watch_step=i
        if not await wait_tap(panel,STEPS[i],i):
            RenderingServer.frame_post_draw.disconnect(observe_draw)
            finish()
            return
        var names:Array=[]
        match i:
            0: names=["navigate"]
            2: names=["attack","attack-auto"]
            4: names=["bullet","bullet-auto"]
            6: names=["explosive","explosive-auto"]
            8: names=["sinking","sunk"]
        if not names.is_empty():
            if not await wait_natural(names):
                RenderingServer.frame_post_draw.disconnect(observe_draw)
                finish()
                return
            for label in names:
                var image:Image=drawn[label]
                if label.ends_with("-auto"):
                    check(exact(healthy,image),"natural automatic restore "+label)
                else:
                    check(not exact(healthy,image),"natural animation raster "+label)
        else:
            var restore_names:Dictionary={1:"stopped",3:"attack-restored",5:"bullet-restored",7:"explosive-restored",9:"repaired",10:"reset"}
            check(exact(healthy,await capture(view,restore_names[i])),"exact button restoration")
    watch_step=-1
    RenderingServer.frame_post_draw.disconnect(observe_draw)
    check(not exact(drawn["bullet"],drawn["explosive"]),"distinct natural impacts")
    check(tap_receipts.size()==11 and pressed_labels==STEPS and hashes.size()==16 and workloads.size()==27 and clock_rows.size()==9,"complete natural clock inventory")
    panel.detach_model()
    finish()
