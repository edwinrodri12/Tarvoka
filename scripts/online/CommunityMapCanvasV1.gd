extends Control
# Standalone 2D editing canvas. Reuses validated map data; not a battle view.
signal cell_tapped(cell: Vector2i)
const COLORS := {"plain":Color("77945e"),"forest":Color("355e45"),"road":Color("b5a48a"),
    "mountain":Color("828b91"),"water":Color("397fa5")}
var _map: Dictionary = {}
var _pressed := Vector2i(-1,-1)

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    resized.connect(queue_redraw)

func show_map(data: Dictionary) -> void:
    _map = data.duplicate(true)
    queue_redraw()

func _board_rect() -> Rect2:
    if _map.is_empty():
        return Rect2()
    var dims := Vector2(float(_map["terrain"][0].size()),float(_map["terrain"].size()))
    var usable := Vector2(maxf(0.0,size.x-16.0),maxf(0.0,size.y-16.0))
    var scale_ := minf(usable.x/dims.x,usable.y/dims.y)
    var extent := dims*scale_
    return Rect2((size-extent)*0.5,extent)

func cell_at(point: Vector2) -> Vector2i:
    var board := _board_rect()
    if _map.is_empty() or not board.has_point(point) or board.size.x<=0:
        return Vector2i(-1,-1)
    var dims := Vector2(float(_map["terrain"][0].size()),float(_map["terrain"].size()))
    var local := (point-board.position)/board.size*dims
    return Vector2i(int(floorf(local.x)),int(floorf(local.y)))

func _gui_input(event: InputEvent) -> void:
    # Project-wide mouse emulation handles touch exactly once; release must
    # remain in the pressed cell. Dragging never paints an unintended tile.
    if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
        var cell := cell_at(event.position)
        if event.pressed:
            _pressed = cell
        else:
            if cell.x>=0 and cell==_pressed:
                cell_tapped.emit(cell)
            _pressed = Vector2i(-1,-1)
        accept_event()

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Color("17212b"))
    if _map.is_empty():
        return
    var board := _board_rect()
    var terrain: Array = _map["terrain"]
    var step := board.size/Vector2(float(terrain[0].size()),float(terrain.size()))
    if step.x<=0 or step.y<=0:
        return
    for y in range(terrain.size()):
        for x in range(terrain[y].size()):
            var pos := board.position+Vector2(x,y)*step
            draw_rect(Rect2(pos,step),COLORS.get(terrain[y][x],Color.BLACK))
            draw_rect(Rect2(pos,step),Color(0.0,0.0,0.0,0.18),false,1.0)
    for unit in _map["units"]:
        var center := board.position+(Vector2(unit["x"],unit["y"])+Vector2(0.5,0.5))*step
        var radius := minf(step.x,step.y)*0.32
        var color := Color("79b9ff") if int(unit["seat"])==0 else Color("ff887a")
        # Air/surface stacks remain legible by drawing slightly offset rings.
        draw_circle(center,radius,Color("17212b"))
        draw_circle(center,radius*0.8,color)
