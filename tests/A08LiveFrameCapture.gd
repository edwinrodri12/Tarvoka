extends RefCounted
## Capture the actual live tactical SubViewport, never a reconstructed model.
## Caller freezes its real action controller and board before rendering.
static func freeze(view:Control) -> void:
    # advance() may reactivate processing. Freeze before every awaited frame.
    var scene:=view.get("_scene") as Node3D
    if not is_instance_valid(scene):
        return
    for name in ["A08_AccionesBatalla","A08_CrashEffects","A08_ImpactoObjetivo"]:
        var controller:=scene.get_node_or_null(name)
        if controller!=null:
            controller.set_process(false)

static func prepare(view:Control,focus:Vector3,angle:Vector3,zoom:float) -> void:
    freeze(view)
    var holder:=view.get("holder") as SubViewportContainer
    var viewport:=view.get("preview") as SubViewport
    var camera:=view.get("camera") as Camera3D
    holder.stretch=false
    await view.get_tree().process_frame
    await view.get_tree().process_frame
    viewport.size=Vector2i(900,650)
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    camera.size=zoom
    camera.position=focus+angle
    camera.look_at(focus)

static func capture(view:Control,label:String) -> Image:
    freeze(view)
    var viewport:=view.get("preview") as SubViewport
    await view.get_tree().process_frame
    await view.get_tree().process_frame
    await RenderingServer.frame_post_draw
    var img:Image=viewport.get_texture().get_image()
    if img==null or img.is_empty() or img.get_size()!=Vector2i(900,650):
        return null
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-ai-live")
    DirAccess.make_dir_recursive_absolute(folder)
    if img.save_png(folder+"/"+label+".png")!=OK:
        return null
    return img

static func changed(a:Image,b:Image) -> int:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return 0
    var n:int=0
    for y in range(0,a.get_height(),2):
        for x in range(0,a.get_width(),2):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>0.05:
                n+=1
    return n

# Full-resolution RGB8 difference converted to luminance using the
# same fixed-point coefficients and rounding as Pillow convert("L").
# Do not compare the legacy stride-2 RGB sampler to this pixel budget.
static func changed_luma_pixels(a:Image,b:Image) -> int:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return 0
    var n:int=0
    for y in range(a.get_height()):
        for x in range(a.get_width()):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            var r:int=absi(roundi(p.r*255.0)-roundi(q.r*255.0))
            var g:int=absi(roundi(p.g*255.0)-roundi(q.g*255.0))
            var blue:int=absi(roundi(p.b*255.0)-roundi(q.b*255.0))
            var luminance:int=(19595*r+38470*g+7471*blue+32768)>>16
            if luminance>8:
                n+=1
    return n
