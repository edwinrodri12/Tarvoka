extends Control
# Diagnostic only: no TARVOKA scenes, storage, shaders, assets or game logic.
# A full-viewport pattern lets the same strict readiness probe distinguish
# a real GL canvas from a splash, a black buffer or an OS dialog.
var frame_index: int = 0

func _ready() -> void:
    set_process(true)
    resized.connect(queue_redraw)
    print("ANDROID_STOCK_SURFACE_CONTROL_READY")

func _process(_delta: float) -> void:
    frame_index += 1
    queue_redraw()

func _draw() -> void:
    var cell := size / Vector2(4.0, 3.0)
    draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.15, 0.22))
    for row in range(3):
        for column in range(4):
            var origin := Vector2(column, row) * cell
            var hue := float(row * 4 + column) / 12.0
            draw_rect(Rect2(origin + cell * 0.08, cell * 0.84), Color.from_hsv(hue, 0.65, 0.8))
            draw_rect(Rect2(origin + cell * 0.25, cell * 0.50), Color(0.07, 0.11, 0.17))
            draw_rect(Rect2(origin + cell * 0.40, cell * 0.20), Color(0.95, 0.94, 0.89))
    # Moving marker is visual evidence, not a claim of measured FPS.
    var position := fmod(float(frame_index) * 2.0, maxf(size.x - 20.0, 1.0))
    draw_rect(Rect2(Vector2(position, size.y * 0.49), Vector2(20.0, 20.0)), Color.WHITE)
