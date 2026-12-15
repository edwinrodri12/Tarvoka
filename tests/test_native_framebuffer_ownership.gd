extends SceneTree
# The physical display and target must never outlive their input ownership.
const Framebuffer=preload("res://scripts/ui/NativeFramebuffer3D.gd")
var checks:=0
var failures:=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("Framebuffer ownership: "+label)

func _run() -> void:
    root.size=Vector2i(1280,720)
    var layout:=Control.new()
    root.add_child(layout)
    var holder:=SubViewportContainer.new()
    holder.stretch=true
    layout.add_child(holder)
    holder.size=Vector2(640,360)
    var target:=SubViewport.new()
    holder.add_child(target)
    var camera:=Camera3D.new()
    target.add_child(camera)
    camera.make_current()
    var foreign:=Control.new()
    layout.add_child(foreign)
    var second:=SubViewportContainer.new()
    second.stretch=true
    foreign.add_child(second)
    second.size=Vector2(320,180)
    var other:=SubViewport.new()
    second.add_child(other)
    var other_camera:=Camera3D.new()
    other.add_child(other_camera)
    other_camera.make_current()
    await process_frame
    var renderer=Framebuffer.new()
    check(not renderer.enable(holder,other),"foreign target refused at activation")
    check(not renderer.active and other.get_parent()==second,"failed activation preserves foreign owner")
    # Clean the old implementation after its invalid activation so the rest
    # of the regression still runs and measures independent defects.
    if renderer.active:
        renderer.disable(second,other)
    check(renderer.enable(holder,target),"owned target activation")
    check(renderer.ready_for_input(holder,target,camera),"owned mapping ready")
    var display: TextureRect=renderer.surface
    var stable: Vector2i=target.size
    holder.hide()
    renderer.sync(holder,target)
    check(not display.visible and not renderer.ready_for_input(holder,target,camera),"hidden input cannot leave sibling pixels visible")
    check(target.size==stable,"hidden target dimensions retained")
    holder.show()
    renderer.sync(holder,target)
    check(display.visible and renderer.ready_for_input(holder,target,camera),"shown owner recovers")
    holder.scale=Vector2(0.0,1.0)
    renderer.sync(holder,target)
    check(not display.visible and target.size==stable,"singular display suppressed without resize")
    holder.scale=Vector2.ONE
    renderer.sync(holder,target)
    check(display.visible and renderer.ready_for_input(holder,target,camera),"valid transform restores display")
    renderer.disable(second,other)
    check(renderer.active and target.get_parent()==layout and other.get_parent()==second,"wrong pair cannot disable active owner")
    if not renderer.active:
        target.reparent(holder,false)
        renderer.enable(holder,target)
    target.reparent(foreign,false)
    renderer.sync(holder,target)
    check(not renderer.surface.visible,"transferred target hides old display")
    renderer.disable(holder,target)
    check(not renderer.active and target.get_parent()==foreign,"disable cannot steal transferred target")
    if target.get_parent()!=holder:
        target.reparent(holder,false)
    renderer.enable(holder,target)
    camera.make_current()
    check(renderer.ready_for_input(holder,target,camera),"explicit reentry recovers owner")
    renderer.surface.texture=other.get_texture()
    check(not renderer.ready_for_input(holder,target,camera),"foreign texture rejects input")
    renderer.sync(holder,target)
    check(renderer.ready_for_input(holder,target,camera),"owned texture restored during sync")
    renderer.surface.free()
    check(not renderer.ready_for_input(holder,target,camera),"missing sibling rejects input")
    renderer.sync(holder,target)
    check(renderer.ready_for_input(holder,target,camera),"deleted sibling recreated for exact owner")
    renderer.disable(holder,target)
    check(not renderer.active and target.get_parent()==holder,"normal disable restores optimized ownership")
    check(renderer.ready_for_input(holder,target,camera),"optimized projection remains ready")
    # A freed input holder must not leave an orphan target or prevent a
    # subsequent legitimate board from taking a fresh native session.
    renderer.enable(holder,target)
    holder.free()
    renderer.sync(null,target)
    check(not renderer.active and not is_instance_valid(target),"freed owner retires its orphan native target")
    check(not renderer.surface.visible and renderer.surface.texture==null,"dead owner clears retained texture")
    check(renderer.enable(second,other),"new owner starts after teardown")
    check(renderer.ready_for_input(second,other,other_camera),"new owner has valid mapping")
    other.free()
    renderer.sync(second,null)
    check(not renderer.active and renderer.surface.texture==null,"freed target retires session")
    var replacement:=SubViewport.new()
    second.add_child(replacement)
    var replacement_camera:=Camera3D.new()
    replacement.add_child(replacement_camera)
    replacement_camera.make_current()
    check(renderer.enable(second,replacement),"replacement target starts cleanly")
    check(renderer.ready_for_input(second,replacement,replacement_camera),"replacement target ready")
    replacement_camera.queue_free()
    check(not renderer.ready_for_input(second,replacement,replacement_camera),"queued camera cannot authorize input")
    renderer.disable(second,replacement)
    check(replacement.get_parent()==second,"replacement target returns to owner")
    second.hide()
    check(renderer.enable(second,replacement),"hidden board may prepare native session")
    check(not renderer.surface.visible,"hidden initial activation never exposes stale display")
    second.show()
    check(renderer.sync(second,replacement) and renderer.surface.visible,"first visible synchronization restores display")
    foreign.remove_child(second)
    renderer.sync(second,replacement)
    check(not renderer.surface.visible,"detached original holder suppresses display")
    renderer.disable(second,replacement)
    check(replacement.get_parent()==second,"disable restores still-live detached original holder")
    if replacement.get_parent()!=second:
        replacement.reparent(second,false)
    foreign.add_child(second)
    renderer.enable(second,replacement)
    replacement.reparent(layout,false)
    second.free()
    renderer.sync(null,replacement)
    check(not renderer.active and is_instance_valid(replacement) and replacement.get_parent()==layout,"dead holder cannot free target transferred to different parent")
    layout.free()
    print("FRAMEBUFFER_OWNERSHIP_CONTRACT checks=",checks," failures=",failures)
    quit(0 if failures==0 else 1)
