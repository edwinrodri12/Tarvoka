extends "res://scripts/ui/CampaignReconBoard.gd"

const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")

const Art = preload("res://scripts/ui/WorldArt.gd")
const Biome = preload("res://scripts/ui/WinterBattleBiome.gd")

var biome := Biome.TEMPERATE
var night := false
var markers: Dictionary = {}
var player_faction := 0
var attack_tiles: Dictionary = {}
var magnification := 1.0
var pan := Vector2.ZERO
var _press := Vector2.ZERO
var _pressed := false
var _dragged := false

# Palette only. Movement and weather are part of the scenario's field.
func set_region(chapter: String) -> void:
    match chapter:
        "C19":
            biome = Biome.WINTER
        "C15","C20","C27","C37","C44","C49":
            biome = Biome.COASTAL
        "C08","C16","C31","C43","C45":
            biome = Biome.CANYON
        "C13","C23","C33","C42":
            biome = Biome.DESERT
        "C14","C18","C22","C29","C34","C39","C41","C46":
            biome = Biome.URBAN
        _:
            biome = Biome.TEMPERATE

func _ready() -> void:
    super._ready()
    clip_contents = true

func _sync_native() -> void:
    if native_board == null:
        return
    if not use_native_3d or view.is_empty():
        native_board.hide_board()
        return
    var field: Dictionary = view.get("field",{}).duplicate(true)
    field[Biome.FIELD] = biome
    var sight: Dictionary = {}
    if view.has("visible") or view.has("explored"):
        sight = NativeBoard.public_sight(view)
    var labels: Dictionary = markers.duplicate()
    for cell in labels:
        var owner: int = int(view.get("ownership",{}).get(cell,-1))
        labels[cell] = str(labels[cell])+(" · ALIADO" if owner==0 else (" · RIVAL" if owner==1 else ""))
    native_board.sync_board(field,selected,pending,reachable,attack_tiles,labels,
        interactive,player_faction,sight,night)

func grid() -> Vector2i:
    var terrain: Array = view.get("field",{}).get("terrain",[])
    return Vector2i(10,8) if terrain.is_empty() else Vector2i(terrain[0].size(),terrain.size())

func _tile_size() -> float:
    var dims: Vector2i = grid()
    return maxf(1.0,floorf(minf((size.x-16)/dims.x,(size.y-16)/dims.y)))*magnification

func _bound(value: Vector2) -> Vector2:
    var limit: Vector2 = (Vector2(grid())*_tile_size()-size).max(Vector2.ZERO)*0.5
    return value.clamp(-limit,limit)

func _origin() -> Vector2:
    return (size-Vector2(grid())*_tile_size())*0.5+_bound(pan)

func cell_at(point: Vector2) -> Vector2i:
    var local: Vector2 = (point-_origin())/_tile_size()
    var cell := Vector2i(floori(local.x),floori(local.y))
    return cell if Rect2i(Vector2i.ZERO,grid()).has_point(cell) else Vector2i(-1,-1)

func _cancel_drag() -> void:
    _pressed = false
    _dragged = false

func _notification(what: int) -> void:
    if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
        _cancel_drag()

func toggle_zoom() -> void:
    _cancel_drag()
    if is_instance_valid(native_board) and native_board.visible:
        magnification = 1.0 if magnification > 1.0 else 1.8
        native_board.set_zoom_factor(magnification)
        return
    if magnification > 1.0:
        magnification = 1.0
        pan = Vector2.ZERO
    else:
        magnification = 1.8
        var focus: Vector2 = Vector2(grid())*0.5
        for unit in view.get("field",{}).get("units",[]):
            if unit["hp"] > 0 and unit["faction"] == 0 and (unit["id"] == selected or selected.is_empty()):
                focus = Vector2(unit["pos"])+Vector2.ONE*0.5
                break
        pan = _bound((Vector2(grid())*0.5-focus)*_tile_size())
    queue_redraw()

func _gui_input(event: InputEvent) -> void:
    if is_equal_approx(magnification,1.0):
        super._gui_input(event)
        return
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.canceled:
            _cancel_drag()
        elif event.pressed:
            _press = event.position
            _pressed = true
            _dragged = false
        elif _pressed:
            var cell: Vector2i = cell_at(event.position)
            # Motion events can be coalesced before a release on Android.
            var tapped: bool = not _dragged and event.position.distance_to(_press) < 8.0
            _cancel_drag()
            if tapped and interactive and cell.x >= 0 and Rect2(Vector2.ZERO,size).has_point(event.position):
                cell_pressed.emit(cell)
        accept_event()
    elif event is InputEventMouseMotion and _pressed:
        if not _dragged and event.position.distance_to(_press) >= 8.0:
            _dragged = true
        if _dragged:
            pan = _bound(pan+event.relative)
            queue_redraw()
        accept_event()

