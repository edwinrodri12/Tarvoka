extends SceneTree

# Same-instance service housing material interventions, no production edit.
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
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-service-housing-diagnosis")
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
    camera.size=1.1
    view.add_child(camera)
    camera.current=true
    var records:Array[Dictionary]=[]
    for faction in [-1,0]:
        var model:Node3D=Art.build(faction,13)
        view.add_child(model)
        check(model.get_meta("m03_art_revision","")=="1.38","exact authored base")
        var ship:Node3D=model.get_node("Buque")
        var left:MeshInstance3D=ship.get_node("CajonServicio_-1")
        var right:MeshInstance3D=ship.get_node("CajonServicio_1")
        var original_mesh:=left.mesh as ArrayMesh
        var original:=left.material_override as StandardMaterial3D
        check(right.mesh==original_mesh and right.material_override==original,"shared original housing resources")
        var original_color:Color=original.albedo_color
        var original_roughness:float=original.roughness
        var original_metallic:float=original.metallic
        var satin:=original.duplicate() as StandardMaterial3D
        satin.roughness=0.82
        satin.metallic=0.17
        satin.metallic_specular=0.30
        var atlas:=original.duplicate() as StandardMaterial3D
        Art._cabin_shell_finish(atlas,true)
        atlas.uv1_triplanar=false
        atlas.uv1_scale=Vector3.ONE
        var uv_mesh:ArrayMesh=Art._cabin_uv_shell(original_mesh,"service_housing_uv_diagnostic_v138")
        var old_arrays:Array=original_mesh.surface_get_arrays(0)
        var new_arrays:Array=uv_mesh.surface_get_arrays(0)
        var old_normals:PackedVector3Array=old_arrays[Mesh.ARRAY_NORMAL]
        var new_normals:PackedVector3Array=new_arrays[Mesh.ARRAY_NORMAL]
        check(original_mesh.get_faces()==uv_mesh.get_faces() and uv_mesh.get_faces().size()==180,"same 60 authored triangles per housing")
        check(old_normals.size()==180 and new_normals.size()==180 and new_arrays[Mesh.ARRAY_TEX_UV].size()==180 and new_arrays[Mesh.ARRAY_TANGENT].size()==720,"complete normal UV tangent inventory")
        for i in range(mini(old_normals.size(),new_normals.size())):
            check(old_normals[i].distance_to(new_normals[i])<=0.0002 and absf(new_normals[i].length()-1.0)<=0.0002,"unchanged normal encoding")
        var equipment:= (ship.get_node("Puente") as MeshInstance3D).material_override as StandardMaterial3D
        check(atlas.albedo_texture==equipment.albedo_texture and atlas.normal_texture==equipment.normal_texture and atlas.roughness_texture==equipment.roughness_texture,"reuse existing three maps")
        check(atlas.albedo_color==original_color and satin.albedo_color==original_color,"same original paint")
        check(atlas.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and satin.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque candidates")
        var protected:Array[MeshInstance3D]=[]
        for side in [-1,1]:
            for label in ["PedestalServicio_%d"%side,"TapaServicio_%d"%side]:
                protected.append(ship.get_node("AcabadoNavalV16/"+label) as MeshInstance3D)
            for i in range(4):
                protected.append(ship.get_node("AcabadoNavalV16/RejillaServicio_%d_%d"%[side,i]) as MeshInstance3D)
            for i in range(3):
                protected.append(ship.get_node("AletaServicio_%d_%d"%[side,i]) as MeshInstance3D)
        var protected_meshes:Array[Mesh]=[]
        var protected_materials:Array[Material]=[]
        var protected_transforms:Array[Transform3D]=[]
        for part in protected:
            protected_meshes.append(part.mesh)
            protected_materials.append(part.material_override)
            protected_transforms.append(part.transform)
        var focus:Vector3=(left.global_position+right.global_position)*0.5
        var angles:Array[Vector3]=[Vector3(-0.75,0.52,0.85),Vector3(0.75,0.52,0.85),Vector3(0.04,1.20,0.25)]
        var left_transform:Transform3D=left.global_transform
        var right_transform:Transform3D=right.global_transform
        for index in range(angles.size()):
            camera.position=focus+angles[index]
            camera.look_at(focus)
            var left_region:Rect2i=body_rect(camera,left)
            var right_region:Rect2i=body_rect(camera,right)
            check(left_region.has_area() and right_region.has_area(),"both projected housing regions")
            var reference:Image
            for mode in ["baseline","satin_pair","uv_left","uv_right","uv_pair","baseline_restored"]:
                var left_uv:bool=mode in ["uv_left","uv_pair"]
                var right_uv:bool=mode in ["uv_right","uv_pair"]
                left.mesh=uv_mesh if left_uv else original_mesh
                right.mesh=uv_mesh if right_uv else original_mesh
                left.material_override=atlas if left_uv else (satin if mode=="satin_pair" else original)
                right.material_override=atlas if right_uv else (satin if mode=="satin_pair" else original)
                var filename:String="%d_%d_%s.png"%[faction,index,mode]
                var image:Image=await capture(view,folder+"/"+filename)
                if mode=="baseline":
                    reference=image
                var stats:Dictionary=delta(reference,image)
                var outside:int=outside_union(reference,image,left_region,right_region)
                if mode=="uv_left":
                    outside=outside_pixels(reference,image,left_region)["over_3"]
                elif mode=="uv_right":
                    outside=outside_pixels(reference,image,right_region)["over_3"]
                check(outside==0,"strict external locality "+mode)
                if mode in ["baseline","baseline_restored"]:
                    check(stats["exact"],"exact restoration on same instance")
                elif mode in ["satin_pair","uv_pair"]:
                    check(stats["over_3"]>0,"visible pair material intervention")
                check(left.global_transform.is_equal_approx(left_transform) and right.global_transform.is_equal_approx(right_transform),"same housing transforms")
                for j in range(protected.size()):
                    check(protected[j].mesh==protected_meshes[j] and protected[j].material_override==protected_materials[j] and protected[j].transform.is_equal_approx(protected_transforms[j]),"protected lids fins grilles mounts")
                records.append({"faction":faction,"angle":index,"mode":mode,"file":filename,"stats":stats,"left_region":rect_array(left_region),"right_region":rect_array(right_region),"outside_over_3":outside,"triangles_per_body":60,"protected_parts":protected.size()})
            check(left.mesh==original_mesh and right.mesh==original_mesh and left.material_override==original and right.material_override==original and original.albedo_color==original_color and original.roughness==original_roughness and original.metallic==original_metallic,"original shared resources restored")
        model.free()
        await process_frame
    check(records.size()==36,"complete 36-frame inventory")
    var report:=FileAccess.open(folder+"/stability.json",FileAccess.WRITE)
    check(report!=null,"receipt")
    if report!=null:
        report.store_string(JSON.stringify({"records":records,"threshold_rgb":3,"scope":"V1.38 service housing diagnostic only; two variants and three angles; satin pair, left/right individual UV, paired UV and exact restoration"}, "  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 service housing diagnosis: 36 actual rasters, 24 localized interventions and six exact restorations")
    quit(0 if failures==0 else 1)
