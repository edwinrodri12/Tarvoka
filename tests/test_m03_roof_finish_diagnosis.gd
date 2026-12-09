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

# Diagnostic-only dedicated roof atlas. Fine perimeter channels and
# low relief fasteners should read as steelwork, not painted stripes.
# UV cells use the same four-pixel padding as the proven turret atlas.
func roof_sample(u:float,v:float,zone:int)->Vector3:
    var seam:float=0.0
    var fastener:float=0.0
    var recess:float=0.0
    if zone==2:
        var edge:float=minf(minf(u,1.0-u),minf(v,1.0-v))
        seam=1.0-smoothstep(0.004,0.014,absf(edge-0.115))
        var inner:float=1.0-smoothstep(0.003,0.011,absf(edge-0.135))
        recess=maxf(seam,inner*0.48)
        for point in [Vector2(0.15,0.16),Vector2(0.50,0.13),Vector2(0.85,0.16),Vector2(0.87,0.50),Vector2(0.85,0.84),Vector2(0.50,0.87),Vector2(0.15,0.84),Vector2(0.13,0.50)]:
            var distance:float=Vector2(u,v).distance_to(point)
            fastener=maxf(fastener,(1.0-smoothstep(0.006,0.013,distance))*(1.0-0.38*(1.0-smoothstep(0.002,0.005,distance))))
    else:
        seam=1.0-smoothstep(0.006,0.020,absf(v-0.72))
        var division:float=1.0-smoothstep(0.004,0.015,absf(u-0.5))
        recess=maxf(seam,division*0.65)
        for x in [0.14,0.50,0.86]:
            fastener=maxf(fastener,1.0-smoothstep(0.010,0.020,Vector2(u,v).distance_to(Vector2(x,0.78))))
    var grain:float=0.005*sin(u*311.0+v*219.0)+0.004*cos(u*193.0-v*367.0)
    var tone:float=0.96-0.12*recess+0.045*fastener+grain
    var roughness:float=0.82+0.10*recess-0.05*fastener+grain
    return Vector3(clampf(tone,0.0,1.0),clampf(roughness,0.0,1.0),-0.075*recess+0.035*fastener+grain*0.10)

