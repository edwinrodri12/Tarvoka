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

func capture_inspection(view:SubViewport,folder:String,label:String,save:bool=true)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==view.size,"actual inspection framebuffer "+label)
    if image==null or image.is_empty():
        return
    var background:Color=image.get_pixel(0,0)
    var foreground:int=0
    var clipped:bool=false
    var opaque:bool=true
    for y in range(0,image.get_height(),4):
        for x in range(0,image.get_width(),4):
            var pixel:Color=image.get_pixel(x,y)
            opaque=opaque and pixel.a>0.99
            if absf(pixel.r-background.r)+absf(pixel.g-background.g)+absf(pixel.b-background.b)>0.06:
                foreground+=1
                if x<8 or y<8 or x>=image.get_width()-8 or y>=image.get_height()-8:
                    clipped=true
    check(opaque and foreground>150 and not clipped,"opaque framed inspection raster "+label)
    if save:
        check(image.save_png(folder+"/"+label+".png")==OK,"saved inspection raster "+label)

func impact_pixels(view:SubViewport)->Image:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    return view.get_texture().get_image()

func changed_pixels(a:Image,b:Image)->int:
    if a==null or b==null or a.get_size()!=b.get_size():
        return -1
    var n:int=0
    for y in range(0,a.get_height(),2):
        for x in range(0,a.get_width(),2):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            if maxf(absf(p.r-q.r),maxf(absf(p.g-q.g),absf(p.b-q.b)))>0.012:
                n+=1
    return n

