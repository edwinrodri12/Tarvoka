extends SceneTree

# Standalone native gate for the future M07 Studio framing integration.
# Existing queued inspection/comparison jobs are left unchanged.
const Art=preload("res://scripts/ui/M07LandingShipV1.gd")
const Finish=preload("res://scripts/ui/M07InspectionFinishV16.gd")
const Frame=preload("res://scripts/ui/M07StudioFrameV16.gd")
var failures:int=0
var cases:Array[Dictionary]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M07 STUDIO FRAME: "+label)

func support(points:PackedVector3Array,direction:Vector3)->float:
    var best:float=-INF
    for p in points:
        best=maxf(best,p.dot(direction))
    return best

func check_sweeps()->void:
    var directions:Array[Vector3]=[Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD,
        Vector3(1,2,3).normalized(),Vector3(-2,3,-1).normalized(),Vector3(4,-1,2).normalized(),Vector3(-1,-2,-3).normalized()]
    for axis in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
        for span in [PI*0.5,TAU]:
            var segments:int=8 if span<TAU else 16
            for p in [Vector3(0.49,0.078,-0.64),Vector3(0.025,0.185,-0.008),Vector3(-0.12,0.2,0.32)]:
                var envelope:PackedVector3Array=Frame.sweep_vertex(p,axis,span,segments)
                check(envelope.size()==segments*2+1,"actual tangent polygon")
                for direction in directions:
                    var limit:float=support(envelope,direction)
                    for i in range(257):
                        var actual:Vector3=Basis(axis,span*float(i)/256.0)*p
                        check(actual.dot(direction)<=limit+0.000002,"continuous rotation within tangent support")
    check(Frame.sweep_vertex(Vector3.ONE,Vector3.ZERO,PI,8).is_empty(),"invalid axis rejected")
    check(Frame.sweep_vertex(Vector3.ONE,Vector3.RIGHT,NAN,8).is_empty(),"nonfinite rotation rejected")

func check_depth_fit()->void:
    var points:=PackedVector3Array([Vector3(-1,-2,-6),Vector3(1,2,-9)])
    var original:Transform3D=Transform3D.IDENTITY
    var bounds:Vector2=Frame.depth_interval(original,original,points)
    check(bounds.is_equal_approx(Vector2(6,9)),"original depth interval")
    var narrowed:Dictionary=Frame.fit_depth(original,original,points,0.1,5.0)
    check(not narrowed.is_empty(),"feasible far-plane correction")
    if not narrowed.is_empty():
        var shifted:Transform3D=narrowed["transform"]
        var interval:Vector2=Frame.depth_interval(shifted,original,points)
        check(interval.x>0.1 and interval.y<5.0 and shifted.origin.z<0.0,"move towards model without far clipping")
        check(Frame.projected(original,points).is_equal_approx(Frame.projected(shifted.affine_inverse(),points)),"depth shift leaves XY framing intact")
    var forward:Dictionary=Frame.fit_depth(original,original,points,8.0,20.0)
    var forward_transform:Transform3D=forward.get("transform",original)
    check(not forward.is_empty() and forward_transform.origin.z>0.0,"move away to respect near plane")
    var untouched:Dictionary=Frame.fit_depth(original,original,points,0.1,20.0)
    check(not untouched.is_empty() and untouched.get("transform")==original,"valid depth keeps exact transform")
    check(Frame.fit_depth(original,original,points,0.1,2.0).is_empty(),"impossible depth lease rejected")
    check(Frame.fit_depth(original,original,points,NAN,20.0).is_empty(),"invalid near plane rejected")
    check(Frame.fit_depth(original,original,points,0.1,INF).is_empty(),"invalid far plane rejected")
    check(Frame.fit_depth(original,original,PackedVector3Array([Vector3(NAN,0,0)]),0.1,20.0).is_empty(),"nonfinite depth geometry rejected")

func snapshot(model:Node3D)->Dictionary:
    var state:Dictionary={"damage":model.get_meta("m07_damage"),"sink":model.get_meta("m07_sink_phase"),"ramp":model.get_meta("m07_ramp_phase")}
    for item in model.find_children("*","Node3D",true,false):
        var part:=item as Node3D
        state[str(model.get_path_to(part))]=[part.transform,part.visible,part.is_visible_in_tree(),part.get_instance_id()]
    return state

