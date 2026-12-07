extends SceneTree
# Diagnostic only: never modify the authored model or cached materials.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const MODES:Array[String]=["baseline","no_specular","no_normal","unshaded","hide_fasteners","hide_faction","baseline_repeat"]
const PREFIXES:Array[String]=["PanelFaccion_","PanelCasco_","JuntaCasco_","Fijacion_","ListonCasco_","Cintura_","Defensa_","Identificador_","Baranda_","TravesanoPasillo_","Poste_"]
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("M03 flank diagnostic: "+message)

func collect(node:Node,out:Array[MeshInstance3D])->void:
    if node is MeshInstance3D:
        out.append(node as MeshInstance3D)
    for child in node.get_children():
        collect(child,out)

func target(part:MeshInstance3D)->bool:
    if part.name=="Casco":
        return true
    for prefix in PREFIXES:
        if str(part.name).begins_with(prefix):
            return true
    return false

func variant_material(original:StandardMaterial3D,mode:String)->StandardMaterial3D:
    var material:=original.duplicate() as StandardMaterial3D
    match mode:
        "no_specular": material.specular_mode=BaseMaterial3D.SPECULAR_DISABLED
        "no_normal": material.normal_enabled=false
        "unshaded": material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    return material

func apply_variant(model:Node3D,mode:String)->Vector2i:
    var parts:Array[MeshInstance3D]=[]
    collect(model,parts)
    var changed:=Vector2i.ZERO
    for part in parts:
        if not target(part) or part.mesh==null:
            continue
        if mode=="hide_fasteners" or mode=="hide_faction":
            var prefix:String="Fijacion_" if mode=="hide_fasteners" else "PanelFaccion_"
            if str(part.name).begins_with(prefix):
                part.hide()
                changed.x+=1
            continue
        if mode not in ["no_specular","no_normal","unshaded"]:
            continue
        var original:=part.material_override as StandardMaterial3D
        if original!=null:
            part.material_override=variant_material(original,mode)
            changed.x+=1
            changed.y+=1
            continue
        var surfaces:int=0
        for i in range(part.mesh.get_surface_count()):
            var source:=part.get_surface_override_material(i) as StandardMaterial3D
            if source==null:
                source=part.mesh.surface_get_material(i) as StandardMaterial3D
            if source!=null:
                part.set_surface_override_material(i,variant_material(source,mode))
                surfaces+=1
        if surfaces>0:
            changed.x+=1
            changed.y+=surfaces
    return changed

func sample_delta(a:Image,b:Image)->int:
    if a==null or b==null or a.get_size()!=b.get_size():
        return -1
    var changed:int=0
    for y in range(0,a.get_height(),3):
        for x in range(0,a.get_width(),3):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            if maxf(absf(p.r-q.r),maxf(absf(p.g-q.g),absf(p.b-q.b)))>3.0/255.0:
                changed+=1
    return changed

func capture(view:SubViewport,path:String)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"real framebuffer "+path)
    if image==null or image.is_empty():
        return Image.new()
    var colors:Dictionary={}
    for y in range(0,650,7):
        for x in range(0,900,7):
            var color:Color=image.get_pixel(x,y)
            check(color.a>0.99,"opaque framebuffer "+path)
            colors[color.to_rgba32()]=true
    check(colors.size()>16,"nonuniform raster "+path)
    check(image.save_png(path)==OK,"saved raster "+path)
    return image

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-flank-material")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"diagnostic folder")
    var view:=SubViewport.new()
    view.size=Vector2i(900,650)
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
        var baseline:Image
        for mode in MODES:
            var model:Node3D=Art.build(0,13)
            view.add_child(model)
            check(model.get_meta("m03_art_revision","")=="1.33","exact model revision")
            var changed:Vector2i=apply_variant(model,mode)
            if mode=="hide_fasteners":
                check(changed==Vector2i(24,0),"only the 24 flank fasteners hidden")
            elif mode=="hide_faction":
                check(changed==Vector2i(2,0),"only two faction plates hidden")
            elif mode in ["no_specular","no_normal","unshaded"]:
                check(changed.x>=30 and changed.y>=changed.x+2,"targeted material variants, including three hull surfaces")
            else:
                check(changed==Vector2i.ZERO,"baseline unchanged")
            var filename:String="flank_%d_%s.png"%[side,mode]
            var image:Image=await capture(view,folder+"/"+filename)
            if mode=="baseline":
                baseline=image
            var delta:int=sample_delta(baseline,image)
            if mode=="baseline_repeat":
                check(not baseline.is_empty() and baseline.get_data()==image.get_data(),"exact baseline restoration and material isolation")
            elif mode in ["hide_fasteners","hide_faction","unshaded"]:
                check(delta>0,"actual diagnostic intervention visible")
            records.append({"side":side,"mode":mode,"file":filename,"modified_meshes":changed.x,"modified_surfaces":changed.y,"sampled_changed_pixels":delta})
            model.free()
    var report:=FileAccess.open(folder+"/diagnostic.json",FileAccess.WRITE)
    check(report!=null,"diagnostic receipt")
    if report!=null:
        report.store_string(JSON.stringify({"revision":"1.33","frames":records,"sample_stride":3,"rgb_threshold":3,"purpose":"diagnostic, not artistic approval"},"  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 flank diagnostic: 14 actual rasters, independent material variants, exact baseline repeats")
    quit(0 if failures==0 else 1)
