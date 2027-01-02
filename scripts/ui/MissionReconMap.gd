extends Control
class_name TarvokaMissionReconMap
const Language = preload("res://scripts/lang/Language.gd")

# A faithful non-interactive miniature of playable C01's initial state.
# No campaign checkpoint is read or written here. This is not a fake map.
const Mission = preload("res://scripts/core/CampaignMission.gd")

const Relief = preload("res://scripts/ui/ReliefMap.gd")
const TOP := 30.0

var _start: Dictionary = {}
var relief := Relief.new()
var _marks := Control.new() # Over the relief.

func _init() -> void:
    add_child(relief)
    _marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _marks.draw.connect(_draw_marks)
    add_child(_marks)

func _ready() -> void:
    custom_minimum_size = Vector2(285,180)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _start = Mission.start_c01()
    resized.connect(queue_redraw)
    queue_redraw()

func map_size() -> Vector2i:
    return Mission.Rules.map_size(_start.get("battle",{}).get("terrain",[]))

func _draw() -> void:
    if size.x < 1.0 or size.y < 1.0:
        return
    draw_rect(Rect2(Vector2.ZERO,size),Color("#0A2231"))
    if _start.is_empty():
        return
    draw_string(ThemeDB.fallback_font,Vector2(14,20),
        Language.say("RECONOCIMIENTO · CORREDOR DE ARVEN"),HORIZONTAL_ALIGNMENT_LEFT,
        -1,13,Color("#E3C66E"))
    var place := map_rect()
    relief.position = place.position
    relief.size = place.size
    relief.chart(_start.get("battle",{}).get("terrain",[]))
    _marks.queue_redraw()
    draw_string(ThemeDB.fallback_font,Vector2(14,size.y-5),
        Language.say("AZUL: ALIANZA NORTE   ·   ROJO: PACTO ESCARLATA   ·   DORADO: BALIZAS"),
        HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color("#C0D5DF"))

# Square tiles, between the heading and the key.
func map_rect() -> Rect2:
    var dims := Vector2(map_size())
    if dims.x <= 0.0:
        return Rect2()
    var extent: Vector2 = dims*maxf(0.0,minf((size.x-28.0)/dims.x,(size.y-52.0)/dims.y))
    return Rect2(Vector2((size.x-extent.x)*0.5,TOP+(size.y-52.0-extent.y)*0.5),extent)

func _draw_marks() -> void:
    var place := map_rect()
    if place.size.x <= 0.0:
        return
    var battle: Dictionary = _start["battle"]
    var tile: float = place.size.x/map_size().x
    var ink := Color("#071421")
    var beacons: Array[Vector2i] = Mission.beacon_cells(battle)
    for index in range(beacons.size()):
        var center: Vector2 = place.position+(Vector2(beacons[index])+Vector2.ONE*0.5)*tile
        _marks.draw_circle(center,maxf(9.0,tile*0.44),ink)
        _marks.draw_arc(center,maxf(8.0,tile*0.38),0.0,TAU,24,Color("#FFDB60"),2.5,true)
        _marks.draw_string(ThemeDB.fallback_font,center+Vector2(-4,5),
            "A" if index == 0 else "B",HORIZONTAL_ALIGNMENT_LEFT,
            -1,13,Color.WHITE)
    for soldier in battle.get("units",[]):
        if not (soldier is Dictionary):
            continue
        var pos: Vector2i = soldier.get("pos",Vector2i(-1,-1))
        if pos.x < 0 or pos.y < 0:
            continue
        var dot: Vector2 = place.position+(Vector2(pos)+Vector2.ONE*0.5)*tile
        var color: Color = Color("#2E9BFF") if int(soldier.get("faction",-1))==0 else Color("#F04C55")
        _marks.draw_circle(dot,maxf(5.0,tile*0.26),ink)
        _marks.draw_circle(dot,maxf(3.5,tile*0.19),color)