func roof_maps()->Array[ImageTexture]:
    var albedo:=Image.create(384,128,false,Image.FORMAT_RGB8)
    var rough:=Image.create(384,128,false,Image.FORMAT_RGB8)
    var normal:=Image.create(384,128,false,Image.FORMAT_RGB8)
    var step:float=1.0/120.0
    for y in range(128):
        for x in range(384):
            var zone:int=int(float(x)/128.0)
            var u:float=clampf((float(x%128)-3.5)*step,0.0,1.0)
            var v:float=clampf((float(y)-3.5)*step,0.0,1.0)
            var d:Vector3=roof_sample(u,v,zone)
            albedo.set_pixel(x,y,Color(d.x,d.x,d.x))
            rough.set_pixel(x,y,Color(d.y,d.y,d.y))
            var dx:float=roof_sample(clampf(u+step,0.0,1.0),v,zone).z-roof_sample(clampf(u-step,0.0,1.0),v,zone).z
            var dy:float=roof_sample(u,clampf(v+step,0.0,1.0),zone).z-roof_sample(u,clampf(v-step,0.0,1.0),zone).z
            var n:Vector3=Vector3(-dx*1.1,-dy*1.1,1.0).normalized()
            normal.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
    var result:Array[ImageTexture]=[]
    for image in [albedo,rough,normal]:
        image.generate_mipmaps()
        result.append(ImageTexture.create_from_image(image))
    return result

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-roof-finish-diagnosis")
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
    camera.near=0.05
    camera.far=20.0
    camera.size=1.05
    var records:Array[Dictionary]=[]
    var maps:Array[ImageTexture]=roof_maps()
    for faction in [-1,0]:
        var model:Node3D=Art.build(faction,13)
        view.add_child(model)
        check(model.get_meta("m03_art_revision","")=="1.36","exact authored base")
        var body:MeshInstance3D=model.get_node("Buque/Techo")
        var hatch:MeshInstance3D=model.get_node("Buque/TapaTecho")
        var hatch_transform:Transform3D=hatch.global_transform
        var hatch_mesh:Mesh=hatch.mesh
        var original_mesh:=body.mesh as ArrayMesh
        var original:=body.material_override as StandardMaterial3D
        var original_color:Color=original.albedo_color
        var original_roughness:float=original.roughness
        var shared:=original.duplicate() as StandardMaterial3D
        Art._cabin_shell_finish(shared,true)
        shared.uv1_triplanar=false
        shared.uv1_scale=Vector3.ONE
        var tailored:=shared.duplicate() as StandardMaterial3D
        tailored.albedo_texture=maps[0]
        tailored.roughness_texture=maps[1]
        tailored.normal_texture=maps[2]
        tailored.normal_scale=0.23
        tailored.roughness=0.90
        tailored.metallic=0.12
        tailored.metallic_specular=0.30
        var uv_mesh:ArrayMesh=Art._cabin_uv_shell(original_mesh,"roof_uv_diagnostic_v136")
        var old_arrays:Array=original_mesh.surface_get_arrays(0)
        var new_arrays:Array=uv_mesh.surface_get_arrays(0)
        check(original_mesh.get_faces()==uv_mesh.get_faces() and original_mesh.get_faces().size()==228,"all 76 roof triangles identical")
        var old_normals:PackedVector3Array=old_arrays[Mesh.ARRAY_NORMAL]
        var new_normals:PackedVector3Array=new_arrays[Mesh.ARRAY_NORMAL]
        check(old_normals.size()==228 and new_normals.size()==228,"complete roof normal inventory")
        var max_normal_delta:float=0.0
        var max_unit_error:float=0.0
        for vertex in range(mini(old_normals.size(),new_normals.size())):
            max_normal_delta=maxf(max_normal_delta,old_normals[vertex].distance_to(new_normals[vertex]))
            max_unit_error=maxf(max_unit_error,absf(new_normals[vertex].length()-1.0))
        check(max_normal_delta<=0.0002 and max_unit_error<=0.0002,"roof normal roundtrip within encoding tolerance")
        check(new_arrays[Mesh.ARRAY_TEX_UV].size()==228 and new_arrays[Mesh.ARRAY_TANGENT].size()==912,"complete UV and tangent mapping")
        check(shared.albedo_color==original_color and tailored.albedo_color==original_color,"same neutral marine roof tint")
        check(tailored.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and shared.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque material candidates")
        for map in maps:
            check(map.get_size()==Vector2(384,128) and map.get_image().has_mipmaps(),"padded mipmapped roof map")
        var focus:Vector3=body.global_position
        var angles:Array[Vector3]=[Vector3(-0.70,0.65,-0.75),Vector3(0.75,0.70,0.35),Vector3(0.10,1.35,-0.15)]
        for index in range(angles.size()):
            camera.position=focus+angles[index]
            camera.look_at(focus)
            var reference:Image
            for mode in ["baseline","shared_uv","roof_atlas","baseline_restored"]:
                body.mesh=uv_mesh if mode in ["shared_uv","roof_atlas"] else original_mesh
                body.material_override=shared if mode=="shared_uv" else (tailored if mode=="roof_atlas" else original)
                var filename:String="%d_%d_%s.png"%[faction,index,mode]
                var image:Image=await capture(view,folder+"/"+filename)
                if mode=="baseline":
                    reference=image
                var stats:Dictionary=delta(reference,image)
                if mode=="baseline_restored":
                    check(stats["exact"],"exact restoration on same instance")
                elif mode!="baseline":
                    check(stats["over_3"]>0,"actual changed roof finish pixels")
                check(hatch.mesh==hatch_mesh and hatch.global_transform.is_equal_approx(hatch_transform),"existing hatch geometry and placement untouched")
                records.append({"faction":faction,"angle":index,"mode":mode,"file":filename,"stats":stats,"max_normal_delta":max_normal_delta,"max_normal_unit_error":max_unit_error})
            check(original.roughness==original_roughness and original.albedo_color==original_color and body.mesh==original_mesh and body.material_override==original,"original resources and geometry restored")
        model.free()
        await process_frame
    check(records.size()==24,"complete roof finish inventory")
    var report:=FileAccess.open(folder+"/stability.json",FileAccess.WRITE)
    check(report!=null,"stability receipt")
    if report!=null:
        report.store_string(JSON.stringify({"records":records,"scope":"V1.36 roof only, two variants, three angles, baseline/shared padded UV atlas/dedicated roof atlas/restoration; unchanged hatch and geometry, diagnostic only","threshold_rgb":3},"  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 roof finish diagnosis: 24 actual macro rasters, unchanged roof and hatch geometry and six exact restorations")
    quit(0 if failures==0 else 1)
