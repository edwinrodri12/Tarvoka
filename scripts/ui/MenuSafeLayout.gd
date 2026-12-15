extends RefCounted

# The eight opaque native menus are PanelContainers. Their root remains
# full viewport, and the original opaque style is preserved. Only the content
# margins are extended by the actual logical excluded region. Unlike moving
# the entire screen, this does not reveal the underlying battle or reroute input.
const BASE_STYLE := &"tarvoka_menu_safe_original_style"
const SAFE_EXTENT := &"tarvoka_menu_safe_extent"
const SAFE_KEY := &"tarvoka_menu_safe_key"

static func extent(screen: Control) -> Vector2:
    if screen.has_meta(SAFE_EXTENT):
        return screen.get_meta(SAFE_EXTENT)
    return screen.get_viewport_rect().size

static func apply(screen: Control, viewport_safe: Rect2) -> bool:
    if not is_instance_valid(screen) or not screen is PanelContainer:
        return false
    if not viewport_safe.position.is_finite() or not viewport_safe.size.is_finite() or not viewport_safe.has_area():
        return false
    var t: Transform2D = screen.get_global_transform_with_canvas()
    if not t.x.is_finite() or not t.y.is_finite() or not t.origin.is_finite() or absf(t.x.y)>0.001 or absf(t.y.x)>0.001 or t.x.x<=0.0 or t.y.y<=0.0:
        return false
    var inverse: Transform2D = t.affine_inverse()
    var start: Vector2 = inverse * viewport_safe.position
    var finish: Vector2 = inverse * viewport_safe.end
    # A PanelContainer may temporarily exceed its anchored viewport while
    # the new menu's minimum sizes are recomputed. That transient allocation
    # must never feed back into its own added safe-area margins.
    var viewport: Rect2 = screen.get_viewport_rect()
    var local_start: Vector2 = inverse * viewport.position
    var local_end: Vector2 = inverse * viewport.end
    var local_viewport := Rect2(local_start,local_end-local_start)
    var safe: Rect2 = local_viewport.intersection(Rect2(start,finish-start))
    if safe.size.x<560.0 or safe.size.y<280.0:
        return false
    var original: StyleBox = screen.get_meta(BASE_STYLE) if screen.has_meta(BASE_STYLE) else screen.get_theme_stylebox("panel")
    if original == null:
        return false
    # Preserve all existing interior padding, colors and borders. Round
    # exclusions outward so fractional logical projection never exposes a sliver.
    var extra := Vector4(ceilf(safe.position.x-local_viewport.position.x),ceilf(safe.position.y-local_viewport.position.y),ceilf(local_viewport.end.x-safe.end.x),ceilf(local_viewport.end.y-safe.end.y))
    var key: Array = [local_viewport,safe,extra]
    if screen.has_meta(SAFE_KEY) and screen.get_meta(SAFE_KEY)==key:
        return true
    var adjusted: StyleBox = original.duplicate()
    for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
        adjusted.set_content_margin(side,original.get_margin(side)+extra[side])
    if not screen.has_meta(BASE_STYLE):
        screen.set_meta(BASE_STYLE,original)
    screen.set_meta(SAFE_EXTENT,safe.size)
    screen.set_meta(SAFE_KEY,key)
    screen.add_theme_stylebox_override("panel",adjusted)
    if screen.has_method("_reflow"):
        screen.call("_reflow")
    screen.queue_sort()
    return true

static func clear(screen: Control) -> void:
    if not is_instance_valid(screen) or not screen.has_meta(BASE_STYLE):
        return
    var original: StyleBox = screen.get_meta(BASE_STYLE)
    screen.remove_meta(BASE_STYLE)
    screen.remove_meta(SAFE_EXTENT)
    screen.remove_meta(SAFE_KEY)
    screen.add_theme_stylebox_override("panel",original)
    if screen.has_method("_reflow"):
        screen.call("_reflow")
    screen.queue_sort()


# Read-only actual Control bounds for an opt-in Android QA navigation proof.
# Offscreen scroll children keep their full allocation but expose their actual
# clipping rectangle separately; never call a clipped center a valid touch.
static func rect_array(rect: Rect2) -> Array:
    return [rect.position.x,rect.position.y,rect.size.x,rect.size.y]

# The receipt format describes axis-aligned canvas rectangles. A rotated,
# reflected or degenerate transform cannot certify a rectangular hit area.
static func _measurable(control: Control) -> bool:
    if not is_instance_valid(control) or not control.is_visible_in_tree():
        return false
    var t: Transform2D = control.get_global_transform()
    if not t.x.is_finite() or not t.y.is_finite() or not t.origin.is_finite() or absf(t.x.y)>0.001 or absf(t.y.x)>0.001 or t.x.x<=0.0 or t.y.y<=0.0:
        return false
    var bounds: Rect2 = control.get_global_rect()
    return bounds.position.is_finite() and bounds.size.is_finite() and bounds.end.is_finite() and bounds.has_area()

static func target_geometry(button: Variant, screen: Control) -> Dictionary:
    if not is_instance_valid(button) or not button is BaseButton or not _measurable(button) or not _measurable(screen):
        return {}
    if button.get_canvas()!=screen.get_canvas() or button.get_viewport()!=screen.get_viewport():
        return {}
    var clip: Rect2 = screen.get_global_rect()
    var parent: Node = button.get_parent()
    var scroll := false
    while parent != null and parent != screen:
        if parent is Control and parent.clip_contents:
            if not _measurable(parent):
                return {}
            clip=clip.intersection(parent.get_global_rect())
            scroll=scroll or parent is ScrollContainer
        parent=parent.get_parent()
    if parent!=screen or not clip.has_area():
        return {}
    return {"rect":rect_array(button.get_global_rect()),"clip":rect_array(clip),"scroll":scroll,"disabled":button.disabled or button.mouse_filter==Control.MOUSE_FILTER_IGNORE}
