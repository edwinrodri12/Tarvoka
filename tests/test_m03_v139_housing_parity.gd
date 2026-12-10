extends SceneTree

# Compare exact V1.38 and V1.39 housing shells, with bidirectional same-instance resource swaps.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const WIDTH:int=900
const HEIGHT:int=650
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error("M03 service housing: "+message)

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

# The envelope is the projection of actual service housing body vertices, not an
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

func outside_union(a:Image,b:Image,left:Rect2i,right:Rect2i)->int:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size() or a.get_format()!=b.get_format():
        return -1
    var x:PackedByteArray=a.get_data()
    var y:PackedByteArray=b.get_data()
    var stride:int=4 if a.get_format()==Image.FORMAT_RGBA8 else 3
    var count:int=0
    for i in range(WIDTH*HEIGHT):
        var point:=Vector2i(i%WIDTH,floori(float(i)/float(WIDTH)))
        if left.has_point(point) or right.has_point(point):
            continue
        var at:int=i*stride
        var d:int=maxi(absi(int(x[at])-int(y[at])),maxi(absi(int(x[at+1])-int(y[at+1])),absi(int(x[at+2])-int(y[at+2]))))
        count+=int(d>3)
    return count

func rect_array(r:Rect2i)->Array[int]:
    return [r.position.x,r.position.y,r.size.x,r.size.y]

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-v139-housing-parity")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output directory")
    var args:PackedStringArray=OS.get_cmdline_user_args()
    if args.size()!=1 or not FileAccess.file_exists(args[0]):
        push_error("missing pinned V1.38")
        quit(1)
        return
    var previous:=GDScript.new()
    previous.source_code=FileAccess.get_file_as_string(args[0]).replace("class_name TarvokaM03CorvetteV1\n","")
    if previous.reload()!=OK:
        push_error("baseline compile")
        quit(1)
        return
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
    camera.size=1.1
    view.add_child(camera)
    camera.current=true
    var records:Array[Dictionary]=[]
    for faction in range(-1,8):
        var old_model:Node3D=previous.call("build",faction,13)
        var new_model:Node3D=Art.build(faction,13)
        view.add_child(old_model)
        view.add_child(new_model)
        check(old_model.get_meta("m03_art_revision")=="1.38" and new_model.get_meta("m03_art_revision")=="1.39","exact revisions")
        var old_left:MeshInstance3D=old_model.get_node("Buque/CajonServicio_-1")
        var old_right:MeshInstance3D=old_model.get_node("Buque/CajonServicio_1")
        var new_left:MeshInstance3D=new_model.get_node("Buque/CajonServicio_-1")
        var new_right:MeshInstance3D=new_model.get_node("Buque/CajonServicio_1")
        var old_mesh:Mesh=old_left.mesh
        var new_mesh:Mesh=new_left.mesh
        var old_mat:=old_left.material_override as StandardMaterial3D
        var new_mat:=new_left.material_override as StandardMaterial3D
        check(old_right.mesh==old_mesh and new_right.mesh==new_mesh and old_right.material_override==old_mat and new_right.material_override==new_mat,"same pair-local resources")
        check(old_mesh.get_faces()==new_mesh.get_faces() and new_mesh.get_faces().size()==180,"exact 60 authored triangles each")
        check(old_left.global_transform.is_equal_approx(new_left.global_transform) and old_right.global_transform.is_equal_approx(new_right.global_transform),"same transforms")
        check(old_mat.albedo_color==new_mat.albedo_color,"same paint")
        var equipment:StandardMaterial3D=(new_model.get_node("Buque/Puente") as MeshInstance3D).material_override
        check(new_mat!=equipment and new_mat.albedo_texture==equipment.albedo_texture and new_mat.roughness_texture==equipment.roughness_texture and new_mat.normal_texture==equipment.normal_texture,"reuse three existing maps")
        check(not new_mat.uv1_triplanar and new_mat.uv1_scale==Vector3.ONE and not new_mat.texture_repeat and new_mat.normal_enabled,"padded opaque finish")
        var old_arrays:Array=old_mesh.surface_get_arrays(0)
        var new_arrays:Array=new_mesh.surface_get_arrays(0)
        var old_normals:PackedVector3Array=old_arrays[Mesh.ARRAY_NORMAL]
        var new_normals:PackedVector3Array=new_arrays[Mesh.ARRAY_NORMAL]
        check(old_normals.size()==180 and new_normals.size()==180 and new_arrays[Mesh.ARRAY_TEX_UV].size()==180 and new_arrays[Mesh.ARRAY_TANGENT].size()==720,"complete UV normal and tangent inventory")
        for j in range(mini(old_normals.size(),new_normals.size())):
            check(old_normals[j].distance_to(new_normals[j])<=0.0002 and absf(new_normals[j].length()-1.0)<=0.0002,"same normal directions")
        var paths:Array[String]=[]
        for side in [-1,1]:
            paths.append("Buque/AcabadoNavalV16/PedestalServicio_%d"%side)
            paths.append("Buque/AcabadoNavalV16/TapaServicio_%d"%side)
            for i in range(4):
                paths.append("Buque/AcabadoNavalV16/RejillaServicio_%d_%d"%[side,i])
            for i in range(3):
                paths.append("Buque/AletaServicio_%d_%d"%[side,i])
        for path in paths:
            var op:MeshInstance3D=old_model.get_node(path)
            var np:MeshInstance3D=new_model.get_node(path)
            var om:=op.material_override as StandardMaterial3D
            var nm:=np.material_override as StandardMaterial3D
            check(op.mesh.get_faces()==np.mesh.get_faces() and op.transform.is_equal_approx(np.transform),"protected geometry "+path)
            check(om.albedo_color==nm.albedo_color and om.roughness==nm.roughness and om.metallic==nm.metallic,"protected coating "+path)
        var focus:Vector3=(new_left.global_position+new_right.global_position)*0.5
        var angles:Array[Vector3]=[Vector3(-0.75,0.52,0.85)]
        if faction in [-1,0]:
            angles.append_array([Vector3(0.75,0.52,0.85),Vector3(0.04,1.20,0.25)])
        for index in range(angles.size()):
            camera.position=focus+angles[index]
            camera.look_at(focus)
            var left:Rect2i=body_rect(camera,new_left)
            var right:Rect2i=body_rect(camera,new_right)
            check(left==body_rect(camera,old_left) and right==body_rect(camera,old_right),"exact projected regions")
            var prefix:String="%d_%d_"%[faction,index]
            old_model.show()
            new_model.hide()
            var first:Image=await capture(view,folder+"/"+prefix+"baseline.png")
            old_left.mesh=new_mesh
            old_right.mesh=new_mesh
            old_left.material_override=new_mat
            old_right.material_override=new_mat
            var forward:Image=await capture(view,folder+"/"+prefix+"baseline_uv.png")
            old_left.mesh=old_mesh
            old_right.mesh=old_mesh
            old_left.material_override=old_mat
            old_right.material_override=old_mat
            var restored:Image=await capture(view,folder+"/"+prefix+"baseline_restored.png")
            old_model.hide()
            new_model.show()
            var revised:Image=await capture(view,folder+"/"+prefix+"candidate.png")
            new_left.mesh=old_mesh
            new_right.mesh=old_mesh
            new_left.material_override=old_mat
            new_right.material_override=old_mat
            var reverse:Image=await capture(view,folder+"/"+prefix+"candidate_original.png")
            new_left.mesh=new_mesh
            new_right.mesh=new_mesh
            new_left.material_override=new_mat
            new_right.material_override=new_mat
            var repaired:Image=await capture(view,folder+"/"+prefix+"candidate_restored.png")
            var f:Dictionary=delta(first,forward)
            var b:Dictionary=delta(revised,reverse)
            check(f["over_3"]>0 and b["over_3"]>0,"visible interventions")
            check(outside_union(first,forward,left,right)==0 and outside_union(revised,reverse,left,right)==0,"strict paired-region locality")
            check(delta(first,restored)["exact"] and delta(revised,repaired)["exact"],"exact restores")
            records.append({"faction":faction,"angle":index,"prefix":prefix,"left_region":rect_array(left),"right_region":rect_array(right),"forward":f,"reverse":b,"cross":delta(first,revised),"outside_cross":outside_union(first,revised,left,right),"old_control_outside":outside_union(first,reverse,left,right),"new_control_outside":outside_union(forward,revised,left,right),"restored":delta(first,restored),"candidate_restored":delta(revised,repaired),"triangles_per_body":60,"protected_parts":paths.size()})
        old_model.free()
        new_model.free()
        await process_frame
    check(records.size()==13,"nine factions, thirteen cases")
    var report:=FileAccess.open(folder+"/stability.json",FileAccess.WRITE)
    check(report!=null,"receipt")
    if report!=null:
        report.store_string(JSON.stringify({"records":records,"threshold_rgb":3,"scope":"exact V1.38 and V1.39 two housing bodies; 13 cases; 26 strict bidirectional interventions and exact restores"}, "  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 V1.39 housing causal locality: nine variants, 78 rasters, 26 strict interventions and exact restores")
    quit(0 if failures==0 else 1)
