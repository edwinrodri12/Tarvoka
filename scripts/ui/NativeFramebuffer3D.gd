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
    # Includes the root window's content scale (e.g. Android's 1520x720
    # logical canvas on a 2280x1080 display). Translation is irrelevant.
    var screen: Transform2D = holder.get_screen_transform()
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
    var previous_update: int = viewport.render_target_update_mode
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
    surface.position = holder.position
    surface.size = holder.size
    var wanted: Vector2i = fit_pixels(physical_extent(holder))
    if viewport.size!=wanted:
        viewport.size = wanted

func disable(holder: SubViewportContainer, viewport: SubViewport) -> void:
    if not active:
        return
    active = false
    if is_instance_valid(surface):
        surface.hide()
        surface.texture = null
    var previous_update: int = viewport.render_target_update_mode
    if viewport.get_parent()!=holder:
        viewport.reparent(holder,false)
    viewport.render_target_update_mode = previous_update
