extends Control
class_name TarvokaSaveSlotMinimap

# Read-only thumbnail of a SaveStore-validated battle. With fog it shows what
# the radar of that battle would: ground already explored, units in sight.
# Opening the saved games never uncovers the rival.
const Radar = preload("res://scripts/ui/BattleMinimap.gd")
const Houses = preload("res://scripts/ui/BattlefieldPreview.gd")

var snapshot: Dictionary = {}
var is_recovered := false
var view: Dictionary = {}
var _ground: Texture2D
var relief := Radar.Relief.new()
var _marks := Control.new() # Over the relief.

func _init() -> void:
    add_child(relief)
    _marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _marks.draw.connect(_draw_marks)
    add_child(_marks)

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
    relief.chart_known(view,_ground,Radar.local_bounds(size,view["size"]) if _ground != null else Rect2())
    _marks.queue_redraw()

func _draw_marks() -> void:
    if _ground == null or size.x <= 1.0 or size.y <= 1.0:
        return
    var dims: Vector2i = view["size"]
    var bounds: Rect2 = Radar.local_bounds(size,dims)
    if not bounds.has_area():
        return
    var tile: Vector2 = bounds.size/Vector2(dims)
    var edge: float = minf(tile.x,tile.y)
    var colors: Array = view["side_colors"]
    for site in view["sites"]:
        var owner: int = site["owner"]
        Houses.house(_marks,bounds.position+(Vector2(site["pos"])+Vector2(0.5,0.5))*tile,maxf(3.2,edge*0.80),
            colors[owner] if owner >= 0 and owner < colors.size() else Color("#D5BE79"))
    for unit in view["units"]:
        var spot: Vector2 = bounds.position+(Vector2(unit["pos"])+Vector2(0.5,0.5))*tile
        var seat: int = unit["faction"]
        var reach: float = maxf(2.0,edge*0.34)
        var color: Color = colors[seat] if seat >= 0 and seat < colors.size() else Color.WHITE
        for shape in [[reach+1.0,Color("#061520")],[reach,color]]:
            if unit["own"]:
                _marks.draw_circle(spot,shape[0],shape[1])
            else:
                # As in the radar: the rival differs in shape as well.
                var tip: float = shape[0]*1.35
                _marks.draw_colored_polygon(PackedVector2Array([spot+Vector2(0,-tip),spot+Vector2(tip,0),spot+Vector2(0,tip),spot+Vector2(-tip,0)]),shape[1])
    _marks.draw_rect(bounds,Color("#8AC5D1"),false,2.0)