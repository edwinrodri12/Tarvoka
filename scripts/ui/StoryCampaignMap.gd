extends Control
class_name TarvokaStoryCampaignMap
const Language = preload("res://scripts/lang/Language.gd")

signal chapter_selected(chapter_id: int)

# Positions are percentages of the visual campaign map, not board coordinates.
const Access = preload("res://scripts/core/CampaignAccess.gd")
const NODES := [
    Vector2(0.16,0.74),Vector2(0.31,0.67),Vector2(0.43,0.49),
    Vector2(0.53,0.68),Vector2(0.62,0.54),Vector2(0.76,0.43),
    Vector2(0.78,0.24),Vector2(0.57,0.22),Vector2(0.35,0.31),
    Vector2(0.22,0.40)
]
const ACTS := ["LAS PRIMERAS 72 HORAS","FRONTERAS EN LLAMAS","LA GUERRA QUE ALIMENTAMOS","EXPEDIENTE NUDO SIETE","EL PRECIO DE DETENERSE"]
const READY := Color("#73C9E3")
const DONE := Color("#83E3AB")
var _statuses: Dictionary = {}
var current_act := 0
var selected_chapter := 1
var _buttons: Array[Button] = []

func _ready() -> void:
    custom_minimum_size = Vector2(360,240)
    mouse_filter = Control.MOUSE_FILTER_STOP
    for slot in range(10):
        var node := Button.new()
        node.custom_minimum_size = Vector2(48,48)
        node.size = Vector2(48,48)
        node.add_theme_font_size_override("font_size",14)
        node.pressed.connect(_on_node_pressed.bind(slot))
        add_child(node)
        _buttons.append(node)
    resized.connect(_layout_nodes)
    _update_nodes()
    call_deferred("_layout_nodes")

func configure(act_id: int, chapter_id: int, statuses: Dictionary = {}) -> void:
    current_act = clampi(act_id,0,4)
    selected_chapter = clampi(chapter_id,1,50)
    if not _buttons.is_empty():
        _update_nodes(statuses)
        _layout_nodes()
    queue_redraw()

func _on_node_pressed(slot: int) -> void:
    chapter_selected.emit(current_act*10+slot+1)

func _update_nodes(statuses: Dictionary = {}) -> void:
    if statuses.is_empty():
        statuses = Access.act_status(current_act)
    _statuses = statuses
    for slot in range(_buttons.size()):
        var chapter := current_act*10+slot+1
        var node: Button = _buttons[slot]
        node.text = "%02d" % chapter
        var status: String = statuses[chapter]
        var labels := {"completed":"completado","available":"disponible","locked":"completa el capítulo anterior","planned":"no disponible"}
        node.tooltip_text = "Capítulo %02d · %s" % [chapter,labels[status]]
        node.disabled = false # All dossiers remain readable.
        var colors: Color = DONE if status == "completed" else (READY if status == "available" else Color("#718898"))
        var box := StyleBoxFlat.new()
        box.bg_color = Color("#224C3D") if status == "completed" else Color("#0B2B3D")
        if chapter == selected_chapter:
            box.bg_color = Color("#4D390E")
            colors = Color("#FFD44A")
        box.border_color = colors
        box.set_border_width_all(2)
        box.set_corner_radius_all(8)
        node.add_theme_stylebox_override("normal",box)
        var hover := box.duplicate() as StyleBoxFlat
        hover.bg_color = box.bg_color.lightened(0.12)
        var pressed := box.duplicate() as StyleBoxFlat
        pressed.bg_color = box.bg_color.lightened(0.25)
        pressed.set_border_width_all(3)
        node.add_theme_stylebox_override("hover",hover)
        node.add_theme_stylebox_override("pressed",pressed)
        node.add_theme_color_override("font_color",Color.WHITE)

# Keep the campaign route and all hit targets on the same centers. At
# narrow sizes the original diagonal gaps cannot fit a 48 px touch target.
func _center(slot: int) -> Vector2:
    if size.x >= 600 and size.y >= 330:
        return (NODES[slot] * size).round()
    var column := slot if slot < 5 else 9-slot
    var row := 0.68 if slot < 5 else 0.35
    var bend := 0.035 if column % 2 == 0 else -0.035
    return Vector2((0.12 + 0.19*column)*size.x,(row+bend)*size.y).round()

func _layout_nodes() -> void:
    for slot in range(_buttons.size()):
        _buttons[slot].position = _center(slot) - Vector2(24,24)
    queue_redraw()

