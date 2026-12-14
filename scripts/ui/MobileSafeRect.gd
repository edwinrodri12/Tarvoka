extends RefCounted
class_name TarvokaMobileSafeRect

# Pure physical-screen -> logical viewport conversion. The Android adapter
# must supply measured, same-coordinate-space window and system safe bounds.
# Do not use a hardcoded navbar height or automatically trust Godot 4.3's
# DisplayServer.get_display_safe_area() on all device/orientation combinations.

static func _valid(rect: Rect2) -> bool:
    return rect.position.is_finite() and rect.size.is_finite() and rect.size.x > 0.0 and rect.size.y > 0.0

static func project(window_physical: Rect2, safe_physical: Rect2, viewport_logical: Rect2, guard_physical: float = 8.0) -> Rect2:
    if not _valid(window_physical) or not _valid(safe_physical) or not _valid(viewport_logical):
        return Rect2()
    if not is_finite(guard_physical) or guard_physical < 0.0:
        return Rect2()
    var clipped: Rect2 = window_physical.intersection(safe_physical)
    if not _valid(clipped):
        return Rect2()
    # Add a guard only on the sides that actually intersect a system area.
    # If Android already fitted the window inside that safe rectangle, do
    # not subtract the same navigation/status bar a second time.
    var start: Vector2 = clipped.position
    var finish: Vector2 = clipped.end
    if start.x > window_physical.position.x:
        start.x += guard_physical
    if start.y > window_physical.position.y:
        start.y += guard_physical
    if finish.x < window_physical.end.x:
        finish.x -= guard_physical
    if finish.y < window_physical.end.y:
        finish.y -= guard_physical
    if finish.x <= start.x or finish.y <= start.y:
        return Rect2()
    var ratio: Vector2 = viewport_logical.size/window_physical.size
    var projected := Rect2(viewport_logical.position+(start-window_physical.position)*ratio,(finish-start)*ratio)
    return projected if _valid(projected) and viewport_logical.grow(0.001).encloses(projected) else Rect2()