func camera_state(camera:Camera3D)->Array:
    return [camera.global_transform,camera.size,camera.projection,camera.near,camera.far,camera.keep_aspect]

func actual_bounds(model:Node3D,camera:Camera3D)->Rect2:
    var inv:Transform3D=camera.global_transform.affine_inverse()
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():
            continue
        var xf:Transform3D=inv*part.global_transform
        for vertex in part.mesh.get_faces():
            var p:Vector3=xf*vertex
            check(p.is_finite() and p.z< -camera.near and p.z> -camera.far,"physical point within camera depth lease")
            lo=lo.min(Vector2(p.x,p.y))
            hi=hi.max(Vector2(p.x,p.y))
    for item in model.find_children("*","Sprite3D",true,false):
        var sprite:=item as Sprite3D
        if sprite.texture==null or not sprite.is_visible_in_tree():
            continue
        # Independent sampled orientation bound for the centered sprite:
        # use actual world basis, all unit directions in its local plane
        # and diagonal sphere bound for camera-facing rotation.
        var xf:Transform3D=inv*sprite.global_transform
        var size:Vector2=Vector2(sprite.texture.get_size())*sprite.pixel_size
        var max_scale:float=0.0
        for latitude in range(9):
            var phi:float=PI*float(latitude)/8.0
            for longitude in range(32):
                var theta:float=TAU*float(longitude)/32.0
                var direction:=Vector3(sin(phi)*cos(theta),cos(phi),sin(phi)*sin(theta))
                max_scale=maxf(max_scale,(xf.basis*direction).length())
        var radius:float=size.length()*0.5*max_scale
        check(-xf.origin.z-radius>camera.near and -xf.origin.z+radius<camera.far,"sprite orientation within depth lease")
        var center:=Vector2(xf.origin.x,xf.origin.y)
        lo=lo.min(center-Vector2.ONE*radius)
        hi=hi.max(center+Vector2.ONE*radius)
    return Rect2(lo,hi-lo)

func assert_frame(model:Node3D,camera:Camera3D,viewport:SubViewport,label:String)->Vector2:
    var aspect:float=float(viewport.size.x)/float(viewport.size.y)
    var height:float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var width:float=height*aspect
    var bounds:Rect2=actual_bounds(model,camera)
    check(bounds.has_area() and bounds.is_finite(),"actual bounds "+label)
    check(bounds.position.x>=-width*0.5-0.001 and bounds.end.x<=width*0.5+0.001 and bounds.position.y>=-height*0.5-0.001 and bounds.end.y<=height*0.5+0.001,"no clipped physical or effect geometry "+label)
    return Vector2(bounds.size.x/width,bounds.size.y/height)

