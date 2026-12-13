extends SceneTree
# Diagnostic marker on the exact overlap polygons. No production geometry
# changes; regular depth test, double-sided unshaded marker, no shadow.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const SIZE:=Vector2i(900,650)
const FOLDER:="res://build/qa/m03-service-contact-raster/"
var failures:int=0
var hashes:Dictionary={}
var observations:Array[Dictionary]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 service contact raster: "+label)

func marker(ship:Node3D,row:Dictionary)->MeshInstance3D:
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for vertex in row["triangles"]:
        surface.add_vertex(Vector3(float(vertex[0]),float(vertex[1]),float(vertex[2])))
    var mesh:ArrayMesh=surface.commit()
    var mat:=StandardMaterial3D.new()
    mat.albedo_color=Color(1.0,0.0,1.0,1.0)
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    # Intentionally use the normal opaque depth test; no overlay/no-depth.
    var node:=MeshInstance3D.new()
    node.mesh=mesh
    node.material_override=mat
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    ship.add_child(node)
    node.hide()
    return node

func capture(view:SubViewport,label:String)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    if image==null or image.is_empty() or image.get_size()!=SIZE:
        check(false,"actual framebuffer "+label)
        return Image.new()
    image.convert(Image.FORMAT_RGB8)
    var path:String=FOLDER+label+".png"
    check(image.save_png(path)==OK,"save PNG "+label)
    hashes[label+".png"]=FileAccess.get_sha256(path)
    return image

func same(a:Image,b:Image)->bool:
    return not a.is_empty() and not b.is_empty() and a.get_size()==b.get_size() and a.get_data()==b.get_data()

func _run()->void:
    var input:String=FileAccess.get_file_as_string(FOLDER+"markers.json")
    var parsed:Variant=JSON.parse_string(input)
    if not parsed is Dictionary or parsed.get("markers",[]).size()!=2:
        check(false,"two exact marker inputs")
        quit(1)
        return
    var view:=SubViewport.new()
    view.size=SIZE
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
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=1.75
    cam.near=0.03
    cam.far=20.0
    view.add_child(cam)
    cam.current=true
    var model:Node3D=Art.build(0,13)
    view.add_child(model)
    check(str(model.get_meta("m03_art_revision"))=="1.39","actual authored revision")
    var ship:Node3D=model.get_node("Buque")
    var markers:Array[MeshInstance3D]=[]
    for row in parsed["markers"]:
        check(ship.has_node(row["left"]) and ship.has_node(row["right"]),"actual pair paths")
        check(row["triangles"].size()>0 and row["triangles"].size()%3==0,"actual contact triangles")
        markers.append(marker(ship,row))
    if failures!=0:
        quit(1)
        return
    var positive_count:int=0
    var focus:=Vector3(0,0.72,0.52)
    # Exterior views from fore/aft and both obliques; include low and high.
    var angles:Array[Vector2]=[Vector2(0,18),Vector2(45,30),Vector2(135,15),Vector2(180,18),Vector2(225,30),Vector2(315,15),Vector2(0,55),Vector2(180,55)]
    for i in range(angles.size()):
        var az:float=deg_to_rad(angles[i].x)
        var el:float=deg_to_rad(angles[i].y)
        var direction:=Vector3(sin(az)*cos(el),sin(el),cos(az)*cos(el))
        cam.position=focus+direction*4.0
        cam.look_at(focus,Vector3.UP)
        for node in markers:
            node.hide()
            node.position=Vector3.ZERO
        var before:Image=await capture(view,"view-%02d-before"%i)
        for node in markers:
            node.show()
        var contact:Image=await capture(view,"view-%02d-contact"%i)
        var equal:bool=same(before,contact)
        # A positive control translates the identical markers outside the
        # cabin to demonstrate they are capable of changing the framebuffer.
        for k in range(markers.size()):
            var row:Dictionary=parsed["markers"][k]
            var side:float=-1.0 if str(row["left"]).ends_with("_-1") else 1.0
            markers[k].position=Vector3(side*0.40,0.12,0.12)
        var positive:Image=await capture(view,"view-%02d-positive"%i)
        var changed:bool=not same(before,positive)
        positive_count+=int(changed)
        check(equal,"contact marker is fully occluded from exterior view %d"%i)
        observations.append({"view":i,"azimuth":angles[i].x,"elevation":angles[i].y,"contact_equal":equal,"positive_changed":changed})
    check(positive_count>=2,"visible positive control in at least two exterior views")
    check(hashes.size()==24,"complete 24 raster inventory")
    var report:=FileAccess.open(FOLDER+"receipt.json",FileAccess.WRITE)
    check(report!=null,"receipt")
    if report!=null:
        report.store_string(JSON.stringify({"revision":"1.39","scope":"exact contact marker, regular opaque depth test, D0 exterior cameras; positive control translated","inventory_sha256":parsed["inventory_sha256"],"frames":hashes,"views":observations,"positive_count":positive_count},"  "))
        report.close()
    if failures==0:
        print("PASS M03 service contact depth: eight identical exterior marker pairs; visible translated positive controls ",positive_count)
    quit(0 if failures==0 else 1)
