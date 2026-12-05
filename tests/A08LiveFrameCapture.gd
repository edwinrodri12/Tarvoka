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