func exercise(model:Node3D,camera:Camera3D,viewport:SubViewport,tag:String)->void:
    var initial:Dictionary=snapshot(model)
    var points:PackedVector3Array=Frame.capture_new_model(model)
    check(points.size()>100 and snapshot(model)==initial,"capture restores complete fresh model "+tag)
    for size in [Vector2i(966,720),Vector2i(530,390),Vector2i(420,720)]:
        viewport.size=size
        for keep in [Camera3D.KEEP_HEIGHT,Camera3D.KEEP_WIDTH]:
            camera.keep_aspect=keep
            check(Frame.fit(camera,model,viewport,points),"actual transactional camera fit "+tag)
            var healthy:Vector2=assert_frame(model,camera,viewport,tag+" D0")
            var state:Array=camera_state(camera)
            check(not Frame.fit(camera,model,viewport,PackedVector3Array()) and camera_state(camera)==state,"empty fit leaves camera unchanged")
            check(not Frame.fit(camera,model,viewport,points,NAN) and camera_state(camera)==state,"nonfinite zoom leaves camera unchanged")
            if size==Vector2i(966,720) and keep==Camera3D.KEEP_HEIGHT:
                var original_far:float=camera.far
                var depths:Vector2=Frame.depth_interval(camera.global_transform,model.global_transform,points)
                camera.far=camera.near+(depths.y-depths.x)+0.5
                check(Frame.fit(camera,model,viewport,points),"actual model fits shortened depth lease")
                var short_depths:Vector2=Frame.depth_interval(camera.global_transform,model.global_transform,points)
                check(short_depths.x>camera.near and short_depths.y<camera.far,"actual envelope inside shortened depth lease")
                assert_frame(model,camera,viewport,tag+" short depth")
                camera.far=camera.near+0.05
                var narrow_state:Array=camera_state(camera)
                check(not Frame.fit(camera,model,viewport,points) and camera_state(camera)==narrow_state,"impossible lease leaves camera unchanged")
                camera.far=original_far
                check(Frame.fit(camera,model,viewport,points) and camera_state(camera)==state,"restored lease reproduces original fit")
            # The full phase sweep targets the two distinct inspection
            # models at both landscape sizes. Lower LOD6/8 use the exact
            # same factory, so avoid repeating their equivalent animations.
            var detailed:bool=tag.ends_with("-13") and size!=Vector2i(420,720) and keep==Camera3D.KEEP_HEIGHT
            if detailed:
                for action in ["move","deploy","recover"]:
                    for i in range(33):
                        check(Art.pose(model,action,float(i)/32.0),"actual pose "+action)
                        assert_frame(model,camera,viewport,tag+" "+action)
                    Art.set_damage(model,0)
                for stage in [2,3]:
                    Art.set_damage(model,stage)
                    for i in range(33):
                        Art.animate_damage(model,float(i)/32.0)
                        assert_frame(model,camera,viewport,tag+" D"+str(stage))
                    Art.set_damage(model,0)
                for side in [-1,1]:
                    for kind in ["bullet","explosive"]:
                        for i in range(33):
                            Art.pose_impact(model,kind,float(i)/32.0,side)
                            assert_frame(model,camera,viewport,tag+" "+kind)
                        Art.set_damage(model,0)
                # A fully sunk hull is intentionally hidden, not enlarged
                # or tracked downwards by the fixed inspection camera.
                Art.set_damage(model,4,1.0)
                check(not (model.get_node("Buque") as Node3D).visible and camera_state(camera)==state,"sinking keeps the same camera")
                Art.set_damage(model,0)
                check(snapshot(model)==initial,"full model restored after phase sweep")
                Art.pose(model,"deploy",0.5)
                var moving:Dictionary=snapshot(model)
                check(Frame.capture_new_model(model).is_empty() and snapshot(model)==moving,"active ramp capture rejected without mutation")
                Art.set_damage(model,0)
            cases.append({"tag":tag,"size":[size.x,size.y],"keep":int(keep),"healthy_coverage":[healthy.x,healthy.y],"envelope_points":points.size(),"phase_sweep":detailed})
            check(camera_state(camera)==state,"animation did not refit shared camera")
    check(snapshot(model)==initial,"model restored after all camera cases")

func _run()->void:
    check_sweeps()
    check_depth_fit()
    var viewport:=SubViewport.new()
    viewport.own_world_3d=true
    viewport.size=Vector2i(966,720)
    root.add_child(viewport)
    var camera:=Camera3D.new()
    viewport.add_child(camera)
    camera.current=true
    for kind in ["baseline","candidate"]:
        for lod in [6,8,13]:
            # Lower LODs are the exact stable factory, but each role can
            # be selected in the existing shared Studio.
            var model:Node3D=Art.build(0,lod) if kind=="baseline" else Finish.build(0,lod)
            viewport.add_child(model)
            model.rotation.y=deg_to_rad(-32.0)
            exercise(model,camera,viewport,kind+"-"+str(lod))
            model.free()
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m07-v16-frame")
    check(DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder)==OK,"report directory")
    var f:=FileAccess.open(folder+"/report.json",FileAccess.WRITE)
    if f!=null:
        f.store_string(JSON.stringify({"cases":cases,"failures":failures,"scope":"actual model geometry and sampled effects; no rendered framebuffer in this diagnostic"},"  "))
        f.close()
    else:
        check(false,"report")
    viewport.free()
    if failures==0:
        print("PASS M07 STUDIO FRAME: continuous rigid sweep, 36 actual camera fits, reversible pose and sampled effect framing")
    quit(0 if failures==0 else 1)
