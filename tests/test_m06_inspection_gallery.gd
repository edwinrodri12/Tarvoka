extends SceneTree
# High resolution inspection evidence from the actual authored M06 rig.
# This is not a different model, a conceptual image, or a production scene.
const Art=preload("res://scripts/ui/M06SubmarineV1.gd")
const OUT:String="res://build/qa/m06-gallery/"
var failures:int=0
var view:SubViewport
var scene:Node3D
var cam:Camera3D
var actor:Node3D
var frames:Dictionary={}
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M06 GALLERY: "+label)
func points()->PackedVector3Array:
    var result:=PackedVector3Array()
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var mesh:=node as MeshInstance3D
        if mesh.mesh==null or not mesh.is_visible_in_tree():
            continue
        for p in mesh.mesh.get_faces():
            result.append(mesh.global_transform*p)
    return result
func fit(direction:Vector3,up:Vector3,vertices:PackedVector3Array)->void:
    check(vertices.size()>0,"actual visible vertices")
    if vertices.is_empty():
        return
    cam.position=direction.normalized()*15.0
    cam.look_at(Vector3.ZERO,up)
    var basis:Basis=cam.global_transform.basis
    var lower:=Vector2(INF,INF)
    var upper:=Vector2(-INF,-INF)
    for p in vertices:
        var q:=Vector2(p.dot(basis.x),p.dot(basis.y))
        lower=lower.min(q)
        upper=upper.max(q)
    var middle:Vector2=(lower+upper)*0.5
    var size:Vector2=upper-lower
    var focus:Vector3=basis.x*middle.x+basis.y*middle.y
    cam.position=focus+direction.normalized()*15.0
    cam.look_at(focus,up)
    var aspect:float=float(view.size.x)/float(view.size.y)
    # 80% projected coverage, keeping shader displacement inside margins.
    cam.size=maxf(size.y,size.x/aspect)*1.25
    check(cam.size>0.0 and is_finite(cam.size),"bounded fitted orthographic size")
func capture(label:String,action:String,phase:float,stage:int)->void:
    check(Art.pose(actor,action,phase,stage),"valid pose "+label)
    var vertices:=points()
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for p in vertices:
        var pixel:Vector2=cam.unproject_position(p)
        lo=lo.min(pixel)
        hi=hi.max(pixel)
    check(lo.x>=view.size.x*0.04 and lo.y>=view.size.y*0.04 and hi.x<=view.size.x*0.96 and hi.y<=view.size.y*0.96,"all geometry inside frame "+label)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==view.size,"actual GPU capture "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(OUT+label+".png")==OK,"save original PNG "+label)
    frames[label+".png"]={"action":action,"phase":phase,"stage":stage,"geometry_pixels":[lo.x,lo.y,hi.x,hi.y],"camera_size":cam.size,"vertices":vertices.size()}
func _run()->void:
    check(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUT)) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output directory")
    view=SubViewport.new()
    view.size=Vector2i(1440,1080)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    view.msaa_3d=Viewport.MSAA_4X
    root.add_child(view)
    scene=Node3D.new()
    view.add_child(scene)
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#293541")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color.WHITE
    env.environment.ambient_light_energy=0.65
    scene.add_child(env)
    for angle in [Vector3(-45,-35,0),Vector3(-35,145,0)]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=angle
        light.light_energy=0.85
        scene.add_child(light)
    cam=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.keep_aspect=Camera3D.KEEP_HEIGHT
    scene.add_child(cam)
    cam.current=true
    actor=Art.build(-1,13)
    check(Art.has_model(actor),"exact M06 authored rig")
    scene.add_child(actor)
    for item in [
        ["front_quarter",Vector3(6,4.5,-7),Vector3.UP],
        ["rear_quarter",Vector3(-6,4.5,7),Vector3.UP],
        ["starboard",Vector3(8,0.6,0),Vector3.UP],
        ["port",Vector3(-8,0.6,0),Vector3.UP],
        ["above",Vector3(0,8,0),Vector3.FORWARD],
        ["underside",Vector3(0,-8,0),Vector3.FORWARD]]:
        Art.pose(actor,"idle",0.0,0)
        fit(item[1],item[2],points())
        await capture(item[0],"idle",0.0,0)
    # Equal camera across the four damage stages, using the union of
    # actual visible geometry, including smoke and fire at a fixed phase.
    var combined:=PackedVector3Array()
    for stage in range(4):
        Art.pose(actor,"idle",0.37,stage)
        combined.append_array(points())
    fit(Vector3(6,4.5,-7),Vector3.UP,combined)
    for stage in range(4):
        await capture("damage_%d"%stage,"idle",0.37,stage)
    for kind in ["move","attack","dive","impact"]:
        Art.pose(actor,kind,0.65,0)
        fit(Vector3(6,4.5,-7),Vector3.UP,points())
        await capture("action_"+kind,kind,0.65,0)
    var file:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"revision":Art.REVISION,"source_commit":OS.get_environment("GITHUB_SHA"),"frames":frames,"failures":failures,"scope":"authored native model, orthographic inspection, not gameplay camera"},"  "))
        file.close()
    view.free()
    if failures==0:
        print("PASS M06 GALLERY: 14 full-frame actual 1440x1080 model images")
    quit(0 if failures==0 else 1)
