extends Control
class_name TarvokaSaveSlotMinimap

# Read-only thumbnail of a SaveStore-validated battle. With fog it shows what
# the radar of that battle would: ground already explored, units in sight.
# Opening the saved games never uncovers the rival.
const Radar = preload("res://scripts/ui/BattleMinimap.gd")

var snapshot: Dictionary = {}
var is_recovered := false
var view: Dictionary = {}
var _ground: Texture2D

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    custom_minimum_size = Vector2(160,92)
    resized.connect(queue_redraw)

func set_snapshot(state: Dictionary, recovered: bool = false, viewer: int = 0) -> void:
    snapshot = state.duplicate(true)
    is_recovered = recovered
    view = {} if state.is_empty() else Radar.safe_snapshot(state,viewer)
    _ground = null if view.is_empty() else Radar._rasterize_terrain(view)
    queue_redraw()

func _draw() -> void:
    if size.x <= 1.0 or size.y <= 1.0:
        return
    draw_rect(Rect2(Vector2.ZERO,size),Color("#081B2A"))
    if _ground == null:
        return
    var dims: Vector2i = view["size"]
    var bounds: Rect2 = Radar.local_bounds(size,dims)
    if not bounds.has_area():
        return
    draw_texture_rect(_ground,bounds,false)
    var tile: Vector2 = bounds.size/Vector2(dims)
    var edge: float = minf(tile.x,tile.y)
    var colors: Array = view["side_colors"]
    for site in view["sites"]:
        var half: float = maxf(1.6,edge*0.36)
        var owner: int = site["owner"]
        draw_rect(Rect2(bounds.position+(Vector2(site["pos"])+Vector2(0.5,0.5))*tile-Vector2.ONE*half,Vector2.ONE*half*2.0),
            colors[owner] if owner >= 0 and owner < colors.size() else Color("#D5BE79"))
    for unit in view["units"]:
        var spot: Vector2 = bounds.position+(Vector2(unit["pos"])+Vector2(0.5,0.5))*tile
        var seat: int = unit["faction"]
        var reach: float = maxf(2.0,edge*0.34)
        draw_circle(spot,reach+1.0,Color("#061520"))
        draw_circle(spot,reach,colors[seat] if seat >= 0 and seat < colors.size() else Color.WHITE)
    draw_rect(bounds,Color("#8AC5D1"),false,2.0)