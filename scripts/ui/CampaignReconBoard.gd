extends Control
class_name TarvokaReconBoard
const Language = preload("res://scripts/lang/Language.gd")

signal cell_pressed(cell: Vector2i)
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const NativeBoard = preload("res://scripts/ui/CampaignNativeBoard3D.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const NativeBiome = preload("res://scripts/ui/WinterBattleBiome.gd")
const Maps = preload("res://scripts/core/CampaignMaps.gd")
var native_board: Control
var use_native_3d := ViewMode.always_3d()
var view: Dictionary = {}
var selected := ""
var pending := Vector2i(-1,-1)
var reachable: Dictionary = {}
var interactive := false

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    custom_minimum_size = Vector2(300,240)
    resized.connect(queue_redraw)
    native_board = NativeBoard.new()
    add_child(native_board)
    native_board.actions.sounds = true
    native_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    native_board.cell_pressed.connect(func(cell: Vector2i):
        if interactive:
            cell_pressed.emit(cell))
    native_board.hide()

func set_snapshot(snapshot: Dictionary, unit_id: String, target: Vector2i,
        legal: Dictionary, enabled: bool) -> void:
    view = snapshot.duplicate(true)
    selected = unit_id
    pending = target
    reachable = legal.duplicate()
    interactive = enabled
    queue_redraw()
    _sync_native()

# What happened in the order whose result is shown next (ActionTape).
func tell(steps: Array) -> void:
    native_board.tell(steps)

# The chapter whose map is on show: its buildings dress the 3D ground.
func _chapter() -> String:
    return "C02"

func grid() -> Vector2i:
    var terrain: Array = view.get("field",{}).get("terrain",[])
    return Vector2i(10,8) if terrain.is_empty() else Vector2i(terrain[0].size(),terrain.size())

func _append_label(labels: Dictionary, cell: Vector2i, value: String) -> void:
    if labels.has(cell):
        labels[cell] = str(labels[cell])+" · "+value
    else:
        labels[cell] = value

func _native_configuration() -> Dictionary:
    var labels: Dictionary = {}
    for id in view.get("repeaters",{}):
        _append_label(labels,view["repeaters"][id],str(id)+(" ✓" if id in view.get("confirmed",[]) else ""))
    if view.has("extraction"):
        _append_label(labels,view["extraction"],"EXTRACCIÓN")
    for contact in view.get("neutral",[]):
        _append_label(labels,contact["pos"],"CONTACTO NEUTRAL")
    return {"labels":labels,"faction":7}

func _sync_native() -> void:
    if native_board == null:
        return
    if not use_native_3d or view.is_empty():
        native_board.hide_board()
        return
    var config: Dictionary = _native_configuration()
    var field: Dictionary = config.get("field",view.get("field",{})).duplicate(true)
    field[NativeBiome.FIELD] = config.get("biome",NativeBiome.TEMPERATE)
    var sight: Dictionary = NativeBoard.public_sight(view) if view.has("visible") or view.has("explored") else {}
    native_board.scenery = Maps.scenery(_chapter(),view)
    native_board.sync_board(field,selected,pending,reachable,config.get("attacks",{}),
        config.get("labels",{}),interactive,int(config.get("faction",0)),sight,false,config.get("props",[]))

func _tile_size() -> float:
    var dims: Vector2i = grid()
    return maxf(1.0,floorf(minf((size.x-16.0)/dims.x,(size.y-16.0)/dims.y)))

func _origin() -> Vector2:
    return (size-Vector2(grid())*_tile_size())*0.5

func cell_at(point: Vector2) -> Vector2i:
    var local: Vector2 = (point-_origin())/_tile_size()
    var cell := Vector2i(floori(local.x),floori(local.y))
    return cell if Rect2i(Vector2i.ZERO,grid()).has_point(cell) else Vector2i(-1,-1)

func _gui_input(event: InputEvent) -> void:
    # Android uses project.godot's mouse-from-touch emulation. Do not
    # consume the same gesture twice through a separate touch branch.
    if interactive and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
        var cell: Vector2i = cell_at(event.position)
        if cell.x >= 0:
            cell_pressed.emit(cell)
            accept_event()

func _center(cell: Vector2i) -> Vector2:
    return _origin()+(Vector2(cell)+Vector2(0.5,0.5))*_tile_size()

func _label_at(value: String, center: Vector2, color: Color, font_size: int) -> void:
    var font := ThemeDB.fallback_font
    value = Language.say(value)
    var text_width: float = font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
    draw_string(font,center+Vector2(-text_width/2.0,font_size*0.35),value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Chrome.BACKGROUND)
    if view.is_empty():
        return
    var t: float = _tile_size()
    var font_size: int = clampi(int(t*0.34),12,24)
    var terrain: Array = view["field"]["terrain"]
    var visible: Array = view["visible"]
    var explored: Array = view["explored"]
    for y in range(grid().y):
        for x in range(grid().x):
            var cell := Vector2i(x,y)
            var box := Rect2(_origin()+Vector2(cell)*t,Vector2(t-1,t-1))
            var known: bool = cell in explored
            var current: bool = cell in visible
            var shade: Color = Style.terrain_color(str(terrain[y][x]),x,y) if known else Color("#152330")
            if known and not current:
                shade = shade.darkened(0.46)
            draw_rect(box,shade)
            if known and terrain[y][x] == "forest":
                draw_circle(box.get_center(),t*0.15,Color("#142F25") if current else Color("#162521"))
            if known and terrain[y][x] == "road":
                draw_line(box.position+Vector2(0,t*0.5),box.position+Vector2(t,t*0.5),Color("#C9AE7366"),2.0)
            if known and terrain[y][x] == "mountain":
                var p: Vector2 = box.position
                draw_polyline(PackedVector2Array([p+Vector2(t*0.15,t*0.8),p+Vector2(t*0.5,t*0.2),p+Vector2(t*0.85,t*0.8)]),Color("#BAC8CE99"),2.0,true)
            if reachable.has(cell):
                draw_rect(box,Style.movement_fill())
                draw_rect(box,Color("#6CBFFA"),false,1.5)
            if pending == cell:
                draw_rect(box.grow(-2),Chrome.GOLD,false,3)
    # Public objective coordinates are known from the briefing.
    for id in view["repeaters"]:
        var center: Vector2 = _center(view["repeaters"][id])
        var done: bool = id in view["confirmed"]
        var color: Color = Color("#83E3AB") if done else Chrome.GOLD
        draw_arc(center,t*0.39,0,TAU,32,color,2.5,true)
        _label_at(str(id),center+Vector2(0,-t*0.28),color,maxi(11,int(t*0.23)))
    var exit_center: Vector2 = _center(view["extraction"])
    draw_rect(Rect2(exit_center-Vector2.ONE*t*0.39,Vector2.ONE*t*0.78),Color("#78E0BD"),false,2.5)
    _label_at("E",exit_center+Vector2(0,-t*0.29),Color("#B6FFE0"),maxi(12,int(t*0.24)))
    # Only observed/remembered neutral contacts can appear, never hostile icons.
    for contact in view["neutral"]:
        var center: Vector2 = _center(contact["pos"])
        var shade := Color("#85D2DF") if contact["visible"] else Color("#80939B")
        draw_arc(center,t*0.29,0,TAU,24,shade,2,true)
        _label_at("N",center,shade,font_size)
    for unit in view["field"]["units"]:
        if int(unit.get("hp",0)) <= 0:
            continue
        var center: Vector2 = _center(unit["pos"])
        var used: bool = bool(unit.get("moved",false))
        var fill: Color = Style.faction_color(7)
        draw_circle(center,t*0.30,Color("#121B26"))
        draw_arc(center,t*0.30,0,TAU,28,fill.darkened(0.40) if used else fill,2.5,true)
        if unit["id"] == selected:
            draw_arc(center,t*0.37,0,TAU,28,Chrome.GOLD,3,true)
        var symbol: String = "G" if unit["role"] == "line" else ("V1" if unit["id"] == "V1" else ("S1" if unit["id"] == "C02_S1" else "S2"))
        _label_at(symbol,center,fill.darkened(0.25) if used else Color.WHITE,font_size)
        if used:
            draw_circle(center+Vector2(t*0.24,t*0.24),maxf(2,t*0.05),Color("#7E9DA8"))
