extends Control
class_name TarvokaBattlefieldPreview

const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")

static var SIZES: Array = Scenarios.Rules.SIZES
const Relief = preload("res://scripts/ui/ReliefMap.gd")
var preview_map: Array = []
# Real buildings of a Conquest battle: [cell, colour] each.
var buildings: Array = []
var scenario_name := ""
var grid_size := Vector2i.ZERO
var selected_seed := 0
var visual_biome := Winter.TEMPERATE
var relief := Relief.new()
var _marks := Control.new() # Over the relief.

func _init() -> void:
    add_child(relief)
    _marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _marks.draw.connect(_draw_marks)
    add_child(_marks)

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    custom_minimum_size = Vector2(250,196)
    resized.connect(queue_redraw)

func configure(scenario_id: int, size_id: int, seed: int,
        biome: String = Winter.TEMPERATE) -> void:
    var next_size: Vector2i = SIZES[clampi(size_id,0,SIZES.size()-1)]
    var next_seed: int = clampi(seed,Scenarios.MIN_SEED,Scenarios.MAX_SEED)
    var next_biome: String = biome if Winter.valid(biome) else Winter.TEMPERATE
    if grid_size == next_size and selected_seed == next_seed and scenario_name == str(scenario_id) and visual_biome == next_biome:
        return
    visual_biome = next_biome
    grid_size = next_size
    selected_seed = next_seed
    scenario_name = str(scenario_id)
    preview_map = Scenarios.selected_terrain(scenario_id,grid_size,selected_seed,visual_biome)
    queue_redraw()

# Must follow configure(): the buildings stand on that terrain.
func show_buildings(list: Array) -> void:
    if list != buildings:
        buildings = list
        queue_redraw()

# Square tiles: the map keeps its real shape inside the frame.
func map_rect() -> Rect2:
    if preview_map.is_empty() or grid_size.x <= 0 or grid_size.y <= 0:
        return Rect2()
    var room := (size-Vector2(16,16))/Vector2(grid_size)
    var extent := Vector2(grid_size)*maxf(0.0,minf(room.x,room.y))
    return Rect2((size-extent)*0.5,extent)

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Color("#0D2131"),true)
    draw_rect(Rect2(Vector2.ONE*0.5,size-Vector2.ONE),Chrome.EDGE, false,2)
    var place := map_rect()
    relief.position = place.position
    relief.size = place.size
    relief.chart(preview_map,visual_biome)
    _marks.queue_redraw()

func _draw_marks() -> void:
    var place := map_rect()
    if place.size.x <= 0.0:
        return
    var tile: float = place.size.x/grid_size.x
    for building in buildings:
        var middle := place.position+(Vector2(building[0])+Vector2.ONE*0.5)*tile
        house(_marks,middle,maxf(tile*0.86,6.0),building[1])
    if not buildings.is_empty():
        return
    var left := Vector2(place.position.x+tile*0.6,size.y*0.5)
    var right := Vector2(place.end.x-tile*0.6,size.y*0.5)
    var radius: float = clampf(tile*0.64,2.5,6)
    for mark in [[left,Chrome.EDGE_BRIGHT],[right,Chrome.RED]]:
        _marks.draw_circle(mark[0],radius+1.5,Color("#071421"))
        _marks.draw_circle(mark[0],radius,mark[1])
        _marks.draw_arc(mark[0],radius*1.9,0,TAU,24,Color("#071421"),3.5,true)
        _marks.draw_arc(mark[0],radius*1.9,0,TAU,24,mark[1],1.5,true)

# A little house with the colour of its owner.
static func house(canvas: CanvasItem, middle: Vector2, side: float, color: Color) -> void:
    var shape := PackedVector2Array()
    for point in [Vector2(-0.5,0.5),Vector2(-0.5,-0.08),Vector2(0.0,-0.5),Vector2(0.5,-0.08),Vector2(0.5,0.5)]:
        shape.append(middle+point*side)
    canvas.draw_colored_polygon(shape,color)
    shape.append(shape[0])
    canvas.draw_polyline(shape,Color("#071421"),maxf(1.0,side*0.11),true)
