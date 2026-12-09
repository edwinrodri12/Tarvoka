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
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-turret-finish-diagnosis")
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
    camera.size=0.58
    var records:Array[Dictionary]=[]
    for faction in [-1,0]:
        var model:Node3D=Art.build(faction,13)
        view.add_child(model)
        check(model.get_meta("m03_art_revision","")=="1.35","exact authored base")
        var turret:Node3D=model.get_node("Buque/TorreProa")
        var body:MeshInstance3D=turret.get_node("Carcasa")
        var original_mesh:=body.mesh as ArrayMesh
        var original:=body.material_override as StandardMaterial3D
        var original_color:Color=original.albedo_color
        var original_roughness:float=original.roughness
        var satin:=original.duplicate() as StandardMaterial3D
        satin.roughness=0.82
        satin.metallic=0.15
        satin.metallic_specular=0.32
        satin.normal_scale=0.22
        var atlas:=original.duplicate() as StandardMaterial3D
        Art._cabin_shell_finish(atlas,true)
        atlas.uv1_triplanar=false
        atlas.uv1_scale=Vector3.ONE
        var uv_mesh:ArrayMesh=Art._cabin_uv_shell(original_mesh,"turret_uv_diagnostic_v135")
        var old_arrays:Array=original_mesh.surface_get_arrays(0)
        var new_arrays:Array=uv_mesh.surface_get_arrays(0)
        check(original_mesh.get_faces()==uv_mesh.get_faces() and original_mesh.get_faces().size()==276,"all 92 turret triangles identical")
        # Godot re-encodes normal vectors when SurfaceTool commits the
        # UV remap. Measure the decoded round-trip error rather than
        # claiming binary identity. Bound it tightly; reject real edits.
        var old_normals:PackedVector3Array=old_arrays[Mesh.ARRAY_NORMAL]
        var new_normals:PackedVector3Array=new_arrays[Mesh.ARRAY_NORMAL]
        check(old_normals.size()==276 and new_normals.size()==276,"full authored normal inventory")
        var max_normal_delta:float=0.0
        var max_unit_error:float=0.0
        for vertex in range(mini(old_normals.size(),new_normals.size())):
            max_normal_delta=maxf(max_normal_delta,old_normals[vertex].distance_to(new_normals[vertex]))
            max_unit_error=maxf(max_unit_error,absf(new_normals[vertex].length()-1.0))
        print("M03 turret UV normal roundtrip faction=",faction," max_delta=",max_normal_delta," max_unit_error=",max_unit_error)
        check(max_normal_delta<=0.0002 and max_unit_error<=0.0002,"authored normal direction retained within encoding precision")
        check(new_arrays[Mesh.ARRAY_TEX_UV].size()==276 and new_arrays[Mesh.ARRAY_TANGENT].size()==1104,"complete UV and tangent mapping")
        check(satin.albedo_color==original_color and atlas.albedo_color==original_color,"same faction tint")
        check(atlas.albedo_texture!=null and atlas.roughness_texture!=null and atlas.normal_texture!=null and atlas.normal_enabled,"existing padded equipment atlas and normal relief")
        check(atlas.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and satin.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque material candidates")
        var focus:Vector3=turret.to_global(Vector3(0,0.12,-0.04))
        var angles:Array[Vector3]=[Vector3(-0.65,0.45,-0.8),Vector3(0.75,0.25,-0.3),Vector3(0.30,1.0,0.45)]
        for index in range(angles.size()):
            camera.position=focus+angles[index]
            camera.look_at(focus)
            var reference:Image
            for mode in ["baseline","satin","uv_atlas","baseline_restored"]:
                body.mesh=uv_mesh if mode=="uv_atlas" else original_mesh
                body.material_override=satin if mode=="satin" else (atlas if mode=="uv_atlas" else original)
                var filename:String="%d_%d_%s.png"%[faction,index,mode]
                var image:Image=await capture(view,folder+"/"+filename)
                if mode=="baseline":
                    reference=image
                var stats:Dictionary=delta(reference,image)
                if mode=="baseline_restored":
                    check(stats["exact"],"exact restoration on same instance")
                elif mode!="baseline":
                    check(stats["over_3"]>0,"actual changed turret finish pixels")
                records.append({"faction":faction,"angle":index,"mode":mode,"file":filename,"stats":stats,"max_normal_delta":max_normal_delta,"max_normal_unit_error":max_unit_error})
            check(original.roughness==original_roughness and original.albedo_color==original_color and body.mesh==original_mesh and body.material_override==original,"original resources and geometry restored")
        model.free()
        await process_frame
    check(records.size()==24,"complete turret finish inventory")
    var report:=FileAccess.open(folder+"/stability.json",FileAccess.WRITE)
    check(report!=null,"stability receipt")
    if report!=null:
        report.store_string(JSON.stringify({"records":records,"scope":"V1.35 turret only, neutral and faction 0, three angles, baseline/satin/existing padded equipment UV atlas/restoration; no production art change","threshold_rgb":3},"  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 turret finish diagnosis: 24 actual macro rasters, unchanged geometry and six exact restorations")
    quit(0 if failures==0 else 1)
