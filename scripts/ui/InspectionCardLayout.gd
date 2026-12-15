extends RefCounted

# Shared native minimum-aware layout for 2D and 3D inspection panels.
# Preserve the preferred margins where possible; prioritize readable and
# closable panels over uncovered command controls on short viewports.
static func fit(panel: Control, extent: Vector2, width_fraction: float,
        min_width: float, max_width: float, max_height: float,
        preferred_top: float, preferred_bottom: float, align_bottom: bool) -> void:
    if panel == null:
        return
    if extent.x <= 16.0 or extent.y <= 16.0:
        return
    var native_min: Vector2 = panel.get_combined_minimum_size()
    var desired_height: float = maxf(200.0,native_min.y)
    var top: float = preferred_top
    var bottom: float = preferred_bottom
    if extent.y-top-bottom < desired_height:
        top = 64.0
        bottom = 8.0
    if extent.y-top-bottom < desired_height:
        top = 8.0
    var width: float = minf(extent.x-16.0,maxf(native_min.x,
        clampf(extent.x*width_fraction,min_width,max_width)))
    var height: float = minf(max_height,maxf(1.0,extent.y-top-bottom))
    if align_bottom:
        panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
        panel.offset_top = -bottom-height
        panel.offset_bottom = -bottom
    else:
        panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
        panel.offset_top = top
        panel.offset_bottom = top+height
    panel.offset_left = -width-8.0
    panel.offset_right = -8.0



# The safe rectangle is in the panel's parent coordinates, not screen pixels.
# Keep legacy fit() intact. Use actual native minima and a scrollable body;
# prefer shrinking optional spacing to clipping the close or purchase buttons.
static func fit_in_rect(panel: Control, safe: Rect2, width_fraction: float,
        min_width: float, max_width: float, max_height: float,
        preferred_top: float, preferred_bottom: float, align_bottom: bool) -> bool:
    if panel == null or not safe.position.is_finite() or not safe.size.is_finite() or safe.size.x <= 16.0 or safe.size.y <= 16.0:
        return false
    var native_min: Vector2 = panel.get_combined_minimum_size()
    var inner: Vector2 = safe.size-Vector2(16,16)
    if native_min.x > inner.x or native_min.y > inner.y:
        return false
    var width: float = minf(inner.x,maxf(native_min.x,clampf(safe.size.x*width_fraction,min_width,max_width)))
    var desired_height: float = maxf(200.0,native_min.y)
    var top: float = maxf(8.0,preferred_top)
    var bottom: float = maxf(8.0,preferred_bottom)
    if safe.size.y-top-bottom < desired_height:
        top=64.0
        bottom=8.0
    if safe.size.y-top-bottom < desired_height:
        top=8.0
    var height: float = maxf(native_min.y,minf(max_height,safe.size.y-top-bottom))
    if height > safe.size.y-top-bottom:
        top=8.0
        bottom=8.0
        height=minf(inner.y,maxf(native_min.y,max_height))
    var local_top: float = safe.size.y-bottom-height if align_bottom else top
    panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
    panel.position=safe.position+Vector2(safe.size.x-width-8.0,local_top)
    panel.size=Vector2(width,height)
    return safe.grow(0.01).encloses(panel.get_rect())
