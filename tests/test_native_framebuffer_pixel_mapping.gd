extends SceneTree
# Real OpenGL pixel check of the shared framebuffer; not full game art or FPS.
const Framebuffer=preload("res://scripts/ui/NativeFramebuffer3D.gd")
var checks:=0
var failures:=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("Framebuffer pixel mapping: "+label)

func settle() -> void:
    for i in range(4):
        await process_frame
        await RenderingServer.frame_post_draw

func marker(parent: Node3D,at: Vector3,color: Color) -> void:
    var mesh:=BoxMesh.new()
    mesh.size=Vector3(0.7,0.7,0.2)
    var material:=StandardMaterial3D.new()
    material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color=color
    var node:=MeshInstance3D.new()
    node.mesh=mesh
    node.material_override=material
    node.position=at
    parent.add_child(node)

func matches(image: Image,at: Vector2,red: bool) -> bool:
    if not at.is_finite():
        return false
    var point:=Vector2i(roundi(at.x),roundi(at.y))
    if not Rect2i(Vector2i.ZERO,image.get_size()).has_point(point):
        return false
    var c:=image.get_pixelv(point)
    return c.r>0.7 and c.g<0.25 and c.b<0.25 if red else c.g>0.7 and c.r<0.25 and c.b<0.25

func verify_pixels(holder: SubViewportContainer,target: SubViewport,camera: Camera3D,renderer: RefCounted,tag: String) -> void:
    await settle()
    check(renderer.ready_for_input(holder,target,camera),tag+" synchronized mapping")
    var native: Image=target.get_texture().get_image()
    var displayed: Image=root.get_texture().get_image()
    check(not native.is_empty() and native.get_size()==target.size,tag+" native image extent")
    check(not displayed.is_empty(),tag+" displayed image available")
    if native.is_empty() or displayed.is_empty():
        return
    var logical: Vector2=root.get_visible_rect().size
    var pixel_scale: Vector2=Vector2(displayed.get_size())/logical
    for i in range(2):
        var world:=Vector3(-1.4,0.8,0.1) if i==0 else Vector3(1.4,-0.8,0.1)
        var pixel: Vector2=camera.unproject_position(world)
        var local: Vector2=pixel*(holder.size/Vector2(target.size))
        var screen: Vector2=(holder.get_global_transform_with_canvas()*local)*pixel_scale
        check(matches(native,pixel,i==0),tag+" target marker "+str(i))
        check(matches(displayed,screen,i==0),tag+" displayed marker "+str(i))
        var recovered: Vector2=holder.get_global_transform_with_canvas().affine_inverse()*(screen/pixel_scale)
        var ray_point: Vector2=recovered*(Vector2(target.size)/holder.size)
        check(ray_point.distance_to(pixel)<0.02,tag+" inverse projection "+str(i))

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("Real OpenGL display required")
        quit(1)
        return
    root.content_scale_size=Vector2i(1520,720)
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
    root.size=Vector2i(2280,1080)
    var layout:=Control.new()
    root.add_child(layout)
    layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var holder:=SubViewportContainer.new()
    holder.stretch=true
    layout.add_child(holder)
    holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    holder.position=Vector2(200,120)
    holder.size=Vector2(1000,480)
    var target:=SubViewport.new()
    target.own_world_3d=true
    target.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    holder.add_child(target)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=5.0
    target.add_child(camera)
    camera.position=Vector3(0,0,10)
    camera.make_current()
    var world:=Node3D.new()
    target.add_child(world)
    marker(world,Vector3(-1.4,0.8,0),Color.RED)
    marker(world,Vector3(1.4,-0.8,0),Color.GREEN)
    var renderer=Framebuffer.new()
    await settle()
    renderer.enable(holder,target)
    await verify_pixels(holder,target,camera,renderer,"native")
    holder.pivot_offset=holder.size*0.5
    holder.scale=Vector2(0.75,0.8)
    holder.rotation=0.16
    check(not renderer.ready_for_input(holder,target,camera),"stale transform blocked")
    renderer.sync(holder,target)
    await verify_pixels(holder,target,camera,renderer,"transformed native")
    holder.rotation=0.0
    holder.scale=Vector2.ONE
    holder.pivot_offset=Vector2.ZERO
    holder.position=Vector2(260,180)
    holder.size=Vector2(800,360)
    renderer.sync(holder,target)
    await verify_pixels(holder,target,camera,renderer,"resized native")
    # Measure actual old screen pixels, not just the visibility property.
    var displayed: Image=root.get_texture().get_image()
    var pixel_scale: Vector2=Vector2(displayed.get_size())/root.get_visible_rect().size
    var markers: Array[Vector2]=[]
    for at in [Vector3(-1.4,0.8,0.1),Vector3(1.4,-0.8,0.1)]:
        var local: Vector2=camera.unproject_position(at)*(holder.size/Vector2(target.size))
        markers.append((holder.get_global_transform_with_canvas()*local)*pixel_scale)
    holder.hide()
    renderer.sync(holder,target)
    await settle()
    displayed=root.get_texture().get_image()
    check(not displayed.is_empty() and not matches(displayed,markers[0],true) and not matches(displayed,markers[1],false),"hidden holder leaves no old marker pixels")
    holder.show()
    renderer.sync(holder,target)
    await verify_pixels(holder,target,camera,renderer,"restored visible native")
    holder.scale=Vector2(0.0,1.0)
    renderer.sync(holder,target)
    await settle()
    displayed=root.get_texture().get_image()
    check(not displayed.is_empty() and not matches(displayed,markers[0],true) and not matches(displayed,markers[1],false),"invalid transform leaves no old marker pixels")
    holder.scale=Vector2.ONE
    renderer.sync(holder,target)
    await verify_pixels(holder,target,camera,renderer,"restored transform native")
    renderer.disable(holder,target)
    holder.stretch_shrink=2
    await verify_pixels(holder,target,camera,renderer,"optimized")
    layout.free()
    print("FRAMEBUFFER_PIXEL_CONTRACT checks=",checks," failures=",failures," display=",DisplayServer.get_name())
    quit(0 if failures==0 else 1)
