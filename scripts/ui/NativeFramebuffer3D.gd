extends RefCounted
class_name TarvokaNativeFramebuffer3D

# A dedicated physical-pixel framebuffer for the high-quality profile.
# The ordinary holder remains the exact logical GUI/input rectangle, while
# a sibling TextureRect displays the SubViewport at the actual screen size.
# No changes to game state, camera math, touch authority or UI scale.
const HIGH_CAP := Vector2i(2560,1440)
var surface: TextureRect
var active := false

static func fit_pixels(extent: Vector2, cap: Vector2i = HIGH_CAP) -> Vector2i:
    if extent.x<=0.0 or extent.y<=0.0:
        return Vector2i(2,2)
    var factor: float = minf(1.0,minf(float(cap.x)/extent.x,float(cap.y)/extent.y))
    return Vector2i(maxi(2,floori(extent.x*factor+0.001)),
        maxi(2,floori(extent.y*factor+0.001)))

static func physical_extent(holder: Control) -> Vector2:
    # Godot 4.3's documented local->viewport->screen transform chain.
    # CanvasItem.get_screen_transform() alone has different behavior for
    # embedded windows, which can omit the content scale. Translation is
    # irrelevant here; we only need the two physical pixel spans.
    var screen: Transform2D = holder.get_viewport().get_screen_transform()*holder.get_global_transform_with_canvas()
    return Vector2((screen.x*holder.size.x).length(),
        (screen.y*holder.size.y).length())

func enable(holder: SubViewportContainer, viewport: SubViewport) -> void:
    if active:
        sync(holder,viewport)
        return
    var parent: Node = holder.get_parent()
    if surface==null:
        surface = TextureRect.new()
        surface.name = "Framebuffer3DNativo"
        surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        surface.stretch_mode = TextureRect.STRETCH_SCALE
        surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
        surface.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
        parent.add_child(surface)
        parent.move_child(surface,holder.get_index())
    # A stretched SubViewportContainer owns its child's size. Move the
    # render target out of that container before setting physical pixels.
    # The still-present holder receives exactly the same gestures as before.
    var previous_update := viewport.render_target_update_mode
    if viewport.get_parent()==holder:
        viewport.reparent(parent,false)
    # A parked holder is deliberately non-stretched. Restore its normal
    # policy only after the native framebuffer has left the container.
    holder.stretch = true
    surface.texture = viewport.get_texture()
    surface.show()
    active = true
    sync(holder,viewport)
    viewport.render_target_update_mode = previous_update

func sync(holder: SubViewportContainer, viewport: SubViewport) -> void:
    if not active or not is_instance_valid(surface):
        return
    # Resize only if layout actually changed; the common per-frame path
    # does not trigger Control's size/position setters or reallocate a GPU
    # texture while the window is minimized or awaiting its first layout.
    if holder.size.x<=0.0 or holder.size.y<=0.0:
        return
    if surface.position!=holder.position:
        surface.position = holder.position
    if surface.size!=holder.size:
        surface.size = holder.size
    var wanted: Vector2i = fit_pixels(physical_extent(holder))
    if viewport.size!=wanted:
        viewport.size = wanted

func disable(holder: SubViewportContainer, viewport: SubViewport, park: bool = false) -> void:
    # Restore one size owner in low quality. When leaving 3D altogether,
    # park the target at 2x2 with no MSAA instead of retaining a full-screen
    # color/depth allocation while the player uses 2D or the command menu.
    var previous_update := viewport.render_target_update_mode
    if park:
        viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    active = false
    if is_instance_valid(surface):
        surface.hide()
        surface.texture = null
    holder.stretch = not park
    if viewport.get_parent()!=holder:
        viewport.reparent(holder,false)
    if park:
        viewport.msaa_3d = Viewport.MSAA_DISABLED
        if viewport.size!=Vector2i(2,2):
            viewport.size = Vector2i(2,2)
        viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    else:
        viewport.render_target_update_mode = previous_update
