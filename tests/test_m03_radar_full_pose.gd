extends SceneTree

# Full-ship fixed camera: isolate the rotating radar finish from faction
# contrast, navigation, attack and sinking. Do not change global tolerances.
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

# The envelope is the projection of actual radar body vertices, not an
# estimated screen-space rectangle. A three-pixel margin covers raster edges.
func body_rect(camera:Camera3D,body:MeshInstance3D)->Rect2i:
    var minimum:=Vector2(INF,INF)
    var maximum:=Vector2(-INF,-INF)
    for vertex in body.mesh.get_faces():
        var p:Vector2=camera.unproject_position(body.to_global(vertex))
        minimum=minimum.min(p)
        maximum=maximum.max(p)
    var lower:=Vector2i(floori(minimum.x)-3,floori(minimum.y)-3)
    var upper:=Vector2i(ceili(maximum.x)+4,ceili(maximum.y)+4)
    return Rect2i(lower,upper-lower).intersection(Rect2i(0,0,WIDTH,HEIGHT))

func outside_pixels(a:Image,b:Image,region:Rect2i)->Dictionary:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size() or a.get_format()!=b.get_format():
        return {"over_3":-1,"changed":-1,"max_delta":-1}
    var x:PackedByteArray=a.get_data()
    var y:PackedByteArray=b.get_data()
    var stride:int=4 if a.get_format()==Image.FORMAT_RGBA8 else 3
    var changed:int=0
    var over:int=0
    var maximum:int=0
    for i in range(WIDTH*HEIGHT):
        var point:=Vector2i(i%WIDTH,floori(float(i)/float(WIDTH)))
        if region.has_point(point):
            continue
        var at:int=i*stride
        var d:int=maxi(absi(int(x[at])-int(y[at])),maxi(absi(int(x[at+1])-int(y[at+1])),absi(int(x[at+2])-int(y[at+2]))))
        changed+=int(d>0)
        over+=int(d>3)
        maximum=maxi(maximum,d)
    return {"changed":changed,"over_3":over,"max_delta":maximum}

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-radar-full-pose")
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
    camera.size=4.7
    view.add_child(camera)
    camera.current=true
    var records:Array[Dictionary]=[]
    var args:PackedStringArray=OS.get_cmdline_user_args()
    if args.size()!=1 or not FileAccess.file_exists(args[0]):
        push_error("missing pinned V1.37 source")
        quit(1)
        return
    var previous:=GDScript.new()
    previous.source_code=FileAccess.get_file_as_string(args[0]).replace("class_name TarvokaM03CorvetteV1\n","")
    if previous.reload()!=OK:
        push_error("pinned V1.37 source failed to compile")
        quit(1)
        return
    for faction in range(-1,8):
        var baseline:Node3D=previous.call("build",faction,13)
        var candidate:Node3D=Art.build(faction,13)
        view.add_child(baseline)
        view.add_child(candidate)
        check(baseline.get_meta("m03_art_revision","")=="1.37" and candidate.get_meta("m03_art_revision","")=="1.38","exact authored revisions")
        var old_body:MeshInstance3D=baseline.get_node("Buque/Radar/Panel")
        var new_body:MeshInstance3D=candidate.get_node("Buque/Radar/Panel")
        check(old_body.mesh.get_faces()==new_body.mesh.get_faces() and new_body.mesh.get_faces().size()==192,"identical 64 authored radar triangles")
        check(old_body.global_transform.is_equal_approx(new_body.global_transform),"identical body placement")
        var old_mesh:Mesh=old_body.mesh
        var new_mesh:Mesh=new_body.mesh
        var old_mat:=old_body.material_override as StandardMaterial3D
        var new_mat:=new_body.material_override as StandardMaterial3D
        check(old_mat.albedo_color==new_mat.albedo_color,"exact faction base tint")
        check(not new_mat.uv1_triplanar and new_mat.normal_enabled,"actual UV atlas material")
        var equipment:=candidate.get_node("Buque/Puente").material_override as StandardMaterial3D
        check(new_mat!=equipment and new_mat.albedo_texture==equipment.albedo_texture and new_mat.roughness_texture==equipment.roughness_texture and new_mat.normal_texture==equipment.normal_texture,"shared existing equipment textures, separate material")
        check(new_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and not new_mat.texture_repeat,"opaque padded radar material")
        var old_arrays:Array=old_mesh.surface_get_arrays(0)
        var new_arrays:Array=new_mesh.surface_get_arrays(0)
        var old_normals:PackedVector3Array=old_arrays[Mesh.ARRAY_NORMAL]
        var new_normals:PackedVector3Array=new_arrays[Mesh.ARRAY_NORMAL]
        check(old_normals.size()==192 and new_normals.size()==192 and new_arrays[Mesh.ARRAY_TEX_UV].size()==192 and new_arrays[Mesh.ARRAY_TANGENT].size()==768,"complete radar UV, normals and tangents")
        for j in range(mini(old_normals.size(),new_normals.size())):
            check(old_normals[j].distance_to(new_normals[j])<=0.0002 and absf(new_normals[j].length()-1.0)<=0.0002,"preserved radar normals")
        var old_radar:Node3D=baseline.get_node("Buque/Radar")
        var new_radar:Node3D=candidate.get_node("Buque/Radar")
        for name in ["Eje","Frente","Division_-1","Division_0","Division_1","AcabadoRadarV16/Celda_0","AcabadoRadarV16/Celda_1","AcabadoRadarV16/Celda_2","AcabadoRadarV16/Celda_3","AcabadoRadarV16/VigaPosterior"]:
            var old_part:MeshInstance3D=old_radar.get_node_or_null(name) as MeshInstance3D
            var new_part:MeshInstance3D=new_radar.get_node_or_null(name) as MeshInstance3D
            check(old_part!=null and new_part!=null,"protected radar component "+name)
            if old_part!=null and new_part!=null:
                check(old_part.mesh.get_faces()==new_part.mesh.get_faces() and old_part.transform.is_equal_approx(new_part.transform),"protected radar geometry "+name)
                var om:=old_part.material_override as StandardMaterial3D
                var nm:=new_part.material_override as StandardMaterial3D
                check(om.albedo_color==nm.albedo_color and om.roughness==nm.roughness and om.metallic==nm.metallic,"protected radar coating "+name)
        var focus:=Vector3(0,0.65,0)
        camera.position=focus+Vector3(4.3,3.1,-4.3)
        camera.look_at(focus)
        var poses:Array[String]=["idle"]
        if faction==0:
            poses.append_array(["move","attack","sink_half"])
        for index in range(poses.size()):
            var pose_name:String=poses[index]
            check(previous.call("set_damage",baseline,0)==true and Art.set_damage(candidate,0),"reset both actor states")
            if pose_name=="sink_half":
                check(previous.call("set_damage",baseline,4,0.5)==true and Art.set_damage(candidate,4,0.5),"exact half-sink poses")
            elif pose_name!="idle":
                check(previous.call("pose",baseline,pose_name,0.25)==true and Art.pose(candidate,pose_name,0.25),"exact animated poses")
            for path in ["Buque","Buque/Radar","Buque/TorreProa","Buque/TorreProa/DestelloProa","Estela"]:
                var old_node:Node3D=baseline.get_node(path)
                var new_node:Node3D=candidate.get_node(path)
                check(old_node.transform.is_equal_approx(new_node.transform) and old_node.visible==new_node.visible,"same live transform and visibility "+path)
            check(baseline.get_meta("m03_damage")==candidate.get_meta("m03_damage"),"same damage state")
            check(old_body.global_transform.is_equal_approx(new_body.global_transform),"same posed radar placement")
            var region:Rect2i=body_rect(camera,new_body)
            check(region.has_area() and region==body_rect(camera,old_body),"identical projected body region")
            var prefix:String="%d_%d_"%[faction,index]
            baseline.show()
            candidate.hide()
            var first:Image=await capture(view,folder+"/"+prefix+"baseline.png")
            # Transplant the exact built candidate resources into the same
            # baseline instance. Keep the cross-instance raster differences
            # separately measured; never attribute them to the finish.
            old_body.mesh=new_mesh
            old_body.material_override=new_mat
            var transplanted:Image=await capture(view,folder+"/"+prefix+"baseline_uv.png")
            var forward:Dictionary=outside_pixels(first,transplanted,region)
            check(delta(first,transplanted)["over_3"]>0,"actual material intervention visible")
            check(forward["over_3"]==0,"zero outside changes in same-instance forward intervention")
            old_body.mesh=old_mesh
            old_body.material_override=old_mat
            var restored:Image=await capture(view,folder+"/"+prefix+"baseline_restored.png")
            var restoration:Dictionary=delta(first,restored)
            check(restoration["exact"],"exact baseline restoration")
            baseline.hide()
            candidate.show()
            var revised:Image=await capture(view,folder+"/"+prefix+"candidate.png")
            new_body.mesh=old_mesh
            new_body.material_override=old_mat
            var reverse:Image=await capture(view,folder+"/"+prefix+"candidate_original.png")
            var backward:Dictionary=outside_pixels(revised,reverse,region)
            check(delta(revised,reverse)["over_3"]>0,"actual reverse material intervention visible")
            check(backward["over_3"]==0,"zero outside changes in same-instance reverse intervention")
            new_body.mesh=new_mesh
            new_body.material_override=new_mat
            var candidate_restored:Image=await capture(view,folder+"/"+prefix+"candidate_restored.png")
            var candidate_restoration:Dictionary=delta(revised,candidate_restored)
            check(candidate_restoration["exact"],"exact candidate restoration")
            var stats:Dictionary=delta(first,revised)
            var outside:Dictionary=outside_pixels(first,revised,region)
            var old_cross:Dictionary=outside_pixels(first,reverse,region)
            var new_cross:Dictionary=outside_pixels(transplanted,revised,region)
            # Report cross-instance changes separately from material causality.
            # Equivalent-finish controls permit exact signed-residual auditing.
            records.append({"faction":faction,"angle":index,"pose":pose_name,"prefix":prefix,"region":[region.position.x,region.position.y,region.size.x,region.size.y],"full_delta":stats,"outside_delta":outside,"cross_instance_zero_outside":outside["over_3"]==0,"forward_outside":forward,"reverse_outside":backward,"old_finish_cross_instance_outside":old_cross,"new_finish_cross_instance_outside":new_cross,"restoration":restoration,"candidate_restoration":candidate_restoration})
        baseline.free()
        candidate.free()
        await process_frame
    check(records.size()==12,"nine clean variants and three animated poses")
    var report:=FileAccess.open(folder+"/stability.json",FileAccess.WRITE)
    check(report!=null,"stability receipt")
    if report!=null:
        report.store_string(JSON.stringify({"records":records,"scope":"V1.37 vs V1.38 full ship; nine clean variants, move/attack/half-sink in faction zero; strict bidirectional same-instance radar interventions and equivalent-finish controls","threshold_rgb":3},"  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 full-pose radar locality: 12 cases, 24 strict same-instance comparisons, 72 rasters and 24 exact restorations")
    quit(0 if failures==0 else 1)