func _run()->void:
    var view:=SubViewport.new()
    view.size=Vector2i(1280,720)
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
    view.add_child(cam)
    cam.current=true
    cam.near=0.05
    cam.far=4000.0
    var model:Node3D=Art.build(0,13,true)
    check(int(model.get_meta("m03_static_batch_replaced",0))-int(model.get_meta("m03_static_batch_created",0))>=20,"frame uses actual compact host model")
    view.add_child(model)
    var legacy:PackedVector3Array=Frame.capture_new_model(model,false)
    var points:PackedVector3Array=Frame.capture_new_model(model)
    print("M03 FRAME POINTS: legacy=",legacy.size()," precise=",points.size())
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
                check(cam.far==20.0 and is_equal_approx(cam.near,0.05),"scoped preview depth range")
                var depth_transform:Transform3D=cam.global_transform.affine_inverse()*model.global_transform
                for point in points:
                    var depth:float=-(depth_transform*point).z
                    check(depth>cam.near and depth<cam.far,"actual animation envelope inside depth planes")
                var rect:Rect2=Frame.projected(cam,model,points)
                var ratio:float=float(dimensions.x)/float(dimensions.y)
                var h:float=cam.size/ratio if aspect==Camera3D.KEEP_WIDTH else cam.size
                var w:float=h*ratio
                check(rect.size.x/w<=0.901 and rect.size.y/h<=0.841,"envelope fits actual aspect")
                check(rect.get_center().length()<0.001,"envelope centered")
                var before:Transform3D=cam.global_transform
                var size:float=cam.size
                panel.select_damage(4)
                check(Frame.capture_new_model(model).is_empty(),"do not measure damaged or sinking model")
                check(Frame.fit(cam,model,view,points),"stable fit during sinking")
                check(before.is_equal_approx(cam.global_transform) and is_equal_approx(size,cam.size),"D4 does not move camera")
                panel.select_damage(0)
                check(Frame.fit(cam,model,view,points,1.5) and is_equal_approx(cam.size,size/1.5),"explicit zoom respected")
    # Exact default yaw from the existing shared UnitArtStudioWeb host.
    # The old +X camera had only ~0.12 of the length projected horizontally.
    # Preserve a clear flank while still seeing the bow, for both viewports.
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-inspection-angle")
    var improved:int=0
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"inspection evidence folder")
    for dimensions in [Vector2i(1280,720),Vector2i(844,390)]:
        view.size=dimensions
        await process_frame
        cam.keep_aspect=Camera3D.KEEP_HEIGHT
        model.rotation_degrees.y=-32.0
        panel.select_damage(0)
        check(Frame.fit(cam,model,view,legacy),"legacy comparison fit")
        var old_size:float=cam.size
        check(Frame.fit(cam,model,view,points),"fit default host angle")
        print("M03 FRAME SIZE ",dimensions,": legacy=",old_size," precise=",cam.size)
        check(cam.size<=old_size*1.01,"precise framing does not enlarge default camera envelope")
        improved+=1 if cam.size<old_size*0.98 else 0
        var local:Transform3D=cam.global_transform.affine_inverse()*model.global_transform
        var axis:Vector3=local.basis.z.normalized()
        check(absf(axis.x)>0.80 and absf(axis.x)<0.97 and absf(axis.z)>0.25,"visible longitudinal profile and bow")
        var fixed:Transform3D=cam.global_transform
        var fixed_size:float=cam.size
        await capture_inspection(view,folder,"%d-D0"%dimensions.x)
        panel.select_damage(3)
        check(Frame.fit(cam,model,view,points) and fixed.is_equal_approx(cam.global_transform) and is_equal_approx(fixed_size,cam.size),"damage retains inspection angle and scale")
        await capture_inspection(view,folder,"%d-D3"%dimensions.x)
        # Intermediate animation phases not used to build the envelope.
        for phase in [0.13,0.37,0.63,0.87]:
            Art.animate_damage(model,phase)
            await capture_inspection(view,folder,"damage-between",false)
        panel.select_damage(0)
        for phase in [0.13,0.37,0.63,0.87]:
            Art.pose(model,"move",phase)
            await capture_inspection(view,folder,"move-between",false)
        Art.pose(model,"idle",0.0)
        for phase in [0.19,0.31]:
            Art.pose(model,"attack",phase)
            await capture_inspection(view,folder,"attack-between",false)
        Art.pose(model,"idle",0.0)
        for phase in [0.17,0.39,0.68,0.88]:
            Art.pose_impact(model,"explosive",phase)
            await capture_inspection(view,folder,"explosion-between",false)
        Art.set_damage(model,0)
    check(improved>0,"actual tighter default camera in at least one viewport")
    # Real rendered impact pixels, not just visibility booleans. Test both
    # opposing flanks and the exact two shared Studio viewport sizes.
    var impact_folder:String=ProjectSettings.globalize_path("res://build/qa/m03-impact-preview")
    check(DirAccess.make_dir_recursive_absolute(impact_folder)==OK,"visible-side impact evidence folder")
    var hit:Node3D=model.get_node("Buque/Impacto")
    for dimensions in [Vector2i(1280,720),Vector2i(844,390)]:
        view.size=dimensions
        await process_frame
        for yaw in [-32.0,148.0]:
            model.rotation_degrees.y=yaw
            panel.select_damage(0)
            check(Frame.fit(cam,model,view,points),"visible-side camera fits")
            var expected:int=-1 if yaw<0.0 else 1
            check(Frame.preview_impact_side(model,cam)==expected,"actual camera-facing flank")
            var clean:Image=await impact_pixels(view)
            panel.play_impact("bullet")
            panel._process(0.18)
            check(signf(hit.position.x)==float(expected) and hit.visible,"bullet placed on visible side")
            var bullet:Image=await impact_pixels(view)
            var delta:int=changed_pixels(clean,bullet)
            print("M03 VISIBLE IMPACT ",dimensions," yaw=",yaw," side=",expected," changed_samples=",delta)
            check(delta>8,"visible-side bullet changes actual framebuffer")
            check(bullet.save_png(impact_folder+"/%d-%d-bullet.png"%[dimensions.x,int(yaw)])==OK,"save visible-side bullet raster")
            panel.stop()
            var repaired:Image=await impact_pixels(view)
            check(clean.get_data()==repaired.get_data() and hit.position.x>0.0 and is_zero_approx(hit.rotation.y),"preview stop restores exact healthy raster and tactical anchor")
            panel.play_impact("explosive")
            panel._process(0.25)
            var blast:Image=await impact_pixels(view)
            check(changed_pixels(clean,blast)>8 and changed_pixels(bullet,blast)>8,"visible-side explosion distinct from bullet")
            check(blast.save_png(impact_folder+"/%d-%d-explosive.png"%[dimensions.x,int(yaw)])==OK,"save visible-side blast raster")
            panel.stop()
            check(Frame.fit(cam,model,view,points),"both impact anchors fit camera")
    if failures==0:
        print("PASS M03 visible-side impact: both flanks, two viewport sizes, eight real effect rasters and exact restoration")
    if failures==0:
        print("PASS M03 precise frame: actual physical vertices, conservative FX envelope, 28 intermediate action rasters")
        print("PASS M03 default host yaw: longitudinal profile, bow, four actual inspection rasters")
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
    check(cam.far==20.0,"lease remains with outgoing live model")
    var incoming:Node3D=Art.build(1,13,true)
    view.add_child(incoming)
    check(Frame.fit(cam,incoming,view,points) and cam.far==20.0,"incoming M03 inherits original lease")
    model.free()
    check(cam.far==20.0,"old model exit cannot restore incoming camera")
    check(not Frame.fit(cam,incoming,view,bad) and cam.far==20.0,"invalid fit preserves active depth lease")
    incoming.free()
    check(cam.far==4000.0 and not cam.has_meta(Frame.DEPTH_LEASE),"final model exit restores original far plane")
    var external:Node3D=Art.build(0,13,true)
    view.add_child(external)
    cam.far=100.0
    check(Frame.fit(cam,external,view,points) and cam.far==20.0,"nondefault host far preserved")
    cam.far=80.0
    external.free()
    check(cam.far==80.0 and not cam.has_meta(Frame.DEPTH_LEASE),"external far update is not overwritten")
    var unsafe:Node3D=Art.build(0,13,true)
    view.add_child(unsafe)
    cam.far=100.0
    check(Frame.fit(cam,unsafe,view,points) and cam.far==20.0,"valid scoped lease")
    var large:=PackedVector3Array([Vector3(-20,-20,-20),Vector3(20,20,20)])
    check(Frame.fit(cam,unsafe,view,large) and cam.far==100.0,"oversized envelope falls back without clipping")
    check(Frame.fit(cam,unsafe,view,points) and cam.far==20.0,"normal envelope reacquires depth lease")
    Frame.release_depth(cam)
    check(cam.far==100.0,"explicit host release restores original range")
    unsafe.free()
    var other_model:=Node3D.new()
    view.add_child(other_model)
    check(Frame.fit(cam,other_model,view,points) and cam.far==100.0,"non-M03 fit does not take depth lease")
    other_model.free()
    if failures==0:
        print("PASS M03 depth lease: animation envelope, replacement, exit, external override and oversized fallback")
    view.free()
    if failures==0:
        print("PASS M03 shared-camera helper: three viewport shapes, two aspect modes, four angles, stable D4 and zoom")
    quit(0 if failures==0 else 1)
