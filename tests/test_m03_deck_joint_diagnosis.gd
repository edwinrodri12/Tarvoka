extends "res://tests/test_m03_coplanar_box_audit.gd"

# Reversible mesh-only intervention on an independent V1.34 instance.
# Exact intersections are measured first; nothing is edited in Art.
func bounds(part:MeshInstance3D)->AABB:
    var box:AABB=part.get_aabb()
    box.position+=part.position
    return box

func recess(part:MeshInstance3D,axis:int,expected:float)->void:
    var original:=part.mesh as BoxMesh
    check(original!=null and absf(original.size[axis]-expected)<EPS,"expected deck box dimension")
    if original==null:
        return
    var revised:=original.duplicate() as BoxMesh
    var size:Vector3=original.size
    size[axis]-=0.0004
    revised.size=size
    part.mesh=revised
    check(absf(original.size[axis]-expected)<EPS and revised.get_faces().size()==original.get_faces().size(),"cache unchanged and triangle count preserved")

func positive_contact(a:AABB,b:AABB)->bool:
    for i in range(3):
        if minf(a.end[i],b.end[i])-maxf(a.position[i],b.position[i])<=EPS:
            return false
    return true

func intervene(model:Node3D)->void:
    var deck:Node3D=model.get_node("Buque/AcabadoCubiertaV113")
    for side in [-1,1]:
        var end_bar:MeshInstance3D=deck.get_node("MarcoEscotillaExtremo_%d"%side)
        recess(end_bar,1,0.014)
        for edge in [-1,1]:
            var rail:MeshInstance3D=deck.get_node("MarcoEscotilla_%d"%edge)
            var a:AABB=bounds(end_bar)
            var b:AABB=bounds(rail)
            check(positive_contact(a,b),"hatch frame corners remain physically connected")
            check(absf(a.position.y-b.position.y-0.0002)<EPS and absf(b.end.y-a.end.y-0.0002)<EPS,"hatch end faces recessed without changing footprint")
        var handrail:MeshInstance3D=deck.get_node("PasamanosProa_%d"%side)
        for i in range(2):
            var foot:MeshInstance3D=deck.get_node("PieProa_%d_%d"%[side,i])
            var previous:AABB=bounds(foot)
            recess(foot,0,0.024)
            var a:AABB=bounds(foot)
            var b:AABB=bounds(handrail)
            check(positive_contact(a,b),"handrail post remains physically seated")
            check(absf(a.position.x-b.position.x-0.0002)<EPS and absf(b.end.x-a.end.x-0.0002)<EPS,"post faces recessed")
            check(a.position.y==previous.position.y and a.end.y==previous.end.y and a.position.z==previous.position.z and a.end.z==previous.end.z,"post base and vertical seating unchanged")

func pixels(a:Image,b:Image)->Dictionary:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size() or a.get_format()!=b.get_format():
        return {"exact":false,"changed":-1,"over_3":-1,"max_delta":-1}
    var x:PackedByteArray=a.get_data()
    var y:PackedByteArray=b.get_data()
    var channels:int=4 if a.get_format()==Image.FORMAT_RGBA8 else 3
    var changed:int=0
    var over:int=0
    var maximum:int=0
    for i in range(0,x.size(),channels):
        var delta:int=maxi(absi(int(x[i])-int(y[i])),maxi(absi(int(x[i+1])-int(y[i+1])),absi(int(x[i+2])-int(y[i+2]))))
        changed+=int(delta>0)
        over+=int(delta>3)
        maximum=maxi(maximum,delta)
    return {"exact":x==y,"changed":changed,"over_3":over,"max_delta":maximum}

func capture(view:SubViewport,filename:String)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"real deck framebuffer")
    if image==null or image.is_empty():
        return Image.new()
    check(image.get_format() in [Image.FORMAT_RGB8,Image.FORMAT_RGBA8],"known exact pixel format")
    var colors:Dictionary={}
    for y in range(0,650,7):
        for x in range(0,900,7):
            var c:Color=image.get_pixel(x,y)
            check(c.a>0.99,"opaque deck framebuffer")
            colors[c.to_rgba32()]=true
    check(colors.size()>16,"nonuniform deck render")
    check(image.save_png(filename)==OK,"saved deck evidence")
    return image

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-deck-joint-diagnosis")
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
    camera.near=0.01
    camera.size=0.75
    view.add_child(camera)
    camera.current=true
    var baseline:Node3D=Art.build(0,13)
    var candidate:Node3D=Art.build(0,13)
    view.add_child(baseline)
    view.add_child(candidate)
    var before:Dictionary=audit(baseline)
    intervene(candidate)
    var after:Dictionary=audit(candidate)
    check(before["revision"]=="1.34" and after["revision"]=="1.34","same authored base")
    check(before["pairs"].size()==8 and after["pairs"].is_empty(),"remove all eight audited deck pairs without new ones")
    check(before["axis_aligned_opaque_boxes"]==after["axis_aligned_opaque_boxes"],"same number of visible opaque boxes")
    check(audit(baseline)==before,"unchanged baseline model and cache")
    var records:Array[Dictionary]=[]
    for area in ["bow","stern"]:
        var focus:=Vector3(0,0.51,-1.06) if area=="bow" else Vector3(0,0.48,1.37)
        var z:float=-0.9 if area=="bow" else 0.9
        for side in [-1,1]:
            camera.position=focus+Vector3(float(side)*0.9,0.8,z)
            camera.look_at(focus)
            var prefix:String="%s_%d_"%[area,side]
            baseline.show()
            candidate.hide()
            var first:Image=await capture(view,folder+"/"+prefix+"baseline.png")
            var repeat:Image=await capture(view,folder+"/"+prefix+"same_instance.png")
            var stable:Dictionary=pixels(first,repeat)
            check(stable["exact"],"same-instance deck baseline stable")
            baseline.hide()
            candidate.show()
            var revised:Image=await capture(view,folder+"/"+prefix+"candidate.png")
            records.append({"area":area,"side":side,"steady_state":stable,"intervention":pixels(first,revised)})
    var report:=FileAccess.open(folder+"/diagnosis.json",FileAccess.WRITE)
    check(report!=null,"diagnostic receipt")
    if report!=null:
        report.store_string(JSON.stringify({"before":before,"after":after,"records":records,"purpose":"reversible deck intervention; no production change or artistic approval"},"  "))
        report.close()
    view.free()
    if failures==0:
        print("PASS M03 deck diagnosis: eight candidate pairs removed, physical contacts preserved, twelve actual macro rasters")
    quit(0 if failures==0 else 1)
