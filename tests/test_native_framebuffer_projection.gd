extends SceneTree
# Independent engine-level test for the exact shared render helper.
# No gameplay, device FPS or Android visual acceptance is implied.
const Framebuffer = preload("res://scripts/ui/NativeFramebuffer3D.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        push_error("Framebuffer: " + label)

func settle() -> void:
    for i in range(4):
        await process_frame

func _run() -> void:
    root.content_scale_size = Vector2i(1520,720)
    root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
    root.size = Vector2i(2280,1080)
    var layout := Control.new()
    root.add_child(layout)
    layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var holder := SubViewportContainer.new()
    holder.stretch = true
    layout.add_child(holder)
    holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var target := SubViewport.new()
    target.own_world_3d = true
    holder.add_child(target)
    var camera := Camera3D.new()
    target.add_child(camera)
    camera.make_current()
    await settle()
    check(Framebuffer.projection_ready(holder,target,camera),"initial camera")
    check(not Framebuffer.projection_ready(null,null,null),"missing nodes")
    for extent in [Vector2.ZERO,Vector2(1,720),Vector2(720,1),Vector2(NAN,720),Vector2(720,INF)]:
        check(not Framebuffer.valid_logical_extent(extent),"invalid extent "+str(extent))
    check(Framebuffer.fit_pixels(Vector2(3840,2160))==Vector2i(2560,1440),"4K cap")
    check(Framebuffer.fit_pixels(Vector2(3000,1000))==Vector2i(2560,853),"wide cap")
    var logical: Vector2 = root.get_visible_rect().size
    var physical: Vector2i = root.size
    var renderer = Framebuffer.new()
    renderer.enable(holder,target)
    check(renderer.active and target.get_parent()==layout,"native ownership")
    check(Framebuffer.projection_ready(holder,target,camera),"camera retained after reparent")
    check(target.size==Framebuffer.fit_pixels(Vector2(physical)),"physical dimensions")
    check(renderer.surface.size.is_equal_approx(holder.size),"display/input alignment")
    check(renderer.surface.mouse_filter==Control.MOUSE_FILTER_IGNORE,"no input interception")
    var alternate := Camera3D.new()
    target.add_child(alternate)
    alternate.make_current()
    check(not Framebuffer.projection_ready(holder,target,camera),"inactive camera rejected")
    camera.make_current()
    alternate.free()
    check(Framebuffer.projection_ready(holder,target,camera),"camera recovery")
    holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    holder.position = logical*0.125
    holder.size = logical*0.5
    await settle()
    renderer.sync(holder,target)
    check(target.size==Framebuffer.fit_pixels(Vector2(physical)*0.5),"half logical extent")
    check(renderer.surface.position.is_equal_approx(holder.position),"aligned offset")
    var old_target: Vector2i = target.size
    var old_size: Vector2 = renderer.surface.size
    var old_position: Vector2 = renderer.surface.position
    holder.size = Vector2.ONE
    holder.position = Vector2.ZERO
    renderer.sync(holder,target)
    check(not Framebuffer.projection_ready(holder,target,camera),"one-pixel extent rejects input")
    check(target.size==old_target and renderer.surface.size==old_size and renderer.surface.position==old_position,"transient geometry retains last valid framebuffer")
    holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await settle()
    renderer.sync(holder,target)
    check(target.size==Framebuffer.fit_pixels(Vector2(physical)),"recovered dimensions")
    # A positive logical rectangle is not sufficient if the physical
    # transform is singular or the render target belongs to another view.
    holder.scale = Vector2(0.0,1.0)
    check(not Framebuffer.projection_ready(holder,target,camera),"singular holder rejects projection")
    holder.scale = Vector2(0.000001,1.0)
    check(not Framebuffer.projection_ready(holder,target,camera),"subpixel physical surface rejects projection")
    holder.scale = Vector2.ONE
    var foreign := Node.new()
    layout.add_child(foreign)
    target.reparent(foreign,false)
    check(not Framebuffer.projection_ready(holder,target,camera),"foreign target ownership rejects projection")
    target.reparent(layout,false)
    foreign.free()
    camera.make_current()
    holder.hide()
    check(not Framebuffer.projection_ready(holder,target,camera),"hidden input surface rejects projection")
    holder.show()
    renderer.sync(holder,target)
    check(Framebuffer.projection_ready(holder,target,camera),"visible target recovers")
    check(renderer.ready_for_input(holder,target,camera),"synchronized native surface accepts input")
    check(not renderer.sync(holder,target),"unchanged sync does not retire input")
    holder.pivot_offset = holder.size*0.5
    holder.scale = Vector2(0.75,0.5)
    holder.rotation = 0.12
    check(not renderer.ready_for_input(holder,target,camera),"unsynchronized transform rejects input")
    check(renderer.sync(holder,target),"transform change retires gesture")
    check(renderer.ready_for_input(holder,target,camera),"synchronized transform accepts input")
    check(Framebuffer.projection_ready(holder,target,camera),"invertible transformed holder")
    check(renderer.surface.get_global_transform().is_equal_approx(holder.get_global_transform()),"render and input transforms match")
    check(target.size==Framebuffer.fit_pixels(Framebuffer.physical_extent(holder)),"transformed physical dimensions")
    holder.rotation=0.0
    holder.scale=Vector2.ONE
    holder.pivot_offset=Vector2.ZERO
    renderer.sync(holder,target)
    check(renderer.surface.get_global_transform().is_equal_approx(holder.get_global_transform()),"default transform restored")
    target.size=Vector2i(64,64)
    check(not renderer.ready_for_input(holder,target,camera),"stale native pixel target rejects input")
    check(renderer.sync(holder,target) and renderer.ready_for_input(holder,target,camera),"pixel target recovers")
    renderer.surface.hide()
    check(not renderer.ready_for_input(holder,target,camera),"hidden native display rejects input")
    renderer.surface.show()
    check(renderer.ready_for_input(holder,target,camera),"native display restored")
    var surface: TextureRect = renderer.surface
    for cycle in range(4):
        renderer.disable(holder,target)
        check(not renderer.active and target.get_parent()==holder and surface.texture==null,"optimized backend "+str(cycle))
        check(target.get_camera_3d()==camera,"optimized camera "+str(cycle))
        renderer.enable(holder,target)
        check(renderer.active and renderer.surface==surface and target.get_parent()==layout,"native reentry "+str(cycle))
        check(Framebuffer.projection_ready(holder,target,camera) and target.size==Framebuffer.fit_pixels(Vector2(physical)),"native projection "+str(cycle))
    renderer.disable(holder,target)
    check(layout.get_child_count()==2,"no duplicate display surfaces")
    check(renderer.ready_for_input(holder,target,camera),"optimized owned target accepts input")
    layout.free()
    await process_frame
    print("FRAMEBUFFER_CONTRACT checks=",checks," failures=",failures," physical=",physical," logical=",logical," display=",DisplayServer.get_name())
    quit(0 if failures==0 else 1)
