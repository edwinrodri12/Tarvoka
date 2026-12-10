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

func capture(view:SubViewport,path:String,physical:bool=false)->Image:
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
    if physical:
        # The unshaded geometry pass must be exactly two opaque colors.
        # Count every pixel, not just sparse samples; reject empty masks.
        var bg:Color=image.get_pixel(0,0)
        var white_count:int=0
        var background_count:int=0
        for y in range(HEIGHT):
            for x in range(WIDTH):
                var p:Color=image.get_pixel(x,y)
                if p==Color.WHITE:
                    white_count+=1
                elif p==bg:
                    background_count+=1
        check(bg!=Color.WHITE and bg.a==1.0 and white_count>0 and background_count>0 and white_count+background_count==WIDTH*HEIGHT,"exact opaque two-color geometry mask")
    else:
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

func mesh_inventory(node:Node3D)->Dictionary:
    var result:Dictionary={}
    for part in node.find_children("*","MeshInstance3D",true,false):
        var m:=part as MeshInstance3D
        var path:String=str(node.get_path_to(m))
        result[path]=m
    return result

# Capture the actual rasterized physical mesh footprint using one opaque,
# unshaded material on every surface. Restore overrides before resuming.
func physical_mask(view:SubViewport,model:Node3D,path:String)->Image:
    var white:=StandardMaterial3D.new()
    white.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    white.albedo_color=Color.WHITE
    var parts:Dictionary=mesh_inventory(model.get_node("Buque"))
    var originals:Dictionary={}
    for name in parts:
        var m:MeshInstance3D=parts[name]
        originals[name]=m.material_override
        m.material_override=white
    var image:Image=await capture(view,path,true)
    for name in parts:
        var m:MeshInstance3D=parts[name]
        m.material_override=originals[name]
    return image

func verify_geometry(a:Node3D,b:Node3D)->void:
    var first:Dictionary=mesh_inventory(a)
    var second:Dictionary=mesh_inventory(b)
    check(first.size()==second.size(),"same full mesh inventory")
    for path in first:
        if not second.has(path):
            check(false,"missing mesh "+path)
            continue
        var m:MeshInstance3D=first[path]
        var n:MeshInstance3D=second[path]
        check(m.mesh!=null and n.mesh!=null,"valid meshes "+path)
        if m.mesh!=null and n.mesh!=null:
            check(m.mesh.get_faces()==n.mesh.get_faces(),"exact geometry "+path)
        check(m.global_transform.is_equal_approx(n.global_transform) and m.visible==n.visible,"same posed geometry "+path)

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-v139-housing-full-pose")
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
    camera.size=4.7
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
        var focus:=Vector3(0,0.65,0)
        var poses:Array[String]=["idle"]
        if faction==0:
            poses.append_array(["move","attack","sink_half","orbit_0","orbit_1","orbit_2","orbit_3","inspection_aft"])
        for index in range(poses.size()):
            var pose_name:String=poses[index]
            check(previous.call("set_damage",old_model,0)==true and Art.set_damage(new_model,0),"reset both actors")
            if pose_name=="sink_half":
                check(previous.call("set_damage",old_model,4,0.5)==true and Art.set_damage(new_model,4,0.5),"same sink state")
            elif pose_name in ["move","attack"]:
                check(previous.call("pose",old_model,pose_name,0.25)==true and Art.pose(new_model,pose_name,0.25),"same action state")
            camera.size=4.7
            camera.position=focus+Vector3(4.3,3.1,-4.3)
            if pose_name.begins_with("orbit_"):
                var yaw:float=TAU*float(index-4)/4.0+0.65
                camera.position=focus+Vector3(cos(yaw)*4.4,3.3,sin(yaw)*4.4)
            elif pose_name=="inspection_aft":
                camera.size=3.6
                camera.position=focus+Vector3(-4.5,2.8,3.0)
            camera.look_at(focus)
            verify_geometry(old_model,new_model)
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
            # Geometric footprint diagnostic is independent of material
            # color. Both actor instances have identical opaque geometry.
            var geometry:Dictionary={}
            if pose_name.begins_with("orbit_") or pose_name=="inspection_aft":
                old_model.show()
                new_model.hide()
                var shape0:Image=await physical_mask(view,old_model,folder+"/"+prefix+"shape_baseline.png")
                old_model.hide()
                new_model.show()
                var shape1:Image=await physical_mask(view,new_model,folder+"/"+prefix+"shape_candidate.png")
                geometry=delta(shape0,shape1)
                check(geometry["exact"],"exact physical silhouette independent of color")
                var recheck:Image=await capture(view,folder+"/"+prefix+"shape_restored.png")
                check(delta(revised,recheck)["exact"],"all physical mask material overrides restored")
            records.append({"faction":faction,"angle":index,"pose":pose_name,"geometry_mask":geometry,"prefix":prefix,"left_region":rect_array(left),"right_region":rect_array(right),"forward":f,"reverse":b,"cross":delta(first,revised),"outside_cross":outside_union(first,revised,left,right),"old_control_outside":outside_union(first,reverse,left,right),"new_control_outside":outside_union(forward,revised,left,right),"restored":delta(first,restored),"candidate_restored":delta(revised,repaired),"triangles_per_body":60,"protected_parts":paths.size()})
        old_model.free()
        new_model.free()
        await process_frame
    check(records.size()==17,"nine variants, eight extra poses")
    var report:=FileAccess.open(folder+"/stability.json",FileAccess.WRITE)
    check(report!=null,"receipt")
    if report!=null:
        report.store_string(JSON.stringify({"records":records,"threshold_rgb":3,"scope":"exact V1.38 and V1.39 two housing bodies; 17 full-ship cases; 34 bidirectional interventions and exact restores; five color-independent silhouette checks"}, "  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 V1.39 full-pose housing: 17 cases, 34 strict interventions and restores, five exact physical silhouettes")
    quit(0 if failures==0 else 1)
