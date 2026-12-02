extends SceneTree

const Art = preload("res://scripts/ui/M07LandingShipV1.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
var failures: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(value: bool, label: String) -> void:
    if not value:
        failures+=1
        push_error("M07: "+label)

func _key(v: Vector3) -> String:
    return "%d,%d,%d"%[roundi(v.x*100000.0),roundi(v.y*100000.0),roundi(v.z*100000.0)]

func check_hull(model: Node3D) -> void:
    var part := model.get_node("Buque/CascoBiselado") as MeshInstance3D
    var faces: PackedVector3Array=part.mesh.get_faces()
    check(faces.size()==92*3,"Expected hull triangles")
    var edges: Dictionary={}
    var volume: float=0.0
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.00001,"Nondegenerate facet")
        volume+=a.dot(b.cross(c))/6.0
        for pair in [[a,b],[b,c],[c,a]]:
            var u: String=_key(pair[0])
            var v: String=_key(pair[1])
            var key: String=u+"|"+v if u<v else v+"|"+u
            var orientation: int=1 if u<v else -1
            var counts: Vector2i=edges.get(key,Vector2i.ZERO)
            edges[key]=counts+Vector2i(1,orientation)
    for counts in edges.values():
        check(counts==Vector2i(2,0),"Closed consistently oriented hull")
    check(volume < -1.0,"Outward clockwise hull volume")
    check(part.get_aabb().size.z>3.0 and part.get_aabb().size.x>1.8,"Broad transport footprint")

func check_variant(faction: int, lod: int) -> int:
    var model: Node3D=Art.build(faction,lod)
    check_hull(model)
    var paint := model.get_node("Buque/BandaFaccion_1") as MeshInstance3D
    var mat := paint.material_override as StandardMaterial3D
    check(mat.albedo_color.is_equal_approx(Style.faction_color(faction) if faction>=0 else Art.STEEL),"Faction paint")
    var ramp := model.get_node("Buque/Rampa") as Node3D
    check(is_equal_approx(ramp.rotation.x,PI*0.5),"Closed ramp")
    check(Art.pose(model,"deploy",0.5),"Ramp midpoint")
    check(is_equal_approx(ramp.rotation.x,PI*0.25),"Midpoint rotation")
    check(Art.pose(model,"deploy",1.0) and is_zero_approx(ramp.rotation.x),"Open ramp")
    check((ramp.transform*Vector3(0,0,-0.68)).z < -2.2,"Ramp extends forward")
    check(not Art.pose(model,"deploy",NAN) and is_zero_approx(ramp.rotation.x),"Invalid phase unchanged")
    check(Art.pose(model,"recover",1.0) and is_equal_approx(ramp.rotation.x,PI*0.5),"Recover ramp")
    check(Art.pose(model,"move",0.25),"Move pose")
    check((model.get_node("Estela") as Node3D).visible,"Visible wake during motion")
    var prop := model.get_node("Buque/Propulsor_1") as Node3D
    check(is_equal_approx(prop.rotation.z,PI*0.5),"Propulsion pose")
    Art.pose(model,"idle",0.0)
    check(not (model.get_node("Estela") as Node3D).visible and is_zero_approx(prop.rotation.z),"Idle reset")
    var triangles: int=0
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part := item as MeshInstance3D
        var surface := part.material_override as StandardMaterial3D
        check(surface!=null and surface.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"Opaque material")
        triangles+=part.mesh.get_faces().size()/3
    model.free()
    return triangles

func _run() -> void:
    for faction in range(-1,8):
        var low: int=check_variant(faction,6)
        var medium: int=check_variant(faction,8)
        var inspection: int=check_variant(faction,13)
        check(low<medium and medium<inspection and inspection<3000,"Ordered bounded triangle budgets")
    var view := SubViewport.new()
    view.size=Vector2i(900,650)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263a48")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.75
    world.environment=env
    view.add_child(world)
    var light := DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera := Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=4.1
    view.add_child(camera)
    camera.current=true
    var model: Node3D=Art.build(0,13)
    view.add_child(model)
    var folder: String=ProjectSettings.globalize_path("res://build/qa/m07-v1")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Capture directory")
    for angle in range(4):
        var yaw: float=PI*0.25+TAU*float(angle)/4.0
        camera.position=Vector3(sin(yaw)*5.0,3.2,cos(yaw)*5.0)
        camera.look_at(Vector3(0,0.65,0))
        Art.pose(model,"idle",0.0)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image: Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty(),"Rendered inspection view")
        if image!=null and not image.is_empty():
            check(image.save_png(folder+"/m07_view_%d.png"%angle)==OK,"Saved view")
    camera.position=Vector3(3.7,3.2,-5.0)
    camera.look_at(Vector3(0,0.5,-0.2))
    for phase in [0.5,1.0]:
        Art.pose(model,"deploy",phase)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image: Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty(),"Rendered ramp")
        if image!=null and not image.is_empty():
            check(image.save_png(folder+"/m07_ramp_%d.png"%roundi(phase*100.0))==OK,"Saved ramp")
    view.queue_free()
    if failures==0:
        print("PASS M07 V1.0: 27 variants and six rendered views")
    quit(0 if failures==0 else 1)
