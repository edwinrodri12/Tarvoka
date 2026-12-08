extends SceneTree

# Distinguish stable live rendering from rebuild variation, across exact
# V1.33 and V1.35 models in the same engine, lighting and camera.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const WIDTH:int=900
const HEIGHT:int=650
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("M03 rebuild stability: "+message)

func delta(a:Image,b:Image)->Dictionary:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size() or a.get_format()!=b.get_format():
        return {"exact":false,"over_3":-1,"changed":-1,"max_delta":-1}
    var x:PackedByteArray=a.get_data()
    var y:PackedByteArray=b.get_data()
    var stride:int=4 if a.get_format()==Image.FORMAT_RGBA8 else 3
    var changed:int=0
    var over:int=0
    var maximum:int=0
    for i in range(0,x.size(),stride):
        var d:int=maxi(absi(int(x[i])-int(y[i])),maxi(absi(int(x[i+1])-int(y[i+1])),absi(int(x[i+2])-int(y[i+2]))))
        changed+=int(d>0)
        over+=int(d>3)
        maximum=maxi(maximum,d)
    return {"exact":x==y,"changed":changed,"over_3":over,"max_delta":maximum}

func capture(view:SubViewport,path:String)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(WIDTH,HEIGHT),"actual framebuffer")
    if image==null or image.is_empty():
        return Image.new()
    check(image.get_format() in [Image.FORMAT_RGBA8,Image.FORMAT_RGB8],"exact 8-bit framebuffer")
    var colors:Dictionary={}
    for y in range(0,HEIGHT,7):
        for x in range(0,WIDTH,7):
            var color:Color=image.get_pixel(x,y)
            check(color.a>0.99,"opaque framebuffer")
            colors[color.to_rgba32()]=true
    check(colors.size()>16,"nonuniform framebuffer")
    check(image.save_png(path)==OK,"save actual raster")
    return image

func _run()->void:
    var args:PackedStringArray=OS.get_cmdline_user_args()
    if args.size()!=1 or not FileAccess.file_exists(args[0]):
        push_error("missing exact V1.33 source")
        quit(1)
        return
    var baseline:=GDScript.new()
    baseline.source_code=FileAccess.get_file_as_string(args[0]).replace("class_name TarvokaM03CorvetteV1\n","")
    if baseline.reload()!=OK:
        push_error("baseline compile failed")
        quit(1)
        return
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-rebuild-stability")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output folder")
    var view:=SubViewport.new()
    view.size=Vector2i(WIDTH,HEIGHT)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#263a48")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#d6e5ef")
    environment.ambient_light_energy=0.75
    world.environment=environment
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=1.6
    view.add_child(camera)
    camera.current=true
    var focus:=Vector3(0,0.35,-0.09)
    var records:Array[Dictionary]=[]
    for side in [-1,1]:
        camera.position=focus+Vector3(float(side)*4.5,1.3,-0.3)
        camera.look_at(focus)
        for revision in ["1.33","1.35"]:
            var reference:Image
            var rebuilds:Array[Dictionary]=[]
            for index in range(5):
                var model:Node3D=baseline.call("build",0,13) if revision=="1.33" else Art.build(0,13)
                view.add_child(model)
                check(model.get_meta("m03_art_revision","")==revision,"actual exact revision")
                var filename:String="%s_%d_%d"%[revision,side,index]
                var image:Image=await capture(view,folder+"/"+filename+".png")
                if index==0:
                    reference=image
                    var repeat:Image=await capture(view,folder+"/"+filename+"_steady.png")
                    var steady:Dictionary=delta(reference,repeat)
                    check(steady["exact"],"same-instance steady state remains exact")
                    records.append({"revision":revision,"side":side,"kind":"steady","index":0,"stats":steady})
                else:
                    var stats:Dictionary=delta(reference,image)
                    check(stats["over_3"]>=0,"valid full integer delta")
                    rebuilds.append(stats)
                    records.append({"revision":revision,"side":side,"kind":"rebuild","index":index,"stats":stats})
                model.free()
                await process_frame
            check(rebuilds.size()==4,"four independent rebuild comparisons")
    check(records.size()==20,"complete rebuild observation inventory")
    var report:=FileAccess.open(folder+"/stability.json",FileAccess.WRITE)
    check(report!=null,"stability receipt")
    if report!=null:
        report.store_string(JSON.stringify({"records":records,"scope":"V1.33 and V1.35, two fixed flanks, four independent rebuilds per revision/side, exact same-instance control; no presumed zero-drift guarantee","threshold_rgb":3},"  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 rebuild observation: 24 actual frames, four exact steady controls and sixteen measured rebuilds")
    quit(0 if failures==0 else 1)
