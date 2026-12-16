extends Control
# Standalone 2D editing canvas. Reuses validated map data; not a battle view.
signal cell_tapped(cell: Vector2i)
const COLORS := {"plain":Color("77945e"),"forest":Color("355e45"),"road":Color("b5a48a"),
    "mountain":Color("828b91"),"water":Color("397fa5")}
const Roles = preload("res://scripts/core/UnitRoles.gd")
var zoom := 1.0
var pan := Vector2.ZERO
var _origin := Vector2.ZERO
var _initial_pan := Vector2.ZERO
var _dragging := false
var _map: Dictionary = {}
var _pressed := Vector2i(-1,-1)

func _ready() -> void:
    clip_contents = true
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
    var extent := dims*scale_*zoom
    var limit := ((extent-usable)*0.5).max(Vector2.ZERO)
    pan = pan.clamp(-limit,limit)
    return Rect2((size-extent)*0.5+pan,extent)

func set_zoom(value: float) -> void:
    var next := clampf(value,1.0,4.0)
    pan = pan*next/zoom if next > 1.0 else Vector2.ZERO
    zoom = next
    _pressed = Vector2i(-1,-1)
    _dragging = false
    queue_redraw()

func cell_at(point: Vector2) -> Vector2i:
    var board := _board_rect()
    if not Rect2(Vector2.ZERO,size).has_point(point) or _map.is_empty() or not board.has_point(point) or board.size.x<=0:
        return Vector2i(-1,-1)
    var dims := Vector2(float(_map["terrain"][0].size()),float(_map["terrain"].size()))
    var local := (point-board.position)/board.size*dims
    return Vector2i(int(floorf(local.x)),int(floorf(local.y)))

func _gui_input(event: InputEvent) -> void:
    # Project-wide mouse emulation handles touch exactly once; release must
    # remain in the pressed cell. Dragging never paints an unintended tile.
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        if _dragging or event.position.distance_to(_origin) >= 9.0:
            _dragging = true
            _pressed = Vector2i(-1,-1)
            if zoom > 1.0:
                pan = _initial_pan + event.position - _origin
                queue_redraw()
            accept_event()
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        var cell := cell_at(event.position)
        if event.pressed:
            _origin = event.position
            _initial_pan = pan
            _dragging = false
            _pressed = cell
        else:
            if not _dragging and cell.x >= 0 and cell == _pressed:
                cell_tapped.emit(cell)
            _dragging = false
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
    var start := (-board.position/step).floor().max(Vector2.ZERO)
    var finish := ((size-board.position)/step).ceil().min(Vector2(terrain[0].size(),terrain.size()))
    for y in range(int(start.y),int(finish.y)):
        for x in range(int(start.x),int(finish.x)):
            var pos := board.position+Vector2(x,y)*step
            var kind: String = terrain[y][x]
            var tint: Color = COLORS.get(kind,Color.BLACK)
            if (x+y)%2:
                tint = tint.lightened(0.045)
            draw_rect(Rect2(pos,step),tint)
            draw_rect(Rect2(pos,step),Color(0.0,0.0,0.0,0.18),false,1.0)
            if step.x >= 20 and kind != "plain":
                _terrain_detail(kind,pos,step.x,Vector2i(x,y))
    var stacks := {}
    for unit in _map["units"]:
        var cell := Vector2i(unit["x"],unit["y"])
        stacks[cell] = int(stacks.get(cell,0)) + 1
    for unit in _map["units"]:
        var cell := Vector2i(unit["x"],unit["y"])
        var center := board.position+(Vector2(cell)+Vector2(0.5,0.5))*step
        var radius := step.x*0.38
        if stacks[cell] == 2:
            center += step*Vector2(-0.17,0.17)
            radius = step.x*0.24
            stacks[cell] = -1
        elif stacks[cell] == -1:
            center += step*Vector2(0.17,-0.17)
            radius = step.x*0.24
        var color := Color("80cfff") if int(unit["seat"])==0 else Color("ff9786")
        draw_circle(center,radius,Color("10202b"))
        draw_circle(center,radius*0.87,color)
        if radius >= 9:
            var symbol := Roles.symbol(unit["role"])
            draw_string(get_theme_default_font(),center+Vector2(-radius,radius*0.37),symbol,
                HORIZONTAL_ALIGNMENT_CENTER,radius*2,int(radius * (0.75 if symbol.length()>1 else 1.0)),Color("10202b"))

func _peak(pos: Vector2, width: float, shade: Color) -> void:
    draw_colored_polygon(PackedVector2Array([
        pos+Vector2(0,-0.55)*width,pos+Vector2(0.5,0.35)*width,
        pos+Vector2(-0.5,0.35)*width]),shade)

func _terrain_detail(kind: String, pos: Vector2, width: float, cell: Vector2i) -> void:
    var center := pos+Vector2.ONE*width*0.5
    match kind:
        "forest":
            for offset in [Vector2(-0.15,0.08),Vector2(0.12,-0.09)]:
                var trunk: Vector2 = center+offset*width
                draw_line(trunk,trunk+Vector2.DOWN*width*0.27,Color("1c3434"),width*0.065)
                _peak(trunk,width*0.41,Color("82ad77"))
                _peak(trunk-Vector2.DOWN*width*0.12,width*0.31,Color("acd28f"))
        "mountain":
            _peak(center+Vector2.DOWN*width*0.07,width*0.74,Color("485969"))
            _peak(center+Vector2(0.15,0.16)*width,width*0.49,Color("5b6d7b"))
            _peak(center-Vector2.DOWN*width*0.2,width*0.24,Color("ecf2ed"))
        "water":
            for row in [-0.10,0.10]:
                var points := PackedVector2Array()
                for i in range(13):
                    points.append(center+width*Vector2(i*0.05-0.3,row+sin(i*PI/3.0)*0.04))
                draw_polyline(points,Color("8bccda"),maxf(1.0,width*0.034),true)
        "road":
            var terrain: Array = _map.terrain
            var turns: Array[Vector2i] = []
            for direction in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
                var neighbor: Vector2i = cell + direction
                if neighbor.y >= 0 and neighbor.y < terrain.size() and neighbor.x >= 0 and neighbor.x < terrain[0].size() and terrain[neighbor.y][neighbor.x]=="road":
                    turns.append(direction)
            if turns.is_empty():
                turns.assign([Vector2i.LEFT,Vector2i.RIGHT])
            draw_rect(Rect2(center-Vector2.ONE*width*0.175,Vector2.ONE*width*0.35),Color("867a68"))
            for direction in turns:
                var delta := Vector2(direction)*width*0.5
                draw_line(center,center+delta,Color("867a68"),width*0.35)
            for direction in turns:
                var delta := Vector2(direction)*width*0.5
                draw_line(center+delta*0.2,center+delta*0.72,Color("f4e5b7"),width*0.05)
