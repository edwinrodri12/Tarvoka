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
    if not extent.is_finite() or extent.x<=0.0 or extent.y<=0.0 or cap.x<2 or cap.y<2:
        return Vector2i(2,2)
    var factor: float = minf(1.0,minf(float(cap.x)/extent.x,float(cap.y)/extent.y))
    return Vector2i(maxi(2,floori(extent.x*factor+0.001)),
        maxi(2,floori(extent.y*factor+0.001)))

# Logical coordinates must be usable before resizing, projecting or
# accepting gestures. A transient one-pixel layout is not an input surface.
static func valid_logical_extent(extent: Vector2) -> bool:
    return extent.is_finite() and extent.x>=2.0 and extent.y>=2.0

static func projection_ready(holder: Control, viewport: SubViewport, camera: Camera3D) -> bool:
    return is_instance_valid(holder) and is_instance_valid(viewport) and is_instance_valid(camera) and \
        holder.is_inside_tree() and camera.is_inside_tree() and \
        valid_logical_extent(holder.size) and viewport.size.x>=2 and viewport.size.y>=2 and \
        camera.get_viewport()==viewport and viewport.get_camera_3d()==camera

static func physical_extent(holder: Control) -> Vector2:
    if not is_instance_valid(holder) or not holder.is_inside_tree() or not valid_logical_extent(holder.size):
        return Vector2.ZERO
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
    if not is_instance_valid(holder) or not is_instance_valid(viewport) or not holder.position.is_finite():
        return
    var extent: Vector2 = physical_extent(holder)
    # A transient invalid screen transform (e.g. during surface recreation)
    # must not replace a valid render target or move its display rectangle.
    if not valid_logical_extent(extent):
        return
    if surface.position!=holder.position:
        surface.position = holder.position
    if surface.size!=holder.size:
        surface.size = holder.size
    var wanted: Vector2i = fit_pixels(extent)
    if viewport.size!=wanted:
        viewport.size = wanted

func disable(holder: SubViewportContainer, viewport: SubViewport) -> void:
    if not active:
        return
    active = false
    if is_instance_valid(surface):
        surface.hide()
        surface.texture = null
    var previous_update := viewport.render_target_update_mode
    if viewport.get_parent()!=holder:
        viewport.reparent(holder,false)
    viewport.render_target_update_mode = previous_update