func _draw() -> void:
    var bounds := size
    if bounds.x <= 0 or bounds.y <= 0:
        return
    draw_land(self,bounds,current_act)
    # Walked in green, the rest as a plan still to be carried out.
    for slot in range(1,NODES.size()):
        var from := _center(slot-1)
        var to := _center(slot)
        draw_line(from,to,Color(0.02,0.06,0.09,0.72),7.0,true)
        if _statuses.get(current_act*10+slot,"") == "completed":
            draw_line(from,to,DONE,3.0,true)
        else:
            draw_dashed_line(from,to,Color("#EAF2EE"),3.0,11.0,true,true)
    var font: Font = ThemeDB.fallback_font
    draw_rect(Rect2(0,0,bounds.x,38),Color(0.02,0.07,0.11,0.66))
    draw_string(font,Vector2(13,25),Language.say("ACTO %s  /  %s" % [["I","II","III","IV","V"][current_act],ACTS[current_act]]),
        HORIZONTAL_ALIGNMENT_LEFT,bounds.x-26,15,Color("#E1E8E7"))
    draw_rect(Rect2(0,bounds.y-32,bounds.x,32),Color(0.02,0.07,0.11,0.66))
    var x := 13.0
    for entry in [["Completado",DONE],["Disponible",READY],["Bloqueado",Color("#718898")]]:
        draw_rect(Rect2(x,bounds.y-22,12,12),entry[1],false,2.0)
        draw_string(font,Vector2(x+19,bounds.y-11),Language.say(entry[0]),HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#D5E0E3"))
        x += 34.0+font.get_string_size(Language.say(entry[0]),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x

# Also behind the passage between chapters. The reliefs are drawn by
# tools/art/story_maps.gd; without them the plain land remains.
static var _relief: Texture2D # Kept, or it would vanish before the screen is drawn.
static var _relief_path := ""

static func draw_land(canvas: CanvasItem, bounds: Vector2, act: int = 0) -> void:
    var path := "res://assets/ui/story/act%d.webp" % (act+1)
    if ResourceLoader.exists(path):
        if _relief_path != path:
            _relief = load(path)
            _relief_path = path
        canvas.draw_texture_rect(_relief,Rect2(Vector2.ZERO,bounds),false)
        return
    canvas.draw_rect(Rect2(Vector2.ZERO,bounds),Color("#123041"))
    _polygon(canvas,[
        Vector2(0,0),Vector2(bounds.x*0.32,0),Vector2(bounds.x*0.43,bounds.y*0.30),
        Vector2(bounds.x*0.27,bounds.y*0.51),Vector2(0,bounds.y*0.31)
    ],Color("#2B5255"))
    _polygon(canvas,[
        Vector2(bounds.x*0.54,0),Vector2(bounds.x,0),Vector2(bounds.x,bounds.y*0.31),
        Vector2(bounds.x*0.81,bounds.y*0.46),Vector2(bounds.x*0.64,bounds.y*0.36)
    ],Color("#31485D"))
    _polygon(canvas,[
        Vector2(0,bounds.y*0.55),Vector2(bounds.x*0.25,bounds.y*0.49),
        Vector2(bounds.x*0.47,bounds.y*0.80),Vector2(bounds.x*0.35,bounds.y),
        Vector2(0,bounds.y)
    ],Color("#315345"))
    _polygon(canvas,[
        Vector2(bounds.x*0.52,bounds.y*0.65),Vector2(bounds.x,bounds.y*0.43),
        Vector2(bounds.x,bounds.y),Vector2(bounds.x*0.65,bounds.y)
    ],Color("#2F5141"))
    var river := PackedVector2Array([
        Vector2(bounds.x*0.67,0),Vector2(bounds.x*0.72,bounds.y*0.25),
        Vector2(bounds.x*0.66,bounds.y*0.48),Vector2(bounds.x*0.77,bounds.y*0.71),
        Vector2(bounds.x*0.92,bounds.y)
    ])
    canvas.draw_polyline(river,Color("#17456C"),21.0,true)
    canvas.draw_polyline(river,Color("#4C95AE"),2.0,true)
    for index in range(1,13):
        var x := float(index)*bounds.x/13.0
        canvas.draw_line(Vector2(x,0),Vector2(x,bounds.y),
            Color(0.6,0.8,0.85,0.055),1.0)
    for index in range(1,8):
        var y := float(index)*bounds.y/8.0
        canvas.draw_line(Vector2(0,y),Vector2(bounds.x,y),
            Color(0.6,0.8,0.85,0.055),1.0)

static func _polygon(canvas: CanvasItem, points: Array, shade: Color) -> void:
    var vertices := PackedVector2Array()
    for point in points:
        vertices.append(point)
    canvas.draw_colored_polygon(vertices,shade)
