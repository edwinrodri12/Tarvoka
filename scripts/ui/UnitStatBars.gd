extends Control
const Language = preload("res://scripts/lang/Language.gd")

# Graphical unit summary for the building purchase menu (Edwin, 20-dic: "más
# entendible y simple, más gráfico"). Four labelled bars scaled to the best
# model the same building can produce, so "longer = better here" reads at a
# glance; the exact number stays printed at the end of each bar.
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const ROWS := [
	["attack", "⚔ Ataque", Color("#E8875F")],
	["defense", "⛨ Defensa", Color("#5FB6E8")],
	["move", "➜ Movimiento", Color("#7FD18B")],
	["range_max", "◎ Alcance", Color("#F2C94C")]
]
const ROW_HEIGHT := 19.0

var values := {}
var caps := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(180, ROW_HEIGHT * ROWS.size())

func configure(record: Dictionary, stat_caps: Dictionary) -> void:
	values.clear()
	for row in ROWS:
		values[row[0]] = int(record.get(row[0], 0))
	caps = stat_caps.duplicate()
	queue_redraw()

func _draw() -> void:
	var font: Font = get_theme_default_font()
	var label_w: float = minf(116.0, size.x * 0.42)
	var number_w := 26.0
	var bar_w: float = maxf(24.0, size.x - label_w - number_w - 8.0)
	for i in range(ROWS.size()):
		var key: String = ROWS[i][0]
		var tint: Color = ROWS[i][2]
		var y: float = i * ROW_HEIGHT
		draw_string(font, Vector2(0, y + 14), Language.say(str(ROWS[i][1])), HORIZONTAL_ALIGNMENT_LEFT, label_w, 13, Chrome.MUTED)
		var track := Rect2(label_w, y + 5, bar_w, 9)
		draw_rect(track, Color("#0B1823"))
		var top: int = maxi(1, int(caps.get(key, 1)))
		var value: int = int(values.get(key, 0))
		var ratio: float = clampf(float(value) / float(top), 0.0, 1.0)
		if ratio > 0.0:
			draw_rect(Rect2(track.position, Vector2(maxf(3.0, track.size.x * ratio), track.size.y)), tint)
		draw_rect(track, Color(1, 1, 1, 0.16), false, 1.0)
		draw_string(font, Vector2(label_w + bar_w + 6, y + 14), str(value), HORIZONTAL_ALIGNMENT_LEFT, number_w, 13, Chrome.TEXT)
