extends SceneTree
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Frame=preload("res://scripts/ui/M03StudioFrameV1.gd")
const Controls=preload("res://scripts/ui/M03StudioControlsV1.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 frame: "+label)

func _run()->void:
    var view:=SubViewport.new()
    view.size=Vector2i(1280,720)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var cam:=Camera3D.new()
    view.add_child(cam)
    cam.current=true
    var model:Node3D=Art.build(0,13)
    view.add_child(model)
    var points:PackedVector3Array=Frame.capture_new_model(model)
    check(points.size()>100,"actual envelope includes animation and damage")
    check(int(model.get_meta("m03_damage"))==0 and not (model.get_node("Estela") as Node3D).visible,"capture restores healthy pose")
    var panel:Control=Controls.new()
    root.add_child(panel)
    panel.set_process(false)
    check(panel.attach_model(model),"actual host model and controls")
    for dimensions in [Vector2i(1280,720),Vector2i(844,390),Vector2i(390,844)]:
        view.size=dimensions
        await process_frame
        for aspect in [Camera3D.KEEP_HEIGHT,Camera3D.KEEP_WIDTH]:
            cam.keep_aspect=aspect
            for yaw in [0.0,90.0,180.0,270.0]:
                model.rotation_degrees.y=yaw
                check(Frame.fit(cam,model,view,points),"fit supported viewport")
                var rect:Rect2=Frame.projected(cam,model,points)
                var ratio:float=float(dimensions.x)/float(dimensions.y)
                var h:float=cam.size/ratio if aspect==Camera3D.KEEP_WIDTH else cam.size
                var w:float=h*ratio
                check(rect.size.x/w<=0.841 and rect.size.y/h<=0.761,"envelope fits actual aspect")
                check(rect.get_center().length()<0.001,"envelope centered")
                var before:Transform3D=cam.global_transform
                var size:float=cam.size
                panel.select_damage(4)
                check(Frame.capture_new_model(model).is_empty(),"do not measure damaged or sinking model")
                check(Frame.fit(cam,model,view,points),"stable fit during sinking")
                check(before.is_equal_approx(cam.global_transform) and is_equal_approx(size,cam.size),"D4 does not move camera")
                panel.select_damage(0)
                check(Frame.fit(cam,model,view,points,1.5) and is_equal_approx(cam.size,size/1.5),"explicit zoom respected")
    var saved:Transform3D=cam.global_transform
    var bad:PackedVector3Array=PackedVector3Array([Vector3(NAN,0,0)])
    check(not Frame.fit(cam,model,view,bad) and saved.is_equal_approx(cam.global_transform),"invalid envelope rejected without camera mutation")
    cam.projection=Camera3D.PROJECTION_PERSPECTIVE
    var previous_size:float=cam.size
    var degenerate:PackedVector3Array=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
    check(not Frame.fit(cam,model,view,degenerate),"degenerate finite envelope rejected")
    check(saved.is_equal_approx(cam.global_transform) and cam.projection==Camera3D.PROJECTION_PERSPECTIVE and cam.size==previous_size,"invalid fit leaves shared transform projection and size intact")
    var other:=SubViewport.new()
    root.add_child(other)
    var foreign:=Camera3D.new()
    other.add_child(foreign)
    check(not Frame.fit(foreign,model,view,points),"camera outside host viewport rejected")
    other.free()
    check(not Frame.fit(cam,model,view,points,NAN),"invalid zoom rejected")
    check(saved.is_equal_approx(cam.global_transform) and cam.projection==Camera3D.PROJECTION_PERSPECTIVE,"invalid zoom leaves shared camera intact")
    var detached:=Camera3D.new()
    check(Frame.projected(detached,model,points).has_area()==false,"detached camera rejected")
    detached.free()
    panel.detach_model()
    panel.free()
    view.free()
    if failures==0:
        print("PASS M03 shared-camera helper: three viewport shapes, two aspect modes, four angles, stable D4 and zoom")
    quit(0 if failures==0 else 1)
