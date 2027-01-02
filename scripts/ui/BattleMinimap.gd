extends Control
class_name TarvokaBattleMinimap

# Camera navigation only. Never issues tactical commands, marks explored
# cells, changes fog visibility or touches the battle/save state.
const Visibility = preload("res://scripts/core/Visibility.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const ReviewVisibility = preload("res://scripts/ui/BattleReviewVisibility.gd")
const VisualStyle = preload("res://scripts/ui/VisualStyle.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const IsoTransform = preload("res://scripts/ui/IsoProjection.gd")
const TacticalAlerts = preload("res://scripts/ui/TacticalAlertsData.gd")
const AlertPainter = preload("res://scripts/ui/TacticalAlertPainter.gd")
const ThreatPainter = preload("res://scripts/ui/ThreatAwarenessPainter.gd")
const ComparisonPainter = preload("res://scripts/ui/DestinationComparisonPainter.gd")
const CampOverlay = preload("res://scripts/ui/CampMapOverlay.gd")

const Relief = preload("res://scripts/ui/ReliefMap.gd")

const PROJECTION_CACHE_META := &"_tarvoka_minimap_projection_cache"

var board: Control = null
var _projection_signature := PackedByteArray()
var _cache_board_id := 0
var projection_compute_count := 0
var shared_projection_reuse_count := 0
var last_state_hash := -1
var cached_snapshot: Dictionary = {}
var terrain_texture: Texture2D = null
var relief := Relief.new() # The same tiles, drawn under the marks.
var cache_rebuild_count := 0
var cache_reuse_count := 0
var terrain_raster_count := 0 # Actual ImageTexture allocations.
var terrain_raster_reuse_count := 0 # Reused across changed snapshots.
# Optional grid-space footprint from a separate read-only 3D camera.
var _projected_viewport_enabled := false
var _projected_viewport := PackedVector2Array()

func _init() -> void:
    relief.show_behind_parent = true
    add_child(relief)

func _ready() -> void:
    custom_minimum_size = Vector2(220, 138)
    mouse_filter = Control.MOUSE_FILTER_STOP
    clip_contents = true
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    tooltip_text = "Toca para centrar. Rojo: crítico; ámbar: atención/base; cian: disponible. No mueve unidades."

func set_board(target: Control) -> void:
    # Rebuilding a live 3D scene reattaches the same board. The state hash
    # already covers all authoritative changes; avoid discarding its cache.
    if is_instance_valid(board) and board == target:
        queue_redraw()
        return
    board = target
    _cache_board_id = target.get_instance_id() if is_instance_valid(target) else 0
    _reset_projection()
    queue_redraw()

func _reset_projection() -> void:
    last_state_hash = -1
    _projection_signature = PackedByteArray()
    terrain_texture = null
    cached_snapshot = {}

static func dimensions(state: Dictionary) -> Vector2i:
    var terrain: Variant = state.get("terrain")
    if not terrain is Array or terrain.is_empty() or not terrain[0] is Array:
        return Vector2i.ZERO
    return Vector2i((terrain[0] as Array).size(), terrain.size())

static func local_bounds(canvas_size: Vector2, map_size: Vector2i) -> Rect2:
    if map_size.x <= 0 or map_size.y <= 0:
        return Rect2()
    var cell: float = minf((canvas_size.x - 12.0)/float(map_size.x),
        (canvas_size.y - 12.0)/float(map_size.y))
    if cell <= 0:
        return Rect2()
    var extent := Vector2(float(map_size.x)*cell,float(map_size.y)*cell)
    return Rect2((canvas_size-extent)*0.5,extent)

static func point_to_cell(point: Vector2, canvas_size: Vector2,
        map_size: Vector2i) -> Vector2i:
    var bounds: Rect2 = local_bounds(canvas_size,map_size)
    if not bounds.has_point(point) or bounds.size.x <= 0.0:
        return Vector2i(-1,-1)
    var col: int = int(floor((point.x-bounds.position.x)*float(map_size.x)/bounds.size.x))
    var row: int = int(floor((point.y-bounds.position.y)*float(map_size.y)/bounds.size.y))
    if col < 0 or row < 0 or col >= map_size.x or row >= map_size.y:
        return Vector2i(-1,-1)
    return Vector2i(col,row)

# The snapshot is safe to hand to the UI, even when all enemy locations and
# installation ownership are present in the underlying authoritative state.
static func safe_snapshot(state: Dictionary, viewer: int = 0,
        vs_ai: bool = false) -> Dictionary:
    var dims: Vector2i = dimensions(state)
    var result: Dictionary = {"size":dims,"tiles":[],"units":[],"sites":[],"nodes":[],"alerts":[],"weather":Weather.from_state(state),
        "biome":Winter.from_state(state),
        # Public cosmetic identities are independent of engine side IDs.
        "side_colors":Identity.SEATS.slice(0,Identity.SEAT+Identity.Commands.count(state["economy"])).map(func(seat): return Identity.color_for(state,seat))
            if Identity.Commands.present(state.get("economy")) else [Identity.color_for(state,0),Identity.color_for(state,1)]}
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        result["size"] = Vector2i.ZERO
        return result
    var fog: bool = ReviewVisibility.fog_active(state)
    var sight: Dictionary = Visibility.sight_snapshot(state,viewer) if fog else {}
    var visible: Dictionary = sight.get("visible",{})
    var explored: Dictionary = sight.get("explored",{})
    for y in range(dims.y):
        for x in range(dims.x):
            var cell := Vector2i(x,y)
            var is_known: bool = not fog or explored.has(cell)
            var is_visible: bool = not fog or visible.has(cell)
            result["tiles"].append({
                "pos":cell,
                "kind":str(state["terrain"][y][x]) if is_known else "unknown",
                "visible":is_visible,"explored":is_known
            })
    var units: Variant = state.get("units")
    for unit in (units if units is Array else []):
        if not unit is Dictionary or not unit.get("id") is String or unit["id"].is_empty() or not unit.get("hp") is int or unit["hp"] <= 0 or not unit.get("faction") is int or unit["faction"] not in [0,1] or not unit.get("pos") is Vector2i or not Rules.inside(unit["pos"],state["terrain"]):
            continue
        var cell: Vector2i = unit["pos"]
        var faction: int = unit["faction"]
        if fog and not Visibility.sees(state,viewer,visible,unit):
            continue
        result["units"].append({"pos":cell,"faction":Identity.seat_of(state,unit,faction),"own":faction == viewer})
    # Preserve the existing explored-only minimap contract. Unknown or
    # malformed owners use the same uncolored marker as a hidden owner;
    # never coerce a string/bool to a visible faction color.
    var economy: Variant = state.get("economy")
    if economy is Dictionary and economy.get("sites") is Array:
        for site in economy["sites"]:
            if not site is Dictionary or not site.get("pos") is Vector2i or not Rules.inside(site["pos"],state["terrain"]):
                continue
            var cell: Vector2i = site["pos"]
            if fog and not explored.has(cell):
                continue
            var actual: Variant = site.get("owner")
            var owner: int = actual if actual is int and actual in [-1,0,1] and (not fog or visible.has(cell) or actual == viewer) else -1
            result["sites"].append({"pos":cell,"owner":Identity.seat_of(state,site,owner)})
    var control: Variant = state.get("control")
    if control is Dictionary and control.get("nodes") is Array:
        for node in control["nodes"]:
            if not node is Dictionary or not node.get("pos") is Vector2i or not Rules.inside(node["pos"],state["terrain"]):
                continue
            var cell: Vector2i = node["pos"]
            if fog and not explored.has(cell):
                continue
            var actual: Variant = node.get("owner")
            var owner: int = actual if actual is int and actual in [-1,0,1] and (not fog or visible.has(cell)) else -1
            result["nodes"].append({"pos":cell,"owner":owner})
    # The alert feed uses only friendly units and sight-approved site markers.
    # This snapshot is cached alongside terrain, never on camera panning.
    if state.has("camps"):
        result["camps"]=CampOverlay.snapshots(state,viewer,visible)
    result["alerts"] = TacticalAlerts.build(state,viewer,vs_ai).get("markers",[])
    return result

static func viewport_corners(canvas_size: Vector2, state: Dictionary,
        board_size: Vector2, zoom: float, pan: Vector2) -> PackedVector2Array:
    var dims: Vector2i = dimensions(state)
    var grid := PackedVector2Array()
    if not board_size.is_finite() or not is_finite(zoom) or not pan.is_finite():
        return grid
    var hw: float = IsoTransform.half_width(board_size,zoom,dims)
    if hw <= 0.0:
        return grid
    var base: Vector2 = IsoTransform.origin(board_size,zoom,pan,dims)
    for corner in [Vector2.ZERO,Vector2(board_size.x,0),
            board_size,Vector2(0,board_size.y)]:
        var d: Vector2 = corner - base
        var u: float = d.x / hw
        var v: float = d.y / (hw * 0.5)
        grid.append(Vector2((u+v)*0.5,(v-u)*0.5) + Vector2(0.5,0.5))
    return projected_viewport_corners(canvas_size,dims,grid)

# Classic view uses the same fitted tile size and centered origin as
# TouchBoard._cell_size / _board_origin. Clip to the map, so the outline
# describes the actually visible playable cells rather than empty margins.
static func classic_viewport_corners(canvas_size: Vector2, state: Dictionary,
        board_size: Vector2, zoom: float, pan: Vector2) -> PackedVector2Array:
    var dims: Vector2i = dimensions(state)
    var bounds: Rect2 = local_bounds(canvas_size,dims)
    var result := PackedVector2Array()
    if dims.x <= 0 or dims.y <= 0 or bounds.size.x <= 0.0 or zoom <= 0.0:
        return result
    var tile: float = minf(board_size.x / float(dims.x),board_size.y / float(dims.y))*zoom
    if tile <= 0.0:
        return result
    var origin: Vector2 = (board_size-Vector2(dims)*tile)*0.5+pan
    var first: Vector2 = ((-origin)/tile).clamp(Vector2.ZERO,Vector2(dims))
    var last: Vector2 = ((board_size-origin)/tile).clamp(Vector2.ZERO,Vector2(dims))
    # Floating-point division can leave a microscopic sliver when the
    # viewport only touches a map edge; never draw a degenerate outline.
    if last.x-first.x <= 0.00001 or last.y-first.y <= 0.00001:
        return result
    var scale: Vector2 = bounds.size/Vector2(dims)
    for corner in [first,Vector2(last.x,first.y),last,Vector2(first.x,last.y),first]:
        result.append(bounds.position+Vector2(corner)*scale)
    return result

# A convex camera footprint intersected with the playable rectangle.
# The output is closed, clipped, and empty for zero-area contact.
static func projected_viewport_corners(canvas_size: Vector2, dims: Vector2i,
        grid: PackedVector2Array) -> PackedVector2Array:
    var result := PackedVector2Array()
    var bounds: Rect2 = local_bounds(canvas_size,dims)
    if grid.size() < 3 or bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
        return result
    for corner in grid:
        if not corner.is_finite():
            return result
    var frame := PackedVector2Array([Vector2.ZERO,Vector2(dims.x,0),
        Vector2(dims),Vector2(0,dims.y)])
    var clipped: Array[PackedVector2Array] = Geometry2D.intersect_polygons(grid,frame)
    if clipped.is_empty() or clipped[0].size() < 3:
        return result
    var polygon: PackedVector2Array = clipped[0]
    var area: float = 0.0
    for index in range(polygon.size()):
        area += polygon[index].cross(polygon[(index+1)%polygon.size()])
    if absf(area) <= 0.00001:
        return result
    var tile: Vector2 = bounds.size/Vector2(dims)
    for point in polygon:
        result.append(bounds.position+point.clamp(Vector2.ZERO,Vector2(dims))*tile)
    result.append(result[0])
    return result

func set_projected_viewport(grid: PackedVector2Array) -> void:
    if _projected_viewport_enabled and _projected_viewport == grid:
        return
    _projected_viewport_enabled = true
    _projected_viewport = grid.duplicate()
    queue_redraw()

func current_viewport_corners() -> PackedVector2Array:
    if board == null:
        return PackedVector2Array()
    var state: Dictionary = board.get("state")
    if _projected_viewport_enabled:
        return projected_viewport_corners(size,dimensions(state),_projected_viewport)
    if bool(board.get("iso_enabled")):
        return viewport_corners(size,state,board.size,
            float(board.get("iso_zoom")),board.get("iso_pan"))
    return classic_viewport_corners(size,state,board.size,
        float(board.get("view_zoom")),board.get("view_pan"))

static func _rasterize_terrain(data: Dictionary) -> Texture2D:
    var dims: Vector2i = data.get("size",Vector2i.ZERO)
    if dims.x <= 0 or dims.y <= 0:
        return null
    var image: Image = Image.create(dims.x,dims.y,false,Image.FORMAT_RGBA8)
    image.fill(Color("#09101C"))
    for item in data.get("tiles",[]):
        var cell: Vector2i = item["pos"]
        var color := Color("#09101C")
        if bool(item["explored"]):
            color = Weather.terrain_tint(VisualStyle.terrain_color(str(item["kind"]),cell.x,cell.y,
                str(data.get("biome",Winter.TEMPERATE))),str(data.get("weather","clear")))
            if not bool(item["visible"]):
                color = color.darkened(0.70)
        image.set_pixel(cell.x,cell.y,color)
    return ImageTexture.create_from_image(image)

# Compare the exact public raster inputs, not a second hash. Marker
# ownership, HP, credits and faction palettes never color terrain pixels.
# Sight changes, fog restoration, dimensions, weather and biome do.
static func _same_terrain_projection(previous: Dictionary, current: Dictionary) -> bool:
    return previous.get("size") == current.get("size") and previous.get("weather") == current.get("weather") and previous.get("biome") == current.get("biome") and previous.get("tiles") == current.get("tiles")

func _snapshot_for_state(state: Dictionary) -> Dictionary:
    # Each live board owns one read-only projection cache shared by its
    # native minimaps. Cameras, navigation and per-control drawing remain
    # independent. Detached previews retain their private cache.
    var attached: bool = is_instance_valid(board)
    var board_id: int = board.get_instance_id() if attached else 0
    if board_id != _cache_board_id:
        _cache_board_id = board_id
        _reset_projection()
    var vs_ai: bool = bool(board.get("ai_enabled")) if attached else false
    var side: Variant = state.get("faction")
    var viewer: int = 0 if vs_ai else (side if side is int and side in [0,1] else -1)
    # An exact detached typed signature avoids cross-view hash collisions
    # and detects in-place modifications, including malformed numeric flags.
    var signature: PackedByteArray = var_to_bytes([state,viewer,vs_ai])
    if not cached_snapshot.is_empty() and signature == _projection_signature:
        cache_reuse_count += 1
        return cached_snapshot
    var shared: Dictionary = {}
    if attached and board.has_meta(PROJECTION_CACHE_META):
        var value: Variant = board.get_meta(PROJECTION_CACHE_META)
        if value is Dictionary:
            shared = value
    if not shared.is_empty() and shared.get("signature") == signature:
        cached_snapshot = shared["snapshot"]
        terrain_texture = shared["texture"]
        _projection_signature = signature
        last_state_hash = hash(signature)
        cache_rebuild_count += 1 # This control adopted a changed snapshot.
        shared_projection_reuse_count += 1
        return cached_snapshot
    var next_snapshot: Dictionary = safe_snapshot(state,viewer,vs_ai)
    projection_compute_count += 1
    if terrain_texture != null and _same_terrain_projection(cached_snapshot,next_snapshot):
        terrain_raster_reuse_count += 1
    elif shared.get("texture") is Texture2D and _same_terrain_projection(shared["snapshot"],next_snapshot):
        terrain_texture = shared["texture"]
        terrain_raster_reuse_count += 1
    else:
        terrain_texture = _rasterize_terrain(next_snapshot)
        if terrain_texture != null:
            terrain_raster_count += 1
    cached_snapshot = next_snapshot
    _projection_signature = signature
    last_state_hash = hash(signature)
    cache_rebuild_count += 1
    if attached:
        board.set_meta(PROJECTION_CACHE_META,{"signature":signature,"snapshot":cached_snapshot,"texture":terrain_texture})
    return cached_snapshot

func _draw() -> void:
    if not is_instance_valid(board):
        return
    var state: Dictionary = board.get("state")
    var data: Dictionary = _snapshot_for_state(state)
    var dims: Vector2i = data["size"]
    if dims.x <= 0 or dims.y <= 0:
        return
    var bounds: Rect2 = local_bounds(size,dims)
    if bounds.size.x <= 0:
        return
    var tile := bounds.size / Vector2(dims)
    # One draw command instead of up to 1,200 tiled rectangles; camera
    # movement only changes the viewport outline and existing markers.
    relief.chart_known(data,terrain_texture,bounds)
    for edge in [Rect2(0,0,size.x,bounds.position.y),Rect2(0,bounds.end.y,size.x,size.y-bounds.end.y),
            Rect2(0,bounds.position.y,bounds.position.x,bounds.size.y),Rect2(bounds.end.x,bounds.position.y,size.x-bounds.end.x,bounds.size.y)]:
        draw_rect(edge,Color("#0B1821"))
    for site in data["sites"]:
        var pos: Vector2 = bounds.position+(Vector2(site["pos"])+Vector2(0.5,0.5))*tile
        var owner: int = int(site["owner"])
        var tint := Color("#D5BE79")
        if owner >= 0 and owner < data["side_colors"].size():
            tint = data["side_colors"][owner]
        var half: float = maxf(1.4,minf(tile.x,tile.y)*0.25)
        draw_rect(Rect2(pos-Vector2.ONE*half,Vector2.ONE*half*2.0),tint)
    for node in data["nodes"]:
        var pos: Vector2 = bounds.position+(Vector2(node["pos"])+Vector2(0.5,0.5))*tile
        var owner: int = int(node["owner"])
        var tint := Color("#D8B766")
        if owner in [0,1]:
            tint = data["side_colors"][owner]
        draw_circle(pos,maxf(1.4,minf(tile.x,tile.y)*0.25),tint)
    CampOverlay.draw_radar(self,data.get("camps",[]),state,bounds,dims)
    for unit in data["units"]:
        var pos: Vector2 = bounds.position+(Vector2(unit["pos"])+Vector2(0.5,0.5))*tile
        var faction: int = int(unit["faction"])
        var color: Color = data["side_colors"][faction] if faction >= 0 and faction < data["side_colors"].size() else Color.WHITE
        var reach: float = maxf(2.0,minf(tile.x,tile.y)*0.24)
        if unit["own"]:
            draw_circle(pos,reach,color)
        else:
            # The rival differs in shape as well as in colour.
            reach *= 1.35
            draw_colored_polygon(PackedVector2Array([pos+Vector2(0,-reach),pos+Vector2(reach,0),pos+Vector2(0,reach),pos+Vector2(-reach,0)]),color)
    AlertPainter.draw_minimap(self,data.get("alerts",[]),bounds,dims,
        bool(board.get("battery_saver")))
    ThreatPainter.draw_minimap(self,board.call("threat_preview"),bounds,dims)
    ComparisonPainter.draw_minimap(self,board.call("comparison_cells"),bounds,dims)
    var view: PackedVector2Array = current_viewport_corners()
    if view.size() >= 4:
        draw_polyline(view,Color("#F9EBB9"),1.8,true)
    draw_rect(bounds,Color("#C4D5DC"),false,1.0)

func _focus(point: Vector2) -> void:
    if board == null:
        return
    var state: Dictionary = board.get("state")
    var target: Vector2i = point_to_cell(point,size,dimensions(state))
    if target.x < 0:
        return
    if bool(board.call("focus_view_cell",target)):
        queue_redraw()

func _gui_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch and not event.pressed:
        _focus(event.position)
        accept_event()
    elif event is InputEventScreenDrag:
        _focus(event.position)
        accept_event()
    elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        if event.device != InputEvent.DEVICE_ID_EMULATION:
            _focus(event.position)
        accept_event()
