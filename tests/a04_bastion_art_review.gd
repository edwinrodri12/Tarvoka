extends "res://tests/test_m03_bastion_comparison.gd"
# Reuse the established neutral light, projected geometry framing and
# Bastion V25 stage stack. This test does not modify the reference art.
const DroneArt=preload("res://scripts/ui/A04CombatDroneV1.gd")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A04 BASTION REVIEW: "+label)

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a04-v1/bastion")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"comparison folder")
    var view:=SubViewport.new()
    view.size=Vector2i(1000,750)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#253743")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#d6e5ef")
    environment.ambient_light_energy=0.76
    var world:=WorldEnvironment.new()
    world.environment=environment
    view.add_child(world)
    var key:=DirectionalLight3D.new()
    key.light_energy=1.20
    key.rotation_degrees=Vector3(-52,-35,0)
    view.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.light_energy=0.38
    fill.rotation_degrees=Vector3(-22,145,0)
    view.add_child(fill)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.keep_aspect=Camera3D.KEEP_HEIGHT
    view.add_child(cam)
    cam.current=true
    var reference:Node3D=Models.build("apc",0,true,14)
    var drone:Node3D=Models.build("ucav",0,true,13)
    check(reference!=null and reference.get_meta(Bastion.FLAG,false)==true,"actual Bastion V25")
    check(DroneArt.has_model(drone) and drone.get_meta("a04_lod",0)==13,"actual A04 inspection model")
    if failures>0:
        if reference!=null:
            reference.free()
        if drone!=null:
            drone.free()
        view.free()
        quit(1)
        return
    var result:Dictionary={}
    view.add_child(reference)
    check(bastion_stage(reference,0),"reference D0")
    result["bastion_D0"]=await capture(view,cam,reference,"bastion_D0",folder,detail_points(reference),true)
    check(bastion_stage(reference,3),"reference D3")
    result["bastion_D3"]=await capture(view,cam,reference,"bastion_D3",folder,detail_points(reference),true)
    reference.free()
    view.add_child(drone)
    check(DroneArt.pose(drone,"idle",0.0,0),"A04 D0")
    result["a04_D0"]=await capture(view,cam,drone,"a04_D0",folder,detail_points(drone),true)
    check(DroneArt.pose(drone,"idle",0.5,3),"A04 D3")
    result["a04_D3"]=await capture(view,cam,drone,"a04_D3",folder,detail_points(drone),true)
    drone.free()
    for tag in result:
        var row:Dictionary=result[tag]
        check(int(row.get("triangles",0))>0 and int(row.get("visible_meshes",0))>0,"visible geometry "+tag)
        check(row.get("detail_frame",[]).size()==3,"three comparable camera angles "+tag)
        for frame in row.get("detail_frame",[]):
            check(absf(float(frame.get("coverage",0.0))-0.8)<0.001,"equal projected coverage "+tag)
    var report:=FileAccess.open(folder+"/comparison.json",FileAccess.WRITE)
    if report!=null:
        report.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"a04_revision":DroneArt.REVISION,"failures":failures,"artistic_approval":false,"models":result},"  "))
        report.close()
    else:
        check(false,"comparison receipt")
    view.free()
    if failures==0:
        print("PASS A04 BASTION COMPARISON: 12 native frames, identical lighting and 80 percent projected framing; artistic approval pending")
    quit(0 if failures==0 else 1)
