extends Control
class_name TarvokaBattlefieldPreview

const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")

static var SIZES: Array = Scenarios.Rules.SIZES
const TILES := {
    "plain":Color("#566B46"),
    "forest":Color("#254D3C"),
    "road":Color("#B49E69"),
    "mountain":Color("#88919D"),
    "water":Color("#215B82")
}
var preview_map: Array = []
# Real buildings of a Conquest battle: [cell, colour] each.
var buildings: Array = []
var scenario_name := ""
var grid_size := Vector2i.ZERO
var selected_seed := 0
var visual_biome := Winter.TEMPERATE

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

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Color("#0D2131"),true)
    draw_rect(Rect2(Vector2.ONE*0.5,size-Vector2.ONE),Chrome.EDGE, false,2)
    if preview_map.is_empty() or grid_size.x <= 0 or grid_size.y <= 0:
        return
    # Square tiles: the map keeps its real shape inside the frame.
    var room := (size-Vector2(16,16))/Vector2(grid_size)
    var tile_w: float = minf(room.x,room.y)
    var tile_h: float = tile_w
    var inset := (size-Vector2(grid_size)*tile_w)*0.5
    for y in range(grid_size.y):
        var row: Array = preview_map[y]
        for x in range(grid_size.x):
            var kind: String = str(row[x])
            var tile: Color = (
                Winter.tile_color(kind,x,y,visual_biome) if visual_biome != Winter.TEMPERATE
                else TILES.get(kind,TILES["plain"]))
            var top_left := inset + Vector2(float(x)*tile_w,float(y)*tile_h)
            var rect := Rect2(top_left,Vector2(tile_w+0.13,tile_h+0.13))
            draw_rect(rect,tile,true)
            if tile_w > 8.0 and tile_h > 8.0:
                draw_rect(rect,Color(0.04,0.10,0.15,0.13),false,0.7)
    for building in buildings:
        var middle := inset+(Vector2(building[0])+Vector2.ONE*0.5)*Vector2(tile_w,tile_h)
        var side := Vector2(maxf(tile_w*0.78,4.0),maxf(tile_h*0.78,4.0))
        draw_rect(Rect2(middle-side*0.5,side),Color("#0A1822"),true)
        draw_rect(Rect2(middle-side*0.5+Vector2.ONE,side-Vector2.ONE*2.0),building[1],true)
    if not buildings.is_empty():
        return
    var left_x: float = inset.x+tile_w*0.6
    var right_x: float = size.x-inset.x-tile_w*0.6
    var cy: float = size.y*0.5
    var radius: float = clampf(minf(tile_w,tile_h)*0.64,2.5,6)
    draw_circle(Vector2(left_x,cy),radius,Chrome.EDGE_BRIGHT)
    draw_circle(Vector2(right_x,cy),radius,Chrome.RED)
    draw_arc(Vector2(left_x,cy),radius*1.9,0,TAU,20,Chrome.EDGE_BRIGHT,1)
    draw_arc(Vector2(right_x,cy),radius*1.9,0,TAU,20,Chrome.RED,1)
    draw_line(Vector2(size.x*0.5,inset.y),
        Vector2(size.x*0.5,size.y-inset.y),Color(1,1,1,0.12),1)
