extends Control
class_name TarvokaUnitRangeDiagram

# U1 #1857 second view: exact Manhattan range diagram around the unit.
# Attack geometry is Turns.in_attack_range (|dx|+|dy| within min..max,
# terrain does not block a shot). Movement is drawn for 1-cost terrain
# only and labelled as such; real routes depend on terrain and units.
# Every cell kind uses a distinct shape as well as a colour.

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const MAX_RADIUS := 6

var move_points := 0
var range_min := 1
var range_max := 1
var armed := false
var one_way := false
var move_surface := "llanura"

func _init() -> void:
    custom_minimum_size = Vector2(168, 168)
    mouse_filter = Control.MOUSE_FILTER_IGNORE

func configure(moves: int, low: int, high: int, has_weapon: bool, single_use: bool, surface: String = "llanura") -> void:
    move_points = clampi(moves, 0, 12)
    armed = has_weapon and low >= 1 and high >= low
    range_min = clampi(low, 1, 8) if armed else 0
    range_max = clampi(high, range_min, 8) if armed else 0
    one_way = single_use and armed
    move_surface = surface
    tooltip_text = "\n".join(legend())
    queue_redraw()

func radius() -> int:
    return clampi(maxi(move_points, range_max), 1, MAX_RADIUS)

# Kinds of the cell at offset (dx,dy) from the unit. Exposed for tests.
func cell_kinds(offset: Vector2i) -> Array:
    var d: int = absi(offset.x) + absi(offset.y)
    var kinds: Array = []
    if d == 0:
        return ["unit"]
    if d <= move_points:
        kinds.append("move")
    if armed and d >= range_min and d <= range_max:
        kinds.append("attack")
    elif armed and d < range_min:
        kinds.append("blind")
    return kinds

func count_kind(kind: String) -> int:
    var r: int = radius()
    var total := 0
    for y in range(-r, r + 1):
        for x in range(-r, r + 1):
            if kind in cell_kinds(Vector2i(x, y)):
                total += 1
    return total

func legend() -> PackedStringArray:
    var lines: PackedStringArray = []
    if move_points > 0:
        lines.append("■ Movimiento: hasta %d casillas en %s (otro terreno o unidades lo reducen)" % [move_points, move_surface])
    else:
        lines.append("■ Sin movimiento")
    if armed:
        var reach: String = "%d casilla%s" % [range_max, "" if range_max == 1 else "s"] if range_min == range_max else "%d–%d casillas" % [range_min, range_max]
        lines.append("✕ Ataque: %s, el terreno no bloquea el disparo" % reach)
        if range_min > 1:
            lines.append("▨ Zona sin disparo: %d casilla%s o menos" % [range_min - 1, "" if range_min - 1 == 1 else "s"])
        lines.append("Impacto: un solo objetivo, sin daño en área" + (" · se consume al impactar" if one_way else ""))
    else:
        lines.append("Sin armas: no ataca")
    if radius() < maxi(move_points, range_max):
        lines.append("Diagrama recortado a %d casillas" % MAX_RADIUS)
    return lines

func _draw() -> void:
    var r: int = radius()
    var cells: int = 2 * r + 1
    var side: float = floorf(minf(size.x, size.y) / float(cells))
    if side < 3.0:
        return
    var origin := (size - Vector2(side * cells, side * cells)) * 0.5
    var move_fill := Color("#2E6FB8")
    var attack_line := Color("#E0524A")
    var blind_line := Color("#7C8A96")
    for y in range(-r, r + 1):
        for x in range(-r, r + 1):
            var rect := Rect2(origin + Vector2(x + r, y + r) * side, Vector2(side, side)).grow(-1.0)
            draw_rect(rect, Color("#0E2232"))
            var kinds: Array = cell_kinds(Vector2i(x, y))
            if "unit" in kinds:
                draw_rect(rect, Chrome.GOLD)
                draw_circle(rect.get_center(), side * 0.22, Color("#0B1722"))
                continue
            if "move" in kinds:
                draw_rect(rect, move_fill)
                draw_circle(rect.get_center(), maxf(1.0, side * 0.1), Color("#D7E8FA"))
            if "blind" in kinds:
                var steps := 3
                for i in range(1, steps + 1):
                    var t: float = float(i) / float(steps + 1)
                    draw_line(rect.position + Vector2(rect.size.x * t, 0), rect.position + Vector2(0, rect.size.y * t), blind_line, 1.0)
                    draw_line(rect.end - Vector2(rect.size.x * t, 0), rect.end - Vector2(0, rect.size.y * t), blind_line, 1.0)
            if "attack" in kinds:
                draw_rect(rect, attack_line, false, 1.5)
                var inset := rect.grow(-side * 0.22)
                draw_line(inset.position, inset.end, attack_line, 1.5)
                draw_line(Vector2(inset.end.x, inset.position.y), Vector2(inset.position.x, inset.end.y), attack_line, 1.5)