func _road_links(cell: Vector2i) -> Array[Vector2i]:
    var links: Array[Vector2i] = []
    var terrain: Array = view["field"]["terrain"]
    for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
        var neighbor: Vector2i = cell+step
        if not Rect2i(Vector2i.ZERO,grid()).has_point(neighbor):
            continue
        if view.has("explored") and not view["explored"].has(neighbor):
            continue
        if terrain[neighbor.y][neighbor.x] == "road":
            links.append(step)
    return links

func _draw_ground(cell: Vector2i, tile: Rect2, climate: String) -> void:
    if view.has("explored") and not view["explored"].has(cell):
        draw_rect(tile,Color("#152330"))
        return
    var kind: String = view["field"]["terrain"][cell.y][cell.x]
    var shade: Color = Style.terrain_color(kind,cell.x,cell.y,biome)
    if biome != Biome.WINTER:
        shade = Weather.terrain_tint(shade,climate)
    draw_rect(tile,shade)
    var center := tile.get_center()
    var t := tile.size.x
    if kind == "road":
        var links := _road_links(cell)
        draw_circle(center,t*0.14,Color("#423F3D"))
        for step in links:
            draw_line(center,center+Vector2(step)*t*0.51,Color("#423F3D"),t*0.28)
        for step in links:
            draw_line(center+Vector2(step)*t*0.12,center+Vector2(step)*t*0.39,Color("#E4D199"),maxf(1.0,t*0.035))
    else:
        Art.draw_terrain(self,kind,center,t*0.60,0.0,cell.x*13+cell.y,biome)
    if night:
        draw_rect(tile,Color("#121D356E"))
    if view.has("explored") and not view["visible"].has(cell):
        draw_rect(tile,Color("#00000061"))

func _tag(value: String, center: Vector2, ink: Color, pixels: int) -> void:
    var width := ThemeDB.fallback_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
    var box := Vector2(width+6,pixels+3)
    draw_rect(Rect2(center-box*0.5,box),Color("#081521EE"))
    _label_at(value,center,ink,pixels)

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Chrome.BACKGROUND)
    if view.is_empty():
        return
    var tile_size: float = _tile_size()
    var font_size: int = clampi(int(tile_size*0.31),12,24)
    var terrain: Array = view["field"]["terrain"]
    var climate: String = Weather.from_state(view["field"])
    var viewport := Rect2(Vector2.ZERO,size)
    var origin := _origin()
    var captions := {}
    for y in range(terrain.size()):
        for x in range(terrain[y].size()):
            var cell := Vector2i(x,y)
            var tile := Rect2(origin+Vector2(cell)*tile_size,Vector2.ONE*(tile_size-1))
            if not viewport.intersects(tile):
                continue
            _draw_ground(cell,tile,climate)
            if reachable.has(cell):
                draw_rect(tile,Style.movement_fill())
                draw_rect(tile,Color("#6CBFFA"),false,1.5)
            if attack_tiles.has(cell):
                draw_rect(tile.grow(-4),Color("#FFB88E"),false,1.5)
            if markers.has(cell):
                var owner: int = view.get("ownership",{}).get(cell,-1)
                var marker_color := Color("#F6A482") if owner == 1 else (Color("#B5FAC8") if owner == 0 else Chrome.GOLD)
                draw_rect(tile.grow(-2),marker_color,false,2.5)
                captions[cell] = marker_color
            if pending == cell:
                draw_rect(tile.grow(-5),Chrome.GOLD,false,2.0)
    # A caption can be wider than its tile at overview scale. Paint it
    # after all terrain so the next tile cannot cover the end of the name.
    for cell in captions:
        var point := _center(cell)+Vector2(0,-tile_size*0.39)
        var pixels := maxi(9,font_size-7)
        var half := ThemeDB.fallback_font.get_string_size(markers[cell],HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x*0.5+3.0
        point.x = clampf(point.x,half,size.x-half)
        point.y = clampf(point.y,pixels*0.5+2.0,size.y-pixels*0.5-2.0)
        _tag(markers[cell],point,captions[cell],pixels)
    for unit in view["field"]["units"]:
        if unit["hp"] <= 0:
            continue
        var center: Vector2 = _center(unit["pos"])
        if Domains.domain(unit) == Domains.AIR:
            center += Vector2(tile_size*0.15,-tile_size*0.15)
        var ally: bool = unit["faction"] == 0
        var color: Color = Style.faction_color(player_faction) if ally else Color("#F1AA75")
        draw_circle(center,tile_size*0.27,Color("#121B26"))
        draw_arc(center,tile_size*0.27,0,TAU,28,color.darkened(0.42) if unit["acted"] else color,2.5,true)
        if unit["id"] == selected:
            draw_arc(center,tile_size*0.34,0,TAU,28,Chrome.GOLD,3.0,true)
        _label_at(str(unit["id"]),center,Color.WHITE,font_size)
        var hp_offset := maxf(tile_size*0.35,12.0)
        _tag(str(unit["hp"]),center+Vector2(0,hp_offset),Color.WHITE,maxi(9,font_size-5))
