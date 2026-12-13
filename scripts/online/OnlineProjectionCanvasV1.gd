extends Control
# Strictly player-scoped projection. Never use SaveCodec or the offline board.
signal cell_selected(cell: Vector2i)
const State = preload("res://scripts/online/OnlineMatchStateV1.gd")
const COLORS := {"unknown":Color("101822"),"plain":Color("77945e"),"forest":Color("355e45"),"road":Color("b5a48a"),"mountain":Color("828b91"),"water":Color("397fa5")}
var _view: Dictionary={}
var _seat := -1
var _cell := Vector2i(-1,-1)
var _pressed := Vector2i(-1,-1)

func _ready() -> void:
    mouse_filter=Control.MOUSE_FILTER_STOP
    resized.connect(queue_redraw)

func display(view: Dictionary, seat: int) -> bool:
    if not State.validate_view(view,seat):
        clear()
        return false
    _view=view.duplicate(true)
    _seat=seat
    _cell=Vector2i(-1,-1)
    _pressed=Vector2i(-1,-1)
    queue_redraw()
    return true

func clear() -> void:
    _view={}
    _seat=-1
    _cell=Vector2i(-1,-1)
    _pressed=Vector2i(-1,-1)
    queue_redraw()

func _board() -> Rect2:
    if _view.is_empty():
        return Rect2()
    var dims:=Vector2(_view["terrain"][0].size(),_view["terrain"].size())
    var area:=Vector2(maxf(0,size.x-16),maxf(0,size.y-16))
    var extent:=dims*minf(area.x/dims.x,area.y/dims.y)
    return Rect2((size-extent)*0.5,extent)

func cell_at(point: Vector2) -> Vector2i:
    var board := _board()
    if board.size.x<=0 or board.size.y<=0 or not board.has_point(point):
        return Vector2i(-1,-1)
    var dims:=Vector2(_view["terrain"][0].size(),_view["terrain"].size())
    var local: Vector2=(point-board.position)/board.size*dims
    return Vector2i(int(floor(local.x)),int(floor(local.y)))

func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
        var cell:=cell_at(event.position)
        if event.pressed:
            _pressed=cell
        else:
            if cell.x>=0 and cell==_pressed:
                _cell=cell
                queue_redraw()
                cell_selected.emit(cell)
            _pressed=Vector2i(-1,-1)
        accept_event()

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Color("17212b"))
    if _view.is_empty():
        return
    var board:=_board()
    var terrain: Array=_view["terrain"]
    var step:=board.size/Vector2(terrain[0].size(),terrain.size())
    if step.x<=0 or step.y<=0:
        return
    for y in range(terrain.size()):
        for x in range(terrain[y].size()):
            var rect:=Rect2(board.position+Vector2(x,y)*step,step)
            draw_rect(rect,COLORS[terrain[y][x]])
            if _view["fog"][y][x]=="explored":
                draw_rect(rect,Color(0,0,0,0.48))
            draw_rect(rect,Color(0,0,0,0.22),false,1.0)
    var counts: Dictionary={}
    for item in _view["units"]:
        if int(item["hp"])<=0:
            continue
        var cell:=Vector2i(int(item["pos"][0]),int(item["pos"][1]))
        var index: int=counts.get(cell,0)
        counts[cell]=index+1
        if index>=4:
            continue
        var center:=board.position+(Vector2(cell)+Vector2(0.5,0.5))*step
        var radius:=minf(step.x,step.y)*0.28
        center.x+=(float(index%2)-0.5)*radius*0.8
        center.y+=(floorf(float(index)/2.0)-0.5)*radius*0.8
        draw_circle(center,radius,Color("0d1620"))
        draw_circle(center,radius*0.8,Color("79b9ff") if int(item["faction"])==_seat else Color("ff887a"))
    if _cell.x>=0:
        draw_rect(Rect2(board.position+Vector2(_cell)*step,step),Color("e3c481"),false,2.0)
