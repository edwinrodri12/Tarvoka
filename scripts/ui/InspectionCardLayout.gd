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

