extends SceneTree

# Render the exact published baseline and the candidate under one camera,
# lighting and pose setup. No second artistic model or simulated image.
const Candidate=preload("res://scripts/ui/A08BomberV1.gd")
const BASELINE="res://tests/_a08_v16_multiview_baseline.gd"
const ANGLES:Dictionary={
    "rear_right":Vector3(4.4,5.0,5.0),
    "front_right":Vector3(4.4,3.5,-5.0),
    "front_left":Vector3(-4.4,3.5,-5.0),
    "rear_left":Vector3(-4.4,3.5,5.0),
    "top":Vector3(0.15,7.0,0.4),
    "underside":Vector3(0.15,-7.0,-0.4)}
var failures:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 multiview: "+label)

func frame(view:SubViewport) -> Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var result:Image=view.get_texture().get_image()
    check(result!=null and not result.is_empty(),"actual framebuffer")
    return result

func _run() -> void:
    var baseline:Script=load(BASELINE)
    if baseline==null or not baseline.can_instantiate():
        push_error("Missing exact baseline")
        quit(1)
        return
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-multiview")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output directory")
    var view:=SubViewport.new()
    view.size=Vector2i(900,650)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#253743")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.76
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=4.45
    view.add_child(camera)
    camera.current=true
    var pairs:int=0
    var restorations:int=0
    for version in ["published","candidate"]:
        var art:Script=baseline if version=="published" else Candidate
        var model:Node3D=art.build(0,13)
        view.add_child(model)
        for label in ANGLES:
            camera.position=ANGLES[label]
            camera.look_at(Vector3.ZERO)
            check(art.pose(model,"idle",0.0,0),"initial intact pose")
            var intact:Image=await frame(view)
            for stage in [2,3]:
                check(art.pose(model,"idle",0.35,stage),"damage stage")
                var img:Image=await frame(view)
                if img!=null and not img.is_empty():
                    check(img.save_png(folder+"/%s_%s_D%d.png"%[version,label,stage])==OK,"save frame")
            pairs+=1
            check(art.pose(model,"idle",0.0,4),"destruction pose")
            await frame(view)
            check(art.pose(model,"idle",0.0,0),"restore intact pose")
            var restored:Image=await frame(view)
            check(intact!=null and restored!=null and intact.get_data()==restored.get_data(),"exact D0 restoration "+version+" "+str(label))
            restorations+=1
        model.free()
        await process_frame
    view.queue_free()
    check(pairs==12 and restorations==12,"complete capture inventory")
    if failures==0:
        print("PASS A08 MULTIVIEW NATIVE: 24 real frames, 12 exact D0 restorations")
    quit(0 if failures==0 else 1)
