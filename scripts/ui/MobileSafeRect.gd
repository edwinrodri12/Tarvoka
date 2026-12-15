extends RefCounted
class_name TarvokaMobileSafeRect

# Pure physical-screen -> logical viewport conversion. The Android adapter
# must supply measured, same-coordinate-space window and system safe bounds.
# Do not use a hardcoded navbar height or automatically trust Godot 4.3's
# DisplayServer.get_display_safe_area() on all device/orientation combinations.

static func _valid(rect: Rect2) -> bool:
    return rect.position.is_finite() and rect.size.is_finite() and rect.end.is_finite() and rect.size.x > 0.0 and rect.size.y > 0.0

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


# Versioned, bounded platform snapshot. Rectangles are physical SCREEN
# coordinates (left, top, right, bottom), not independent inset distances.
static func decode_android_snapshot(raw: String, viewport_logical: Rect2) -> Dictionary:
    # Java emits canonical bounded decimal integers. Reject oversized input
    # before splitting/conversion (including signed integer overflow).
    if raw.length()>65:
        return {}
    var fields: PackedStringArray = raw.split(",",true)
    if fields.size() != 9 or fields[0] != "1":
        return {}
    var values: Array[int] = []
    for index in range(1,9):
        if fields[index].length()>7 or not fields[index].is_valid_int():
            return {}
        var value: int = fields[index].to_int()
        if value < -100000 or value > 100000 or str(value)!=fields[index]:
            return {}
        values.append(value)
    var surface := Rect2(values[0],values[1],values[2]-values[0],values[3]-values[1])
    var physical_safe := Rect2(values[4],values[5],values[6]-values[4],values[7]-values[5])
    var projected: Rect2 = project(surface,physical_safe,viewport_logical)
    if not projected.has_area():
        return {}
    return {"surface":surface,"physical_safe":physical_safe,"logical_safe":projected}

# Provisional layout only, not a new Android measurement. Preserve the last
# accepted logical edge exclusions proportionally when the canvas expands or
# contracts, instead of treating an old absolute end coordinate as a new bar.
# Do not reuse the estimate across an orientation change or unsupported size.
static func rebase_logical(safe: Rect2, previous: Rect2, current: Rect2) -> Rect2:
    if not _valid(safe) or not _valid(previous) or not _valid(current):
        return Rect2()
    if not previous.grow(0.001).encloses(safe):
        return Rect2()
    if (previous.size.x >= previous.size.y) != (current.size.x >= current.size.y):
        return Rect2()
    var relative: Rect2 = previous.intersection(safe)
    var ratio: Vector2 = current.size / previous.size
    var projected := Rect2(current.position + (relative.position - previous.position) * ratio, relative.size * ratio)
    return projected if _valid(projected) and current.grow(0.001).encloses(projected) else Rect2()


# TARVOKA uses canvas_items / expand. A stale landscape SurfaceView snapshot
# must not be interpreted as a measurement for an incompatible new canvas.
# Allow small rounding differences between physical and logical pixel sizes.
static func decode_canvas_snapshot(raw: String, viewport_logical: Rect2) -> Dictionary:
    var decoded: Dictionary = decode_android_snapshot(raw,viewport_logical)
    if decoded.is_empty():
        return {}
    var surface: Rect2 = decoded["surface"]
    var scale: Vector2 = surface.size / viewport_logical.size
    if absf(scale.x - scale.y) > maxf(scale.x,scale.y) * 0.02:
        return {}
    return decoded
