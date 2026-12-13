extends RefCounted

# The scenario can reserve public cells from fire, including direct lines
# that cross them. This checks tile geometry before the normal combat rules.
static func crosses(cells: Array, origin: Vector2i, destination: Vector2i) -> bool:
    var ray: Vector2i = destination-origin
    for cell in cells:
        if cell == origin or cell == destination:
            return true
        var forward: Vector2i = cell-origin
        if forward.x*ray.y == forward.y*ray.x and (forward.x*ray.x+forward.y*ray.y) > 0 and forward.length_squared() < ray.length_squared():
            return true
    return false
