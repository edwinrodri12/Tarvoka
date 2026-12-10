extends SceneTree

# Exact physical footprint during partial sinking; separate shaded color from geometry.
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
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-v139-sink-mask")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output")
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
    var focus:=Vector3(0,0.65,0)
    camera.position=focus+Vector3(4.3,3.1,-4.3)
    camera.look_at(focus)
    var old_model:Node3D=previous.call("build",0,13)
    var new_model:Node3D=Art.build(0,13)
    view.add_child(old_model)
    view.add_child(new_model)
    check(old_model.get_meta("m03_art_revision")=="1.38" and new_model.get_meta("m03_art_revision")=="1.39","exact revisions")
    var records:Array[Dictionary]=[]
    var phases:Array[float]=[0.25,0.50,0.75]
    for index in range(phases.size()):
        var phase:float=phases[index]
        check(previous.call("set_damage",old_model,4,phase)==true and Art.set_damage(new_model,4,phase),"same actual sinking pose")
        verify_geometry(old_model,new_model)
        var prefix:String="%d_"%index
        old_model.show()
        new_model.hide()
        var original:Image=await capture(view,folder+"/"+prefix+"baseline.png")
        var shape0:Image=await physical_mask(view,old_model,folder+"/"+prefix+"shape_baseline.png")
        var restored0:Image=await capture(view,folder+"/"+prefix+"baseline_restored.png")
        old_model.hide()
        new_model.show()
        var revised:Image=await capture(view,folder+"/"+prefix+"candidate.png")
        var shape1:Image=await physical_mask(view,new_model,folder+"/"+prefix+"shape_candidate.png")
        var restored1:Image=await capture(view,folder+"/"+prefix+"candidate_restored.png")
        var shape:Dictionary=delta(shape0,shape1)
        var old_restore:Dictionary=delta(original,restored0)
        var new_restore:Dictionary=delta(revised,restored1)
        check(shape["exact"],"exact physical mask in partial sink")
        check(old_restore["exact"] and new_restore["exact"],"same-instance override restoration")
        records.append({"phase":phase,"prefix":prefix,"physical":shape,"baseline_restore":old_restore,"candidate_restore":new_restore})
    var file:=FileAccess.open(folder+"/stability.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"records":records,"scope":"V1.38/V1.39 actual phase 0.25, 0.50, 0.75; exact opaque binary physical masks independent of paint"}, "  "))
        file.close()
    view.free()
    if failures==0:
        print("PASS M03 V1.39 partial sink: 18 real rasters, three exact physical silhouettes and six exact restores")
    quit(0 if failures==0 else 1)
