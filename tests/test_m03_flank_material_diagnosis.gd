extends SceneTree
# Diagnostic only: never modify the authored model or cached materials.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const MODES:Array[String]=["baseline","baseline_same_instance","no_specular","no_normal","unshaded","hide_fasteners","hide_faction","baseline_repeat","window_joints","window_joints_repeat"]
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

# The original horizontal and vertical frame boxes share their exposed
# planes at the corners. Test a reversible butt joint using duplicate
# meshes only. No model source, material or cache resource is edited.
func joint_intervention(model:Node3D)->int:
    var ship:Node3D=model.get_node("Buque")
    var corners:int=0
    var verticals:int=0
    for group in ["Frente","Lateral"]:
        var windows:Array=[-1,0,1] if group=="Frente" else [-1,1]
        for window in windows:
            for edge in [-1,1]:
                var vertical:MeshInstance3D=ship.get_node("Marco%sV_%d_%d"%[group,window,edge])
                var original:=vertical.mesh as BoxMesh
                check(original!=null and is_equal_approx(original.size.y,0.112),"authored vertical frame height")
                if original==null:
                    continue
                var replacement:=original.duplicate() as BoxMesh
                replacement.size=Vector3(original.size.x,0.092,original.size.z)
                var vmin:float=vertical.position.y-original.size.y*0.5
                var vmax:float=vertical.position.y+original.size.y*0.5
                for horizontal_edge in [-1,1]:
                    var horizontal:MeshInstance3D=ship.get_node("Marco%sH_%d_%d"%[group,window,horizontal_edge])
                    var hmesh:=horizontal.mesh as BoxMesh
                    var hmin:float=horizontal.position.y-hmesh.size.y*0.5
                    var hmax:float=horizontal.position.y+hmesh.size.y*0.5
                    var overlap:float=minf(vmax,hmax)-maxf(vmin,hmin)
                    var trimmed_overlap:float=minf(vertical.position.y+0.046,hmax)-maxf(vertical.position.y-0.046,hmin)
                    var plane_delta:float=absf(vertical.position.z-horizontal.position.z) if group=="Frente" else absf(vertical.position.x-horizontal.position.x)
                    var depth_delta:float=absf(original.size.z-hmesh.size.z) if group=="Frente" else absf(original.size.x-hmesh.size.x)
                    check(overlap>0.009 and overlap<0.011 and plane_delta<0.000001 and depth_delta<0.000001,"actual coplanar window frame overlap")
                    check(absf(trimmed_overlap)<0.000001,"candidate butt joint meets horizontal frame without overlapping area")
                    corners+=1
                vertical.mesh=replacement
                check(original.size.y>replacement.size.y,"original cached mesh unchanged")
                verticals+=1
    check(corners==20 and verticals==10,"twenty window corners, ten independent replacement meshes")
    return verticals

func full_delta(a:Image,b:Image)->Dictionary:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return {"exact":false,"changed_pixels":-1,"over_3":-1,"max_delta":-1}
    var left:=a.get_data()
    var right:=b.get_data()
    var changed:int=0
    var over:int=0
    var maximum:int=0
    var stride:int=4 if a.get_format()==Image.FORMAT_RGBA8 else 3
    for i in range(0,left.size(),stride):
        var delta:int=maxi(absi(int(left[i])-int(right[i])),maxi(absi(int(left[i+1])-int(right[i+1])),absi(int(left[i+2])-int(right[i+2]))))
        if delta>0:
            changed+=1
        if delta>3:
            over+=1
        maximum=maxi(maximum,delta)
    return {"exact":left==right,"changed_pixels":changed,"over_3":over,"max_delta":maximum}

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
        var candidate:Image
        var model:Node3D
        for mode in MODES:
            if mode!="baseline_same_instance":
                model=Art.build(0,13)
                view.add_child(model)
            check(model.get_meta("m03_art_revision","")=="1.33","exact model revision")
            var changed:Vector2i=Vector2i(joint_intervention(model),0) if mode.begins_with("window_joints") else apply_variant(model,mode)
            if mode=="hide_fasteners":
                check(changed==Vector2i(24,0),"only the 24 flank fasteners hidden")
            elif mode=="hide_faction":
                check(changed==Vector2i(2,0),"only two faction plates hidden")
            elif mode in ["no_specular","no_normal","unshaded"]:
                check(changed.x>=30 and changed.y>=changed.x+2,"targeted material variants, including three hull surfaces")
            elif not mode.begins_with("window_joints"):
                check(changed==Vector2i.ZERO,"baseline unchanged")
            var filename:String="flank_%d_%s.png"%[side,mode]
            var image:Image=await capture(view,folder+"/"+filename)
            if mode=="baseline":
                baseline=image
            if mode=="window_joints":
                candidate=image
            var comparison:Image=candidate if mode=="window_joints_repeat" else baseline
            var delta:int=sample_delta(comparison,image)
            var full:Dictionary=full_delta(comparison,image)
            if mode=="baseline_same_instance":
                check(full["exact"],"exact steady-state same-instance raster")
            elif mode in ["hide_fasteners","hide_faction","unshaded"]:
                check(delta>0,"actual diagnostic intervention visible")
            # Rebuild nonidentity is a measured defect, never a pass for
            # artistic stability. Preserve it separately from execution status.
            records.append({"side":side,"mode":mode,"file":filename,"modified_meshes":changed.x,"modified_surfaces":changed.y,"sampled_changed_pixels":delta,"full_delta":full,"reference":"window_joints" if mode=="window_joints_repeat" else "baseline"})
            if mode!="baseline":
                model.free()
    var report:=FileAccess.open(folder+"/diagnostic.json",FileAccess.WRITE)
    check(report!=null,"diagnostic receipt")
    if report!=null:
        report.store_string(JSON.stringify({"revision":"1.33","frames":records,"sample_stride":3,"rgb_threshold":3,"purpose":"diagnostic only; rebuild exactness is reported separately, not certified"},"  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 flank diagnostic: 20 actual rasters, exact steady-state controls, measured rebuild variation and window joint intervention")
    quit(0 if failures==0 else 1)
