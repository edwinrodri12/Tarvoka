extends RefCounted

# Resolve viewport coordinates into a non-Container Control parent's
# logical area. Never derive the safe region from the panel's own size:
# minimum-size recomputation may temporarily expand that panel.
static func parent_rect(panel: Control, viewport_safe: Rect2) -> Rect2:
    if not is_instance_valid(panel) or not viewport_safe.position.is_finite() or not viewport_safe.size.is_finite() or not viewport_safe.has_area():
        return Rect2()
    if not panel.get_viewport_rect().grow(0.01).encloses(viewport_safe):
        return Rect2()
    var parent: Control=panel.get_parent() as Control
    if parent==null or parent is Container:
        return Rect2()
    var t: Transform2D=parent.get_global_transform_with_canvas()
    if not t.x.is_finite() or not t.y.is_finite() or not t.origin.is_finite() or absf(t.x.y)>0.001 or absf(t.y.x)>0.001 or t.x.x<=0.0 or t.y.y<=0.0:
        return Rect2()
    var inv: Transform2D=t.affine_inverse()
    var start: Vector2=inv*viewport_safe.position
    var finish: Vector2=inv*viewport_safe.end
    var local: Rect2=Rect2(Vector2.ZERO,parent.size).intersection(Rect2(start,finish-start))
    if local.size.x<560.0 or local.size.y<280.0:
        return Rect2()
    return local

# Call only immediately after the existing reflow has restored its legacy
# anchors and offsets. Remap those same design proportions into the safe
# parent area; no changes to the panel's rules, text, children or authority.
static func remap_legacy_anchors(panel: Control, safe: Rect2) -> void:
    if not safe.has_area():
        return
    var parent: Control=panel.get_parent() as Control
    if parent==null:
        return
    var difference: Vector2=safe.size-parent.size
    var left: float=panel.offset_left+safe.position.x+difference.x*panel.anchor_left
    var right: float=panel.offset_right+safe.position.x+difference.x*panel.anchor_right
    var top: float=panel.offset_top+safe.position.y+difference.y*panel.anchor_top
    var bottom: float=panel.offset_bottom+safe.position.y+difference.y*panel.anchor_bottom
    panel.offset_left=left
    panel.offset_right=right
    panel.offset_top=top
    panel.offset_bottom=bottom
