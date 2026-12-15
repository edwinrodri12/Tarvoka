extends SceneTree
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const Frame=preload("res://scripts/ui/M08StudioFrameV1.gd")
const CameraMath=preload("res://scripts/ui/M07StudioFrameV16.gd")
var failures:int=0

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M08 frame: "+message)

func _initialize()->void:
    call_deferred("run")

func visible_points(model:Node3D)->PackedVector3Array:
    var points:=PackedVector3Array()
    var inverse:Transform3D=model.global_transform.affine_inverse()
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        var xf:Transform3D=inverse*part.global_transform
        for v in part.mesh.get_faces():
            points.append(xf*v)
    for item in model.find_children("*","Sprite3D",true,false):
        var sprite:=item as Sprite3D
        if not sprite.is_visible_in_tree() or sprite.texture==null:
            continue
        var xf:Transform3D=inverse*sprite.global_transform
        var size:Vector2=Vector2(sprite.texture.get_size())*sprite.pixel_size
        var radius:float=size.length()*.5*maxf(xf.basis.x.length(),maxf(xf.basis.y.length(),xf.basis.z.length()))
        for x in [-1,1]:
            for y in [-1,1]:
                for z in [-1,1]:
                    points.append(xf.origin+Vector3(x,y,z)*radius)
    return points

func check_inside(camera:Camera3D,model:Node3D,view:SubViewport,points:PackedVector3Array,label:String)->void:
    var local:Transform3D=camera.global_transform.affine_inverse()*model.global_transform
    var rect:Rect2=CameraMath.projected(local,points)
    var aspect:float=float(view.size.x)/float(view.size.y)
    var height:float=camera.size/aspect if camera.keep_aspect==Camera3D.KEEP_WIDTH else camera.size
    var half:=Vector2(height*aspect,height)*.5
    check(rect.position.x>=-half.x-.0001 and rect.end.x<=half.x+.0001 and rect.position.y>=-half.y-.0001 and rect.end.y<=half.y+.0001,"visible geometry fits "+label)
    var depths:Vector2=CameraMath.depth_interval(camera.global_transform,model.global_transform,points)
    check(depths.x>camera.near and depths.y<camera.far,"depth fits "+label)

func run()->void:
    var view:=SubViewport.new()
    view.size=Vector2i(1000,750)
    view.own_world_3d=true
    root.add_child(view)
    var cam:=Camera3D.new()
    cam.near=.05
    cam.far=20.0
    view.add_child(cam)
    cam.current=true
    var fits:int=0
    var poses:int=0
    for lod in [6,8,13]:
        var model:Node3D=Art.build(0,lod)
        view.add_child(model)
        var wake:Node3D=model.get_node("Estela")
        var foam:MeshInstance3D=wake.get_node("Espuma_1") as MeshInstance3D
        var mesh:Mesh=foam.mesh
        var before:AABB=mesh.get_aabb()
        check(not Frame.align_wake_to_water(model,NAN),"reject invalid water height")
        check(Frame.align_wake_to_water(model,.035),"align foam to shared water")
        check(Frame.align_wake_to_water(model,.035),"idempotent alignment")
        check(foam.mesh==mesh and mesh.get_aabb()==before and wake.transform.is_equal_approx(Transform3D.IDENTITY),"mesh and wake pivot preserved")
        check(is_equal_approx(foam.position.y+before.position.y,.047),"foam clears studio sea")
        var envelope:PackedVector3Array=Frame.capture_new_model(model)
        check(envelope.size()>100,"physical envelope "+str(lod))
        check(int(model.get_meta("m08_damage"))==0 and not model.get_node("Estela").visible and not model.get_node("Buque/Impacto").visible,"capture is nonmutating")
        for dims in [Vector2i(1280,720),Vector2i(844,390),Vector2i(390,844)]:
            view.size=dims
            await process_frame
            for aspect in [Camera3D.KEEP_HEIGHT,Camera3D.KEEP_WIDTH]:
                cam.keep_aspect=aspect
                for yaw in [-32.0,45.0,148.0,270.0]:
                    model.rotation_degrees.y=yaw
                    check(Frame.fit(cam,model,view,envelope),"fit shared camera")
                    fits+=1
                    check_inside(cam,model,view,envelope,"full envelope")
                    var fixed:Transform3D=cam.global_transform
                    var fixed_size:float=cam.size
                    for phase in [.13,.37,.63,.87]:
                        Art.set_damage(model,0)
                        Art.pose(model,"move",phase)
                        check(is_equal_approx(foam.position.y+before.position.y,.047),"aligned foam survives motion/reset")
                        check_inside(cam,model,view,visible_points(model),"navigation")
                        Art.pose(model,"scan",phase)
                        check_inside(cam,model,view,visible_points(model),"sensor")
                        Art.set_damage(model,3)
                        Art.animate_damage(model,phase)
                        Art.pose_impact(model,phase)
                        check_inside(cam,model,view,visible_points(model),"damage and impact")
                        poses+=3
                    check(Frame.capture_new_model(model).is_empty(),"reject active damage capture")
                    Art.set_damage(model,4,.5)
                    check(Frame.fit(cam,model,view,envelope) and fixed.is_equal_approx(cam.global_transform) and is_equal_approx(fixed_size,cam.size),"no camera jump during sinking")
                    Art.set_damage(model,0)
                    check(not Frame.fit(cam,model,view,PackedVector3Array()) and not Frame.fit(cam,model,view,envelope,NAN),"reject invalid framing")
                    check(fixed.is_equal_approx(cam.global_transform) and is_equal_approx(fixed_size,cam.size),"invalid fit leaves camera untouched")
        model.free()
    view.free()
    if failures==0:
        print("PASS M08 frame: ",fits," shared camera fits and ",poses," actual intermediate poses")
    quit(0 if failures==0 else 1)
